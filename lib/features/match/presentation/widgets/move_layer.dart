import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:game_engine/game_engine.dart';

import '../../../../core/effects/card_3d.dart';
import '../../../../core/effects/fx_canvas.dart';
import '../../../catalog/domain/card_catalog.dart';
import '../match_zones.dart';
import 'card_view.dart';
import 'clash_effects.dart';
import 'zone_keys.dart';

/// Anima las cartas de un [MoveBatch]: cada una viaja desde la zona en que
/// estaba hasta la zona a la que llegó.
///
/// Cuando el lote resuelve un Clash ganado ([ClashWin]), la Creature ganadora
/// se levanta de la mesa en 3D, con sus Items, y golpea a la rival, que sale
/// girando; el impacto depende de la Class de la ganadora ([ClashEffect]).
/// Luego la ganadora regresa a su lugar si tiene Duration o viaja al Discard
/// Stack junto con las demás cartas que van a sus pilas. En un Tie las dos
/// chocan a medio camino, rebotan y esperan un momento antes de moverse. En
/// pantallas chicas las dos crecen mientras pelean. Mientras dura, cubre la
/// pantalla y no deja tocar nada. Con las animaciones desactivadas en el
/// sistema, no anima y termina enseguida.
class MoveLayer extends StatefulWidget {
  /// Crea la animación del [batch]. [onDone] se llama al terminar.
  const MoveLayer({
    super.key,
    required this.batch,
    required this.catalog,
    required this.onDone,
  });

  /// Cuánto se muestra un Clash empatado antes de que las cartas se aparten.
  static const clashHold = Duration(milliseconds: 1300);

  /// Tiempo que la carta ganadora tarda en elevarse sobre la mesa.
  static const clashLift = Duration(milliseconds: 420);

  /// Breve pausa en lo alto antes de lanzarse al golpe.
  static const clashPoise = Duration(milliseconds: 160);

  /// Duración del golpe rápido contra la carta rival.
  static const clashStrike = Duration(milliseconds: 140);

  /// Retroceso de la carta rival y rebote inicial tras el impacto.
  static const clashRecoil = Duration(milliseconds: 220);

  /// Tiempo que tarda la ganadora en regresar a su lugar cuando sigue en juego.
  static const clashReturn = Duration(milliseconds: 300);

  /// Lo que duran la luz y las partículas del impacto.
  static const clashImpact = Duration(milliseconds: 850);

  /// Momento del impacto, desde que empieza la animación: la suma de
  /// [clashLift], [clashPoise] y [clashStrike].
  static const clashImpactAt = Duration(milliseconds: 720);

  /// Lo que tarda cada carta en llegar a su destino.
  static const travel = Duration(milliseconds: 650);

  /// Espera entre la salida de una carta y la siguiente.
  static const stagger = Duration(milliseconds: 110);

  /// Cartas que se mueven.
  final MoveBatch batch;

  /// Catálogo con las imágenes.
  final CardCatalog catalog;

  /// Acción al terminar.
  final VoidCallback onDone;

  @override
  State<MoveLayer> createState() => _MoveLayerState();
}

/// Una carta que se anima, con su origen y destino ya medidos.
class _Flight {
  const _Flight({
    required this.move,
    required this.from,
    required this.to,
    required this.travelIndex,
    required this.stackIndex,
    required this.isAttacker,
    required this.isDefender,
  });

  final MatchMove move;
  final Rect from;
  final Rect to;

  /// Orden de salida entre las cartas que viajan a otra zona, o `-1` si se
  /// queda en su casilla.
  final int travelIndex;

  /// Posición entre las cartas que salen de la misma zona, para que no se
  /// tapen del todo.
  final int stackIndex;

  /// Si es la Creature ganadora que ejecuta el golpe.
  final bool isAttacker;

  /// Si es la Creature rival que recibe el golpe.
  final bool isDefender;

  /// Si es una Creature de la mesa o uno de sus Items: pelean juntos.
  bool get fights => move.from.kind == ZoneKind.creature;

  /// Si la carta cambia de zona al terminar.
  bool get travels => move.from != move.to;
}

/// Geometría y aspecto calculados para un [_Flight] en un instante dado.
class _FlightPose {
  const _FlightPose({
    required this.center,
    required this.height,
    this.scale = 1.0,
    this.angle = 0.0,
    this.opacity = 1.0,
    this.lift = 0.0,
    this.highlighted = false,
    this.tiltX = 0.0,
    this.depth = 0.0,
  });

  final Offset center;
  final double height;
  final double scale;
  final double angle;
  final double opacity;
  final double lift;
  final bool highlighted;

  /// Inclinación 3D sobre el eje horizontal (ver [Card3D.tiltX]).
  final double tiltX;

  /// Cuánto se levanta de la mesa, en píxeles.
  final double depth;

  /// La misma pose agrandada desde [middle]: [boost] veces en tamaño.
  _FlightPose boosted(Offset middle, double boost) => boost == 1
      ? this
      : _FlightPose(
          center: middle + (center - middle) * (1 + (boost - 1) * 0.92),
          height: height,
          scale: scale * boost,
          angle: angle,
          opacity: opacity,
          lift: lift,
          highlighted: highlighted,
          tiltX: tiltX,
          depth: depth * boost,
        );
}

class _MoveLayerState extends State<MoveLayer>
    with SingleTickerProviderStateMixin {
  static const _maxHandCardHeight = 160.0;

  late final AnimationController _controller = AnimationController(vsync: this);
  List<_Flight> _flights = const [];
  Offset? _targetCenter;
  double _targetHeight = _maxHandCardHeight;

  /// Punto medio entre las dos Creatures, si las dos están en la mesa.
  Offset? _middle;

  /// Cuánto crecen las cartas al pelear, para que se note en un celular.
  double _boost = 1;

  /// Hacia dónde pega la ganadora.
  Offset _strikeDir = const Offset(0, -1);
  ClashEffect? _effect;
  List<Fleck> _flecks = const [];
  bool _felt = false;

  /// Alto de carta que se busca al pelear, y lo más que se agranda.
  static const _fightHeight = 150.0;
  static const _maxBoost = 2.2;
  Duration _travelStart = Duration.zero;
  Duration _total = Duration.zero;

  static final int _liftEndMs = MoveLayer.clashLift.inMilliseconds;
  static final int _poiseEndMs =
      _liftEndMs + MoveLayer.clashPoise.inMilliseconds;
  static final int _strikeEndMs =
      _poiseEndMs + MoveLayer.clashStrike.inMilliseconds;
  static final int _recoilEndMs =
      _strikeEndMs + MoveLayer.clashRecoil.inMilliseconds;
  static final int _returnEndMs =
      _strikeEndMs + MoveLayer.clashReturn.inMilliseconds;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_feelImpact);
    // Las zonas ya están dibujadas; se miden después de este cuadro.
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Una vibración corta justo en el golpe.
  void _feelImpact() {
    if (_felt || _effect == null) return;
    if (_controller.value * _total.inMilliseconds < _strikeEndMs) return;
    _felt = true;
    HapticFeedback.mediumImpact();
  }

  Player? get _winner => switch (widget.batch.clashResult) {
    ClashWin(:final winner) =>
      winner == ClashSide.first ? Player.one : Player.two,
    _ => null,
  };

  bool get _hasStrikeSequence => _winner != null && _targetCenter != null;

  bool get _hasTieSequence =>
      widget.batch.clashResult is ClashTie && _middle != null;

  void _start() {
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      widget.onDone();
      return;
    }
    final keys = ZoneKeyScope.of(context);
    final layer = context.findRenderObject() as RenderBox;
    Rect? local(Zone zone) {
      final rect = keys.rectOf(zone);
      if (rect == null) return null;
      return Rect.fromPoints(
        layer.globalToLocal(rect.topLeft),
        layer.globalToLocal(rect.bottomRight),
      );
    }

    final winner = _winner;
    final loser = winner?.opponent;
    final winnerCreatureZone = winner == null
        ? null
        : Zone(winner, ZoneKind.creature);
    final loserCreatureZone = loser == null
        ? null
        : Zone(loser, ZoneKind.creature);
    final loserRect = loserCreatureZone == null
        ? null
        : local(loserCreatureZone);

    final flights = <_Flight>[];
    final perOrigin = <Zone, int>{};
    var travelCount = 0;

    // En la mesa, las Creatures van centradas en su casilla (índice 0) y sus
    // Items se escalonan por detrás desde el índice 1.
    bool hasCreatureMove(Zone zone) => widget.batch.moves.any(
      (move) => move.from == zone && move.card is MatchCard<Creature>,
    );

    for (final move in widget.batch.moves) {
      final from = local(move.from);
      final to = local(move.to);
      if (from == null || to == null) continue;

      final isCreatureInPlay =
          move.from.kind == ZoneKind.creature &&
          move.card is MatchCard<Creature>;
      final isAttacker =
          winnerCreatureZone != null &&
          move.from == winnerCreatureZone &&
          isCreatureInPlay;
      final isDefender =
          loserCreatureZone != null &&
          move.from == loserCreatureZone &&
          isCreatureInPlay;

      final int stackIndex;
      if (isCreatureInPlay) {
        stackIndex = 0;
      } else {
        final reserveZero =
            move.from.kind == ZoneKind.creature && hasCreatureMove(move.from);
        stackIndex = perOrigin.update(
          move.from,
          (count) => count + 1,
          ifAbsent: () => reserveZero ? 1 : 0,
        );
      }

      final travels = move.from != move.to;
      flights.add(
        _Flight(
          move: move,
          from: from,
          to: to,
          travelIndex: travels ? travelCount++ : -1,
          stackIndex: stackIndex,
          isAttacker: isAttacker,
          isDefender: isDefender,
        ),
      );
    }

    if (flights.isEmpty) {
      widget.onDone();
      return;
    }

    // Los Items siempre se dibujan detrás de su Creature, la Creature rival
    // delante de ellos, y el atacante al final para pasar por encima de todos.
    int zPriority(_Flight flight) {
      if (flight.isAttacker) return 3;
      if (flight.isDefender) return 2;
      if (flight.move.card is MatchCard<Creature>) return 1;
      return 0;
    }

    flights.sort((a, b) {
      final byLayer = zPriority(a).compareTo(zPriority(b));
      if (byLayer != 0) return byLayer;
      return b.stackIndex.compareTo(a.stackIndex);
    });

    final hasAttacker = flights.any((flight) => flight.isAttacker);
    _targetCenter = hasAttacker ? loserRect?.center : null;
    if (loserRect != null) {
      _targetHeight = loserRect.height;
    }
    _prepareFight(flights, layer.size, local);

    final travelStart = _hasStrikeSequence
        ? Duration(milliseconds: _recoilEndMs)
        : widget.batch.clashResult == null
        ? Duration.zero
        : MoveLayer.clashHold;

    final travelEnd = travelCount == 0
        ? Duration.zero
        : travelStart +
              MoveLayer.travel +
              MoveLayer.stagger * (travelCount - 1);

    final total = _hasStrikeSequence && travelEnd.inMilliseconds < _returnEndMs
        ? Duration(milliseconds: _returnEndMs)
        : travelEnd;

    _travelStart = travelStart;
    _total = total;
    setState(() => _flights = flights);
    _controller.duration = _total;
    _controller.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  /// Mide el encuentro de las dos Creatures y elige el efecto del impacto.
  void _prepareFight(
    List<_Flight> flights,
    Size layer,
    Rect? Function(Zone zone) rectOf,
  ) {
    if (widget.batch.clashResult == null) return;
    final one = rectOf(const Zone(Player.one, ZoneKind.creature));
    final two = rectOf(const Zone(Player.two, ZoneKind.creature));
    if (one == null || two == null) return;
    _middle = Offset.lerp(one.center, two.center, 0.5);
    final height = max(1.0, one.height);
    // Las dos agrandadas, una sobre otra, tienen que caber en la pantalla.
    final fits = layer.height * 0.92 / (height * 2.35);
    _boost = max(1, min(_fightHeight / height, min(_maxBoost, fits)));
    _targetHeight = height;

    final attacker = flights.where((flight) => flight.isAttacker).firstOrNull;
    if (_hasTieSequence) {
      _effect = ClashEffect.tie;
    } else if (attacker != null && _targetCenter != null) {
      final delta = _targetCenter! - attacker.from.center;
      if (delta.distance > 0) _strikeDir = delta / delta.distance;
      if (attacker.move.card.card case final Creature creature) {
        _effect = ClashEffect.of(creature.cardClass);
      }
    }
    final random = Random(widget.batch.id);
    _flecks = [
      for (final burst in _effect?.bursts ?? const <Burst>[])
        ...burst.create(random),
    ];
  }

  /// Dónde ocurre el impacto: donde se tocan las dos cartas.
  Offset get _impactCenter {
    final middle = _middle!;
    if (_hasTieSequence) return middle;
    final touch = _targetCenter! - _strikeDir * _targetHeight * 0.3;
    return middle + (touch - middle) * (1 + (_boost - 1) * 0.92);
  }

  @override
  Widget build(BuildContext context) {
    return AbsorbPointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          if (_flights.isEmpty) return const SizedBox.expand();
          final elapsed = _controller.value * _total.inMilliseconds;
          final effect = _middle == null ? null : _effect;
          if (effect == null) return _table(elapsed);
          final since = elapsed - _strikeEndMs;
          final impact = since / MoveLayer.clashImpact.inMilliseconds;
          final unit = _targetHeight * _boost;
          final focus =
              Curves.easeOut.transform(
                (elapsed / _strikeEndMs).clamp(0.0, 1.0),
              ) *
              (1 - ((since - 380) / 420).clamp(0.0, 1.0));
          // La mesa se sacude un instante con el golpe.
          final rest = (1 - since / 250).clamp(0.0, 1.0);
          final shake = since < 0
              ? Offset.zero
              : Offset(sin(since * 0.083), sin(since * 0.071)) *
                    (6 * rest * rest);
          return Stack(
            clipBehavior: Clip.none,
            fit: StackFit.expand,
            children: [
              IgnorePointer(
                child: CustomPaint(
                  painter: ClashGlowPainter(
                    effect: effect,
                    center: _impactCenter,
                    unit: unit,
                    focus: focus,
                    progress: impact,
                  ),
                ),
              ),
              Transform.translate(offset: shake, child: _table(elapsed)),
              IgnorePointer(
                child: CustomPaint(
                  painter: ClashImpactPainter(
                    effect: effect,
                    flecks: _flecks,
                    center: _impactCenter,
                    unit: unit,
                    progress: impact,
                    seconds: since / 1000,
                    downward: _strikeDir.dy > 0,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Las cartas que viajan, cada una en su pose.
  Widget _table(double elapsed) => Stack(
    clipBehavior: Clip.none,
    children: [
      const SizedBox.expand(),
      for (final flight in _flights) _ghost(flight, elapsed),
    ],
  );

  Widget _ghost(_Flight flight, double elapsed) {
    final pose = _poseFor(flight, elapsed);
    final width = pose.height * cardAspectRatio;

    Widget card = CardView(
      card: flight.move.card.card,
      catalog: widget.catalog,
      height: pose.height,
      highlighted: pose.highlighted,
    );

    if (pose.lift > 0) {
      card = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(pose.height * 0.04),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45 * pose.lift),
              blurRadius: 12 + 12 * pose.lift,
              offset: Offset(0, 8 + 10 * pose.lift),
            ),
          ],
        ),
        child: card,
      );
    }

    card = Card3D(
      width: width,
      height: pose.height,
      tiltX: pose.tiltX,
      angle: pose.angle,
      depth: pose.depth,
      scale: pose.scale,
      child: card,
    );

    if (pose.opacity < 1) {
      card = Opacity(opacity: pose.opacity, child: card);
    }

    return Positioned(
      left: pose.center.dx - width / 2,
      top: pose.center.dy - pose.height / 2,
      width: width,
      height: pose.height,
      child: card,
    );
  }

  double _cardHeightFor(Zone zone, Rect rect) => switch (zone.kind) {
    // TrophyFan mide el recuadro (1.5x la altura de carta) más su título.
    ZoneKind.trophy => rect.width / 1.5,
    // HandFan agrega margen vertical para el abanico y el hover.
    ZoneKind.hand => min(rect.height / 1.24, _maxHandCardHeight),
    _ => rect.height,
  };

  _FlightPose _poseFor(_Flight flight, double elapsed) {
    final startHeight = _cardHeightFor(flight.move.from, flight.from);
    final endHeight = _cardHeightFor(flight.move.to, flight.to);
    final stackOffset = Offset(
      flight.stackIndex * 12.0,
      -flight.stackIndex * 12.0,
    );
    final homeCenter = flight.from.center + stackOffset;

    if (_hasTieSequence &&
        flight.fights &&
        elapsed < _travelStart.inMilliseconds) {
      return _tiePose(
        elapsed,
        homeCenter: homeCenter,
        stackOffset: stackOffset,
        height: startHeight,
      ).boosted(_middle!, _fightBoost(elapsed));
    }

    if (_hasStrikeSequence) {
      // Los Items pelean con su Creature, corridos lo mismo que en la mesa.
      final target = _targetCenter! + stackOffset;
      final delta = target - homeCenter;
      final dir = delta.distance > 0
          ? delta / delta.distance
          : const Offset(0, -1);

      if (flight.fights && flight.move.from.player == _winner) {
        final pose = _attackerPose(
          flight,
          elapsed,
          homeCenter: homeCenter,
          target: target,
          dir: dir,
          delta: delta,
          startHeight: startHeight,
          endHeight: endHeight,
        );
        return _middle == null
            ? pose
            : pose.boosted(_middle!, _fightBoost(elapsed));
      }

      if (flight.fights) {
        final pose = _defenderPose(
          flight,
          elapsed,
          homeCenter: homeCenter,
          // La dirección del golpe es la misma para la Creature y sus Items.
          dir: _strikeDir,
          startHeight: startHeight,
          endHeight: endHeight,
        );
        return _middle == null
            ? pose
            : pose.boosted(_middle!, _fightBoost(elapsed));
      }
    }

    if (!flight.travels) {
      return _FlightPose(center: homeCenter, height: startHeight);
    }

    final startMs =
        _travelStart.inMilliseconds +
        MoveLayer.stagger.inMilliseconds * flight.travelIndex;
    final t = ((elapsed - startMs) / MoveLayer.travel.inMilliseconds).clamp(
      0.0,
      1.0,
    );
    final eased = Curves.easeInOutCubic.transform(t);
    final height = lerpDouble(startHeight, endHeight, eased)!;
    final center =
        Offset.lerp(homeCenter, flight.to.center, eased)! +
        Offset(0, -40 * sin(pi * eased));

    final waiting = t == 0 && _winner != null;
    final isWinnerCard = flight.move.from.player == _winner;
    final opacity = waiting && !isWinnerCard && !_hasStrikeSequence
        ? 0.65
        : 1.0;

    return _FlightPose(
      center: center,
      height: height,
      opacity: opacity,
      highlighted: waiting && isWinnerCard,
    );
  }

  _FlightPose _attackerPose(
    _Flight flight,
    double elapsed, {
    required Offset homeCenter,
    required Offset target,
    required Offset dir,
    required Offset delta,
    required double startHeight,
    required double endHeight,
  }) {
    final tiltSign = delta.dx.abs() > 4
        ? delta.dx.sign
        : (delta.dy <= 0 ? 1.0 : -1.0);
    final liftedCenter = homeCenter + const Offset(0, -24.0);
    final poiseEndCenter = liftedCenter - dir * 10.0;
    // Antes de pegar levanta el borde de adelante; al pegar lo baja.
    final lead = dir.dy < 0 ? -1.0 : 1.0;
    final high = startHeight * 0.22;

    if (elapsed < _liftEndMs) {
      final p = Curves.easeOutCubic.transform(
        (elapsed / _liftEndMs).clamp(0.0, 1.0),
      );
      return _FlightPose(
        center: Offset.lerp(homeCenter, liftedCenter, p)!,
        height: startHeight,
        scale: lerpDouble(1.0, 1.15, p)!,
        lift: p,
        highlighted: flight.isAttacker,
        tiltX: 0.34 * lead * p,
        depth: high * p,
      );
    }

    if (elapsed < _poiseEndMs) {
      final p = Curves.easeInOut.transform(
        ((elapsed - _liftEndMs) / MoveLayer.clashPoise.inMilliseconds).clamp(
          0.0,
          1.0,
        ),
      );
      return _FlightPose(
        center: Offset.lerp(liftedCenter, poiseEndCenter, p)!,
        height: startHeight,
        scale: 1.15,
        angle: -0.04 * tiltSign * p,
        lift: 1.0,
        highlighted: flight.isAttacker,
        tiltX: (0.34 + 0.16 * p) * lead,
        depth: high,
      );
    }

    if (elapsed < _strikeEndMs) {
      final p = Curves.easeInCubic.transform(
        ((elapsed - _poiseEndMs) / MoveLayer.clashStrike.inMilliseconds).clamp(
          0.0,
          1.0,
        ),
      );
      return _FlightPose(
        center: Offset.lerp(poiseEndCenter, target, p)!,
        height: startHeight,
        scale: lerpDouble(1.15, 1.20, p)!,
        angle: lerpDouble(-0.04 * tiltSign, 0.08 * tiltSign, p)!,
        lift: 1.0,
        highlighted: flight.isAttacker,
        tiltX: lerpDouble(0.5, -0.5, p)! * lead,
        depth: lerpDouble(high, high * 0.5, p)!,
      );
    }

    final returnEndMs = flight.travels ? _recoilEndMs : _returnEndMs;
    if (elapsed < returnEndMs) {
      final p = Curves.easeOutCubic.transform(
        // Se queda un instante sobre el golpe, para que se sienta.
        ((elapsed - _strikeEndMs - _hitStopMs) /
                (returnEndMs - _strikeEndMs - _hitStopMs))
            .clamp(0.0, 1.0),
      );
      return _FlightPose(
        center: Offset.lerp(target, homeCenter, p)!,
        height: startHeight,
        scale: lerpDouble(1.20, 1.0, p)!,
        angle: lerpDouble(0.08 * tiltSign, 0.0, p)!,
        lift: 1.0 - p,
        highlighted: flight.isAttacker && p < 0.75,
        tiltX: -0.5 * lead * (1 - p),
        depth: high * 0.5 * (1 - p),
      );
    }

    if (!flight.travels) {
      return _FlightPose(center: homeCenter, height: startHeight);
    }

    final startMs =
        _travelStart.inMilliseconds +
        MoveLayer.stagger.inMilliseconds * flight.travelIndex;
    final t = ((elapsed - startMs) / MoveLayer.travel.inMilliseconds).clamp(
      0.0,
      1.0,
    );
    final eased = Curves.easeInOutCubic.transform(t);
    return _FlightPose(
      center:
          Offset.lerp(homeCenter, flight.to.center, eased)! +
          Offset(0, -40 * sin(pi * eased)),
      height: lerpDouble(startHeight, endHeight, eased)!,
    );
  }

  /// Pausa del ganador sobre el golpe.
  static const _hitStopMs = 45;

  /// Cuánto crecen las cartas en este instante de la pelea: suben con la
  /// elevación y vuelven a su tamaño después del golpe.
  double _fightBoost(double elapsed) {
    if (_boost == 1) return 1;
    final double grown;
    if (elapsed < _liftEndMs) {
      grown = Curves.easeOutCubic.transform(elapsed / _liftEndMs);
    } else if (elapsed < _strikeEndMs) {
      grown = 1;
    } else {
      final back = (elapsed - _strikeEndMs) / (_recoilEndMs - _strikeEndMs);
      grown = 1 - Curves.easeInOut.transform(back.clamp(0.0, 1.0));
    }
    return 1 + (_boost - 1) * grown;
  }

  /// La perdedora: espera el golpe, sale despedida y viaja dando una vuelta
  /// completa hasta su pila.
  _FlightPose _defenderPose(
    _Flight flight,
    double elapsed, {
    required Offset homeCenter,
    required Offset dir,
    required double startHeight,
    required double endHeight,
  }) {
    if (elapsed < _strikeEndMs) {
      return _FlightPose(center: homeCenter, height: startHeight);
    }
    final lead = dir.dy < 0 ? -1.0 : 1.0;
    final knocked = homeCenter + dir * (startHeight * 0.3);
    final high = startHeight * 0.4;
    const knockTilt = 0.95;
    const knockAngle = 0.22;
    if (elapsed < _recoilEndMs) {
      final p = Curves.easeOutCubic.transform(
        ((elapsed - _strikeEndMs) / MoveLayer.clashRecoil.inMilliseconds)
            .clamp(0.0, 1.0),
      );
      return _FlightPose(
        center: Offset.lerp(homeCenter, knocked, p)!,
        height: startHeight,
        angle: knockAngle * p,
        tiltX: knockTilt * lead * p,
        depth: high * p,
        lift: p,
      );
    }
    final startMs =
        _travelStart.inMilliseconds +
        MoveLayer.stagger.inMilliseconds * flight.travelIndex;
    final t = flight.travels
        ? ((elapsed - startMs) / MoveLayer.travel.inMilliseconds).clamp(
            0.0,
            1.0,
          )
        : 0.0;
    final eased = Curves.easeInOutCubic.transform(t);
    return _FlightPose(
      center: Offset.lerp(knocked, flight.to.center, eased)!,
      height: lerpDouble(startHeight, endHeight, eased)!,
      angle: knockAngle * (1 - eased),
      tiltX: lerpDouble(knockTilt, 2 * pi, eased)! * lead,
      depth: high * (1 - eased),
      lift: 1 - eased,
    );
  }

  /// En un Tie las dos avanzan, chocan a medio camino y rebotan a su lugar.
  _FlightPose _tiePose(
    double elapsed, {
    required Offset homeCenter,
    required Offset stackOffset,
    required double height,
  }) {
    final home = homeCenter - stackOffset;
    final delta = _middle! - home;
    if (delta.distance == 0) {
      return _FlightPose(center: homeCenter, height: height);
    }
    final dir = delta / delta.distance;
    final lead = dir.dy < 0 ? -1.0 : 1.0;
    final high = height * 0.22;
    // Al chocar quedan borde con borde.
    final touch = _middle! - dir * (height * 0.47) + stackOffset;
    final ready = homeCenter - dir * (height * 0.08);
    if (elapsed < _poiseEndMs) {
      final p = Curves.easeOutCubic.transform(
        (elapsed / _liftEndMs).clamp(0.0, 1.0),
      );
      return _FlightPose(
        center: Offset.lerp(homeCenter, ready, p)!,
        height: height,
        scale: 1 + 0.08 * p,
        tiltX: 0.36 * lead * p,
        depth: high * p,
        lift: p,
      );
    }
    if (elapsed < _strikeEndMs) {
      final p = Curves.easeInCubic.transform(
        (elapsed - _poiseEndMs) / MoveLayer.clashStrike.inMilliseconds,
      );
      return _FlightPose(
        center: Offset.lerp(ready, touch, p)!,
        height: height,
        scale: 1.08,
        tiltX: lerpDouble(0.36, -0.4, p)! * lead,
        depth: high,
        lift: 1,
      );
    }
    final p = ((elapsed - _strikeEndMs) / _tieReturnMs).clamp(0.0, 1.0);
    final back = Curves.easeOutBack.transform(p);
    return _FlightPose(
      center: Offset.lerp(touch, homeCenter, back)!,
      height: height,
      scale: 1 + 0.08 * (1 - p),
      angle: 0.12 * lead * sin(p * pi * 2) * (1 - p),
      tiltX: (-0.4 * (1 - p) + 0.7 * sin(p * pi)) * lead,
      depth: high * (1 - p),
      lift: 1 - p,
    );
  }

  /// Lo que tardan en volver a su lugar después de un Tie.
  static const _tieReturnMs = 420;
}

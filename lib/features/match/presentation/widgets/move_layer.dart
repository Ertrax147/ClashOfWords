import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:game_engine/game_engine.dart';

import '../../../catalog/domain/card_catalog.dart';
import '../match_zones.dart';
import 'card_view.dart';
import 'zone_keys.dart';

/// Anima las cartas de un [MoveBatch]: cada una viaja desde la zona en que
/// estaba hasta la zona a la que llegó.
///
/// Cuando el lote resuelve un Clash ganado ([ClashWin]), la Creature ganadora
/// hace una animación de ataque al estilo Magic: The Gathering: se eleva sobre
/// la mesa, golpea rápido a la Creature rival (que retrocede por el impacto) y
/// luego regresa a su lugar si tiene Duration o viaja al Discard Stack junto
/// con las demás cartas que van a sus pilas. En un Tie esperan un momento antes
/// de moverse. Mientras dura, cubre la pantalla y no deja tocar nada. Con las
/// animaciones desactivadas en el sistema, no anima y termina enseguida.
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

  /// Duración del destello de impacto sobre la carta rival.
  static const clashImpactFlash = Duration(milliseconds: 260);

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
  });

  final Offset center;
  final double height;
  final double scale;
  final double angle;
  final double opacity;
  final double lift;
  final bool highlighted;
}

class _MoveLayerState extends State<MoveLayer>
    with SingleTickerProviderStateMixin {
  static const _maxHandCardHeight = 160.0;

  late final AnimationController _controller = AnimationController(vsync: this);
  List<_Flight> _flights = const [];
  Offset? _targetCenter;
  double _targetHeight = _maxHandCardHeight;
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
    // Las zonas ya están dibujadas; se miden después de este cuadro.
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Player? get _winner => switch (widget.batch.clashResult) {
    ClashWin(:final winner) =>
      winner == ClashSide.first ? Player.one : Player.two,
    _ => null,
  };

  bool get _hasStrikeSequence => _winner != null && _targetCenter != null;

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

  @override
  Widget build(BuildContext context) {
    return AbsorbPointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          if (_flights.isEmpty) return const SizedBox.expand();
          final elapsed = _controller.value * _total.inMilliseconds;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              const SizedBox.expand(),
              for (final flight in _flights) _ghost(flight, elapsed),
              if (_hasStrikeSequence) _impactFlash(elapsed),
            ],
          );
        },
      ),
    );
  }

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

    if (pose.angle != 0 || pose.scale != 1) {
      card = Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..rotateZ(pose.angle)
          ..scaleByDouble(pose.scale, pose.scale, 1.0, 1.0),
        child: card,
      );
    }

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

    if (_hasStrikeSequence) {
      final target = _targetCenter!;
      final delta = target - homeCenter;
      final dir = delta.distance > 0
          ? delta / delta.distance
          : const Offset(0, -1);

      if (flight.isAttacker) {
        return _attackerPose(
          flight,
          elapsed,
          homeCenter: homeCenter,
          target: target,
          dir: dir,
          delta: delta,
          startHeight: startHeight,
          endHeight: endHeight,
        );
      }

      if (flight.isDefender && elapsed < _recoilEndMs) {
        return _defenderRecoilPose(
          elapsed,
          homeCenter: homeCenter,
          dir: dir,
          height: startHeight,
        );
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
    final opacity = _hasStrikeSequence && flight.isDefender
        ? lerpDouble(0.68, 1.0, eased)!
        : waiting && !isWinnerCard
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

    if (elapsed < _liftEndMs) {
      final p = Curves.easeOutCubic.transform(
        (elapsed / _liftEndMs).clamp(0.0, 1.0),
      );
      return _FlightPose(
        center: Offset.lerp(homeCenter, liftedCenter, p)!,
        height: startHeight,
        scale: lerpDouble(1.0, 1.15, p)!,
        lift: p,
        highlighted: true,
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
        highlighted: true,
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
        highlighted: true,
      );
    }

    final returnEndMs = flight.travels ? _recoilEndMs : _returnEndMs;
    if (elapsed < returnEndMs) {
      final p = Curves.easeOutCubic.transform(
        ((elapsed - _strikeEndMs) / (returnEndMs - _strikeEndMs)).clamp(
          0.0,
          1.0,
        ),
      );
      return _FlightPose(
        center: Offset.lerp(target, homeCenter, p)!,
        height: startHeight,
        scale: lerpDouble(1.20, 1.0, p)!,
        angle: lerpDouble(0.08 * tiltSign, 0.0, p)!,
        lift: 1.0 - p,
        highlighted: p < 0.75,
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

  _FlightPose _defenderRecoilPose(
    double elapsed, {
    required Offset homeCenter,
    required Offset dir,
    required double height,
  }) {
    if (elapsed < _strikeEndMs) {
      return _FlightPose(center: homeCenter, height: height);
    }
    final p = ((elapsed - _strikeEndMs) / MoveLayer.clashRecoil.inMilliseconds)
        .clamp(0.0, 1.0);
    final knock = sin(pi * p);
    final shake = sin(p * pi * 4) * 7.0 * (1.0 - p);
    return _FlightPose(
      center: homeCenter + dir * (20.0 * knock) + Offset(shake, 0),
      height: height,
      scale: 1.0 - 0.06 * knock,
      opacity: lerpDouble(1.0, 0.68, (p * 2).clamp(0.0, 1.0))!,
    );
  }

  Widget _impactFlash(double elapsed) {
    final target = _targetCenter;
    final flashMs = MoveLayer.clashImpactFlash.inMilliseconds;
    if (target == null ||
        elapsed < _strikeEndMs ||
        elapsed >= _strikeEndMs + flashMs) {
      return const SizedBox.shrink();
    }
    final p = ((elapsed - _strikeEndMs) / flashMs).clamp(0.0, 1.0);
    final eased = Curves.easeOutCubic.transform(p);
    final diameter = lerpDouble(_targetHeight * 0.35, _targetHeight * 1.15, eased)!;
    final fade = 1.0 - p;
    return Positioned(
      left: target.dx - diameter / 2,
      top: target.dy - diameter / 2,
      width: diameter,
      height: diameter,
      child: IgnorePointer(
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.amberAccent.withValues(alpha: 0.25 * fade),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.85 * fade),
              width: lerpDouble(4.0, 1.0, eased)!,
            ),
          ),
        ),
      ),
    );
  }
}

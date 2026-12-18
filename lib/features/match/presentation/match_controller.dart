import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../catalog/domain/card_catalog.dart';
import '../../history/domain/match_record.dart';
import '../../versus/domain/versus_action.dart';
import '../../history/history_providers.dart';
import 'ability_text.dart';
import 'match_zones.dart';

/// Jugador que controla la persona en la tablet.
const humanPlayer = Player.one;

/// Jugador que controla el sistema.
const systemPlayer = Player.two;

/// Nivel del rival controlado por el sistema (RF-15).
///
/// Cambia el rival y sus reglas, no solo su mazo: en Fácil arma el mazo al
/// azar y juega sin estrategia; en Normal los Items y Effects van acordes a
/// las Class de sus Creatures (lo que arma [starterDeck]) y decide cuándo
/// usar su habilidad activa y Commitment (ver [NormalOpponent]).
enum OpponentDifficulty {
  /// Mazo al azar y jugadas sin estrategia (RF-15).
  easy,

  /// Mazo acorde a sus Creatures y activas/Commitment con estrategia (RF-15).
  normal,
}

/// Generador de números al azar de las partidas. Los tests lo reemplazan
/// por uno con semilla fija para que las partidas sean reproducibles.
final matchRandomProvider = Provider<Random>((ref) => Random());

/// Algo que pasó en la mesa y que la pantalla muestra con calma, una carta
/// a la vez: una carta revelada o una carta que jugó el rival.
class MatchEvent {
  /// Crea el evento de [card] con su [caption] en inglés.
  const MatchEvent({
    required this.card,
    required this.caption,
    this.cardId,
    this.destination,
    this.from,
    this.source,
  });

  /// La copia de la carta en la partida, para dibujarla en la Hand mientras
  /// espera su turno de jugarse (ver [MatchViewState.pendingInHand]).
  final MatchCard? source;

  /// Zona de la que salió la carta, para que el contador de un Deck baje a
  /// medida que se muestran sus cartas, o `null` si no importa.
  final Zone? from;

  /// Carta que se muestra en grande.
  final GameCard card;

  /// Id de la copia de la carta en la partida, para no animarla dos veces.
  final int? cardId;

  /// Zona a la que va la carta cuando el aviso termina, o `null` si no va a
  /// ninguna.
  final Zone? destination;

  /// Frase que explica qué pasó, por ejemplo "You revealed Farm Drugstore".
  final String caption;
}

/// Estado de la pantalla de partida.
///
/// [GameMatch] cambia por dentro al jugar, así que cada acción crea un
/// estado nuevo (con [revision] distinto) para que la pantalla se redibuje.
class MatchViewState {
  /// Crea el estado.
  const MatchViewState({
    required this.match,
    required this.catalog,
    required this.log,
    required this.revision,
    required this.difficulty,
    this.localPlayer = humanPlayer,
    this.rivalName,
    this.ready = const {},
    this.lastResult,
    this.events = const [],
    this.moves,
    this.logVisible,
  });

  /// Jugador que controla la persona en esta tablet. Contra el sistema es
  /// [humanPlayer]; en 1 vs 1, `Player.one` en el host y `Player.two` en el
  /// cliente (RF-16).
  final Player localPlayer;

  /// Jugador rival, visto desde esta tablet.
  Player get rivalPlayer => localPlayer.opponent;

  /// Nombre del rival en una partida 1 vs 1, o `null` contra el sistema
  /// (RF-16).
  final String? rivalName;

  /// Si la partida es 1 vs 1 local contra otra tablet.
  bool get isVersus => rivalName != null;

  /// En 1 vs 1, los jugadores que ya terminaron de jugar cartas en este
  /// Clash. El host resuelve el Clash cuando están los dos.
  final Set<Player> ready;

  /// Nivel con el que se empezó la partida, para conservarlo al reiniciar
  /// desde "Play again" (RF-15).
  final OpponentDifficulty difficulty;

  /// Cuántos mensajes del registro se muestran mientras hay animaciones
  /// pendientes, o `null` si se muestran todos. Así el registro no cuenta
  /// lo que pasó antes de que las cartas lleguen a su lugar.
  final int? logVisible;

  /// Cartas que acaban de cambiar de zona y la pantalla anima, o `null` si no
  /// hay ninguna animación pendiente.
  final MoveBatch? moves;

  /// Eventos que la pantalla todavía no termina de mostrar, en orden. Mientras
  /// haya alguno, los botones de la partida esperan.
  final List<MatchEvent> events;

  /// Partida en curso.
  final GameMatch match;

  /// Catálogo, para mostrar las imágenes de las cartas.
  final CardCatalog catalog;

  /// Mensajes de lo que pasó en la partida, del más antiguo al más nuevo.
  final List<String> log;

  /// Resultado del último Clash, o `null` si aún no hay ninguno.
  final ClashResult? lastResult;

  /// Número que cambia con cada acción.
  final int revision;

  /// Si hay avisos o cartas viajando: lo que muestra la mesa todavía no
  /// coincide con el estado real de la partida.
  bool get animating => events.isNotEmpty || moves != null;

  /// Ids de las cartas que todavía no deben verse en su lugar de destino,
  /// porque están por llegar: las de los avisos pendientes y las que viajan.
  Set<int> get hiddenCardIds => {
    for (final event in events)
      if (event.cardId != null) event.cardId!,
    for (final move in moves?.moves ?? <MatchMove>[]) move.card.id,
  };

  /// Cartas que ya salieron del Deck de [player] en la partida pero la
  /// pantalla todavía no muestra: las de los avisos pendientes (sin contar el
  /// que se ve ahora, que ya salió) y las que viajan. Se suman al largo real
  /// del Deck para que el contador baje a medida que salen las cartas.
  int pendingFromDeck(Player player) {
    final deck = Zone(player, ZoneKind.deck);
    final waiting = events.skip(1).where((event) => event.from == deck).length;
    final travelling =
        moves?.moves.where((move) => move.from == deck).length ?? 0;
    return waiting + travelling;
  }

  /// Cartas que [player] ya tiene en su Hand pero la partida ya jugó: las de
  /// los avisos de "equipó" o "jugó" que todavía no llegan. Se dibujan en la
  /// Hand hasta que les toca, para que se vea que pasan por ella. No incluye
  /// las que siguen esperando a que su revelado llegue a la Hand.
  List<MatchCard> pendingInHand(Player player) {
    final hand = Zone(player, ZoneKind.hand);
    bool stillRevealing(MatchEvent event) => events.any(
      (other) =>
          other.cardId == event.cardId && other.from?.kind == ZoneKind.deck,
    );
    return [
      for (final event in events)
        if (event.from == hand &&
            event.source != null &&
            !stillRevealing(event))
          event.source!,
    ];
  }

  /// Mensajes del registro que se muestran ahora.
  List<String> get visibleLog {
    final visible = logVisible;
    return visible == null || visible >= log.length
        ? log
        : log.sublist(0, visible);
  }

  /// Copia el estado con los eventos y el lote de movimientos indicados.
  ///
  /// Cuando ya no queda nada animándose, el registro vuelve a mostrarse
  /// completo.
  MatchViewState copyWith({
    List<String>? log,
    ClashResult? lastResult,
    List<MatchEvent>? events,
    MoveBatch? moves,
    bool clearMoves = false,
    Set<Player>? ready,
  }) {
    final newEvents = events ?? this.events;
    final newMoves = clearMoves ? null : (moves ?? this.moves);
    final done = newEvents.isEmpty && newMoves == null;
    return MatchViewState(
      match: match,
      catalog: catalog,
      log: log ?? this.log,
      revision: revision + 1,
      difficulty: difficulty,
      localPlayer: localPlayer,
      rivalName: rivalName,
      ready: ready ?? this.ready,
      lastResult: lastResult ?? this.lastResult,
      events: newEvents,
      moves: newMoves,
      logVisible: done ? null : logVisible,
    );
  }

  /// Si el estudiante perdió el Clash y debe decidir si usa Commitment.
  ///
  /// Mientras no decida, el Clash no se aplicó: las Creatures siguen en la
  /// mesa.
  bool get awaitingCommitment =>
      match.phase == MatchPhase.afterClash &&
      match.awaitingCommitment == localPlayer;
}

/// Controla una partida en la tablet: contra el sistema, en nivel Fácil o
/// Normal (RF-15).
///
/// El rival de cada nivel decide por su cuenta cuándo usar la habilidad
/// activa de su Initial Effect y si usa Commitment; lo que se muestra en el
/// registro sale de lo que la partida aplicó.
///
/// Todo se cuenta desde el punto de vista de [MatchViewState.localPlayer]:
/// las jugadas se aplican a un jugador cualquiera (`actor`), y el registro
/// dice "You" o "Opponent" según quién sea.
/// El estado es `null` mientras no haya una partida empezada.
class MatchController extends Notifier<MatchViewState?> {
  /// Rival que controla al sistema en la partida en curso (RF-15).
  SystemOpponent _opponent = const EasyOpponent(systemPlayer);

  /// Cartas de cada Discard Stack antes del Clash que se está resolviendo,
  /// para explicar qué Creatures salvó Tolerance.
  Map<Player, int> _discardsBeforeClash = const {};

  /// Dónde estaba cada carta después de la última jugada, para saber qué
  /// cartas se movieron en la siguiente.
  ZoneSnapshot _zones = const {};

  int _lastBatchId = 0;

  /// Cuántos Clashes se han jugado en la partida, para numerar el registro.
  int _clashNumber = 0;

  /// Las Creatures y sus valores en el Clash que se está resolviendo, para
  /// explicarlo en el registro cuando las cartas ya cambiaron de zona.
  _ClashSnapshot? _clashSnapshot;

  /// Id de la partida en curso, para registrarla una sola vez en el
  /// historial (RF-09).
  String _matchId = '';

  /// Si la partida en curso ya quedó en el historial.
  bool _recorded = false;

  /// Si la partida en curso se guarda en el historial. La demostración no
  /// se guarda.
  bool _recordHistory = true;

  /// En 1 vs 1, recibe las jugadas de esta tablet en vez de aplicarlas: la
  /// sesión las valida en el host o las propone desde el cliente, y las
  /// aplica con [applyVersusAction] (RF-17). Devuelve un mensaje en inglés
  /// si no se puede jugar. Es `null` contra el sistema.
  String? Function(VersusAction action)? _versusSink;

  /// Jugador de esta tablet en la partida en curso.
  Player get _local => state?.localPlayer ?? humanPlayer;

  /// Jugador rival en la partida en curso.
  Player get _rival => _local.opponent;

  @override
  MatchViewState? build() => null;

  /// Empieza una partida nueva con mazos al azar del [catalog] para ambos
  /// jugadores (mientras no exista el Deck Builder).
  ///
  /// [humanDeck] y [systemDeck] permiten elegir los mazos, y [shuffle] en
  /// `false` respeta su orden: sirve para los tests y la demostración.
  /// [random] reemplaza al azar de [matchRandomProvider], para repetir una
  /// partida.
  ///
  /// [difficulty] elige cómo arma el rival su mazo cuando no se da
  /// [systemDeck] (RF-15): Fácil usa un mazo al azar y Normal, [starterDeck]
  /// con Items y Effects acordes a las Class de sus Creatures.
  ///
  /// [recordHistory] en `false` no guarda la partida en el historial del
  /// estudiante al terminar (la usa la demostración).
  void startMatch(
    CardCatalog catalog, {
    PlayerDeck? humanDeck,
    PlayerDeck? systemDeck,
    OpponentDifficulty difficulty = OpponentDifficulty.easy,
    bool shuffle = true,
    Random? random,
    bool recordHistory = true,
  }) {
    final Random matchRandom = random ?? ref.read(matchRandomProvider);
    _versusSink = null;
    _opponent = switch (difficulty) {
      OpponentDifficulty.easy => const EasyOpponent(systemPlayer),
      OpponentDifficulty.normal => const NormalOpponent(systemPlayer),
    };
    final match = GameMatch(
      // El mazo del humano va primero para no cambiar el azar del nivel
      // Fácil, que ya existía.
      playerOne: humanDeck ?? randomDeck(catalog.cards, matchRandom),
      playerTwo:
          systemDeck ??
          switch (difficulty) {
            OpponentDifficulty.easy => randomDeck(catalog.cards, matchRandom),
            OpponentDifficulty.normal => starterDeck(
              catalog.cards,
              matchRandom,
            ),
          },
      shuffle: shuffle,
      random: matchRandom,
    );
    _begin(
      MatchViewState(
        match: match,
        catalog: catalog,
        log: _startLog(match, humanPlayer),
        revision: 0,
        difficulty: difficulty,
      ),
      matchId: MatchRecord.newId(),
      recordHistory: recordHistory,
    );
  }

  /// Empieza una partida 1 vs 1 local en esta tablet (RF-16, RF-17).
  ///
  /// Las dos tablets la arman igual: con los mismos mazos, en el mismo orden,
  /// y la misma [seed], así que el motor baraja igual y las cartas tienen
  /// los mismos ids. [local] es el jugador de esta tablet: `Player.one` en
  /// el host y `Player.two` en el cliente.
  void startVersus(
    CardCatalog catalog, {
    required PlayerDeck playerOne,
    required PlayerDeck playerTwo,
    required int seed,
    required Player local,
    required String matchId,
    required String rivalName,
    required String? Function(VersusAction action) onLocalAction,
  }) {
    _versusSink = onLocalAction;
    final match = GameMatch(
      playerOne: playerOne,
      playerTwo: playerTwo,
      random: Random(seed),
    );
    _begin(
      MatchViewState(
        match: match,
        catalog: catalog,
        log: [
          'Match against $rivalName started.',
          ..._startLog(
            match,
            local,
          ).map((line) => line.replaceFirst('Match started. ', '')),
        ],
        revision: 0,
        difficulty: OpponentDifficulty.easy,
        localPlayer: local,
        rivalName: rivalName,
      ),
      matchId: matchId,
      // Se registra al terminar el intercambio ([recordVersusResult]): una
      // partida que se corta antes no queda en el historial (RF-18).
      recordHistory: false,
    );
  }

  /// Guarda en el historial la partida 1 vs 1 terminada, una vez que el
  /// intercambio terminó o no hubo intercambio (RF-09, RF-13, RF-18).
  void recordVersusResult() {
    final current = state;
    if (current == null ||
        !current.isVersus ||
        current.match.phase != MatchPhase.finished) {
      return;
    }
    _recordHistory = true;
    _recordFinished(current.match, current.difficulty, true);
  }

  /// Id de la partida en curso, para el intercambio (RF-13).
  String get matchId => _matchId;

  /// Descarta la partida 1 vs 1 en curso, si la hay, sin registrarla: se
  /// canceló o el estudiante salió (RF-18).
  void endVersus() {
    if (state?.isVersus ?? false) {
      _recorded = true;
      state = null;
    }
    _versusSink = null;
  }

  /// Si [action] se puede aplicar ahora, sin aplicarla: `null` si se puede
  /// o un mensaje en inglés si no (RF-17).
  String? checkVersusAction(VersusAction action) {
    final current = state;
    if (current == null) return 'No match started.';
    final match = current.match;
    final actor = action.actor;
    switch (action) {
      case RevealAction():
        return match.phase == MatchPhase.reveal
            ? null
            : explain(InvalidPlayReason.wrongPhase);
      case PlayCardAction(:final cardId):
        final card = findMatchCard(match, cardId);
        return switch (card) {
          MatchCard<Item>() => _explainOrNull(
            match.checkEquipItem(actor, card),
          ),
          MatchCard<Effect>() => _explainOrNull(
            match.checkPlayEffect(actor, card),
          ),
          _ => 'This card cannot be played.',
        };
      case UseInitialEffectAction(:final choice):
        final resolved = choice.resolve(match);
        if (resolved == null) return explain(InvalidPlayReason.invalidChoice);
        return _explainOrNull(match.checkUseInitialEffect(actor, resolved));
      case ReadyAction():
        if (match.phase != MatchPhase.play) {
          return explain(InvalidPlayReason.wrongPhase);
        }
        return current.ready.contains(actor)
            ? 'You are already waiting for your opponent.'
            : null;
      case ClashAction():
        return match.phase == MatchPhase.play &&
                current.ready.containsAll(Player.values)
            ? null
            : 'Both players must be ready.';
      case DeclineCommitmentAction():
        return match.phase == MatchPhase.afterClash &&
                match.awaitingCommitment == actor
            ? null
            : 'There is no Commitment to decide.';
    }
  }

  /// Aplica [action] en la partida 1 vs 1: la de esta tablet que el host
  /// aceptó, o la del rival (RF-17). Devuelve un mensaje en inglés si no se
  /// pudo aplicar; en ese caso la partida no cambia.
  ///
  /// Jugar una carta o una activa deja a los dos jugadores sin "Ready", para
  /// que cada uno vea la jugada antes de ir al Clash.
  String? applyVersusAction(VersusAction action) {
    final reason = checkVersusAction(action);
    if (reason != null) return reason;
    final match = state!.match;
    final actor = action.actor;
    switch (action) {
      case RevealAction():
        _applyReveal(playSystemTurn: false);
      case PlayCardAction(:final cardId):
        final error = _applyPlayCard(actor, findMatchCard(match, cardId)!);
        if (error != null) return error;
      case UseInitialEffectAction(:final choice):
        final error = _applyUseInitialEffect(actor, choice.resolve(match)!);
        if (error != null) return error;
      case ReadyAction():
        state = state!.copyWith(ready: {...state!.ready, actor});
        return null;
      case ClashAction():
        state = state!.copyWith(ready: const {});
        _applyClash(systemDecides: false);
        return null;
      case DeclineCommitmentAction():
        _applyDeclineCommitment(actor);
        return null;
    }
    if (state!.ready.isNotEmpty) state = state!.copyWith(ready: const {});
    return null;
  }

  static String? _explainOrNull(InvalidPlayReason? reason) =>
      reason == null ? null : explain(reason);

  /// Deja [initial] como estado de una partida recién empezada.
  void _begin(
    MatchViewState initial, {
    required String matchId,
    required bool recordHistory,
  }) {
    state = initial;
    _zones = snapshotZones(initial.match);
    _clashNumber = 0;
    _clashSnapshot = null;
    _matchId = matchId;
    _recorded = false;
    _recordHistory = recordHistory;
  }

  /// Primeras líneas del registro: el Initial Effect de cada uno, visto por
  /// [local].
  static List<String> _startLog(GameMatch match, Player local) => [
    'Match started. Your Initial Effect: '
        '${match.area(local).initialEffect.card.name}.',
    "Opponent's Initial Effect: "
        '${match.area(local.opponent).initialEffect.card.name}.',
  ];

  /// Revela las Creatures del próximo Clash. Si la partida sigue, el
  /// sistema juega sus cartas enseguida.
  void reveal() {
    if (state == null) return;
    if (_versusSink case final sink?) {
      sink(RevealAction(_local));
      return;
    }
    _applyReveal(playSystemTurn: true);
  }

  /// Revela las Creatures del próximo Clash y, si [playSystemTurn], deja
  /// que el sistema juegue sus cartas.
  void _applyReveal({required bool playSystemTurn}) {
    final match = state!.match;
    final events = <MatchEvent>[];

    final revealed = match.revealCreatures();
    for (final player in Player.values) {
      for (final card in revealed[player]!) {
        events.add(_revealEvent(player, card));
      }
    }
    if (playSystemTurn && match.phase == MatchPhase.play) {
      // El sistema puede jugar Effects que saquen de la mesa la Creature del
      // estudiante antes de usar Kindness: la carta que roba se lee del
      // Trophy Stack al usarla, no de la que estaba arriba del Deck al
      // empezar el turno.
      final trophiesBefore = match.area(_rival).trophyStack.length;
      final creatureBefore = match.area(_rival).creatureInPlay?.creature;
      for (final play in _opponent.playTurn(match)) {
        switch (play) {
          case EquippedItem(:final card):
            events.add(_rivalCardEvent(card));
          case PlayedEffect(:final card):
            events.add(_rivalCardEvent(card));
          case UsedInitialEffect():
            events.addAll(
              _opponentActiveEvents(
                match,
                play,
                trophiesBefore: trophiesBefore,
                creatureBefore: creatureBefore,
              ),
            );
        }
      }
    }
    _update([
      for (final event in events) '${event.caption}.',
      if (match.phase == MatchPhase.finished) ..._endMessages(match),
    ], newEvents: events);
  }

  /// Aviso de que el rival equipó un Item o jugó un Effect: la carta se ve
  /// en grande y viaja de su Hand a la mesa.
  MatchEvent _rivalCardEvent(MatchCard card) {
    final isItem = card is MatchCard<Item>;
    return MatchEvent(
      card: card.card,
      cardId: card.id,
      source: card,
      from: Zone(_rival, ZoneKind.hand),
      destination: Zone(_rival, isItem ? ZoneKind.creature : ZoneKind.effects),
      caption: isItem
          ? 'Opponent equipped ${card.card.name}'
          : 'Opponent played ${card.card.name}',
    );
  }

  /// Marca como visto el primer evento de la cola.
  void dismissEvent() {
    final current = state;
    if (current == null || current.events.isEmpty) return;
    state = current.copyWith(events: current.events.sublist(1));
  }

  /// Termina la animación de cartas en curso.
  void finishMoves() {
    final current = state;
    if (current == null || current.moves == null) return;
    state = current.copyWith(clearMoves: true);
  }

  MatchEvent _revealEvent(Player player, MatchCard card) {
    final destination = switch (card) {
      MatchCard<Creature>() => 'to the Clash',
      _ => player == _local ? 'to your hand' : "to the opponent's hand",
    };
    return MatchEvent(
      card: card.card,
      cardId: card.id,
      from: Zone(player, ZoneKind.deck),
      destination: Zone(
        player,
        card is MatchCard<Creature> ? ZoneKind.creature : ZoneKind.hand,
      ),
      caption: '${_who(player)} revealed ${card.card.name} → $destination',
    );
  }

  /// Eventos con los que el registro muestra la activa [play] que usó el
  /// rival (RF-15, CU-09).
  ///
  /// Kindness y Generosity muestran la carta que le sacaron al estudiante;
  /// Creativity, la Creature que jugó y, si un Effect la sacó de la mesa, la
  /// que reveló en su lugar. Las demás muestran la carta elegida o, si no
  /// eligen ninguna, su Initial Effect.
  List<MatchEvent> _opponentActiveEvents(
    GameMatch match,
    UsedInitialEffect play, {
    required int trophiesBefore,
    required MatchCard? creatureBefore,
  }) {
    final kind = play.kind;
    final name = initialEffectName(kind);
    final chosen = switch (play.choice) {
      CardChoice(:final card) => card,
      _ => null,
    };

    MatchEvent notice(String caption, {MatchCard? card, Zone? from, Zone? to}) {
      final shown = card ?? chosen;
      return MatchEvent(
        card: shown?.card ?? _activeCard(match, kind),
        cardId: shown?.id,
        from: from,
        destination: to,
        caption: caption,
      );
    }

    return switch (kind) {
      InitialEffectKind.recycle || InitialEffectKind.responsibility => [
        notice(
          'Opponent used $name: ${chosen!.card.name} goes back to their Deck',
          from: Zone(_rival, ZoneKind.discard),
          to: Zone(_rival, ZoneKind.deck),
        ),
      ],
      InitialEffectKind.leadership => [
        notice(
          'Opponent used $name: their Creature stays in play for 3 Clashes',
        ),
      ],
      InitialEffectKind.kindness => [
        if (_kindnessStolen(match, trophiesBefore) case final stolen?)
          notice(
            'Opponent used $name: they took ${stolen.card.name} from your Deck',
            card: stolen,
            from: Zone(_local, ZoneKind.deck),
            to: Zone(_rival, ZoneKind.trophy),
          )
        else
          notice('Opponent used $name'),
      ],
      InitialEffectKind.loyalty => [
        notice(
          'Opponent used $name: ${chosen!.card.name} returns to their Discard '
          'Stack',
          from: Zone(_rival, ZoneKind.trophy),
          to: Zone(_rival, ZoneKind.discard),
        ),
      ],
      InitialEffectKind.honesty => [
        notice(
          'Opponent used $name: they put the top cards back in their order',
        ),
      ],
      InitialEffectKind.creativity => [
        notice(
          'Opponent used $name: ${chosen!.card.name} replaces their Creature',
          from: Zone(_rival, ZoneKind.deck),
          to: Zone(_rival, ZoneKind.creature),
        ),
        ..._creativityReveal(match, chosen, creatureBefore),
      ],
      InitialEffectKind.generosity => [
        notice(
          'Opponent used $name: they took ${chosen!.card.name} from your hand',
          from: Zone(_local, ZoneKind.hand),
          to: Zone(_rival, ZoneKind.hand),
        ),
      ],
      InitialEffectKind.commitment => [
        notice('Opponent used $name: they win the Clash'),
      ],
      _ => [notice('Opponent used $name')],
    };
  }

  /// Carta del Initial Effect [kind] que usó el rival: la suya o, con
  /// Empathy, la del estudiante que copió.
  GameCard _activeCard(GameMatch match, InitialEffectKind kind) {
    final own = match.area(_rival).initialEffect.card;
    if (own.kind == kind) return own;
    final copied = match.area(_local).initialEffect.card;
    return copied.kind == kind ? copied : own;
  }

  /// Carta que Kindness acaba de robar: la que entró al Trophy Stack del
  /// rival después de [trophiesBefore] cartas.
  ///
  /// Se lee después de usarla porque, si un Effect del rival sacó de la
  /// mesa la Creature del estudiante, la partida reveló otra carta antes y la
  /// superior del Deck ya no es la que estaba ahí al empezar el turno.
  MatchCard? _kindnessStolen(GameMatch match, int trophiesBefore) {
    final trophies = match.area(_rival).trophyStack;
    return trophies.length > trophiesBefore ? trophies[trophiesBefore] : null;
  }

  /// Si Creativity jugó [chosen] y un Effect del estudiante la sacó de la
  /// mesa, la partida reveló otra Creature: se muestra como un revelado.
  List<MatchEvent> _creativityReveal(
    GameMatch match,
    MatchCard chosen,
    MatchCard? creatureBefore,
  ) {
    final inPlay = match.area(_rival).creatureInPlay;
    if (inPlay == null) return const [];
    final creature = inPlay.creature;
    if (creature.id == chosen.id || creature.id == creatureBefore?.id) {
      return const [];
    }
    return [_revealEvent(_rival, creature)];
  }

  /// Juega [card] de la Hand del jugador: equipa un Item o juega un
  /// Effect.
  ///
  /// Devuelve un mensaje en inglés si la jugada no está permitida, para
  /// mostrárselo al estudiante; `null` si se jugó.
  String? playCard(MatchCard card) {
    if (state == null) return null;
    if (_versusSink case final sink?) {
      return _sendLocal(sink, PlayCardAction(_local, card.id));
    }
    return _applyPlayCard(_local, card);
  }

  /// Envía una jugada de esta tablet en 1 vs 1, si se puede hacer ahora.
  String? _sendLocal(
    String? Function(VersusAction action) sink,
    VersusAction action,
  ) => checkVersusAction(action) ?? sink(action);

  /// [actor] juega [card] de su Hand. Las jugadas del rival se muestran con
  /// un aviso, como las del sistema.
  String? _applyPlayCard(Player actor, MatchCard card) {
    final match = state!.match;
    final messages = <String>[];
    final events = <MatchEvent>[];
    final mine = actor == _local;

    switch (card) {
      case MatchCard<Item>():
        final reason = match.checkEquipItem(actor, card);
        if (reason != null) return explain(reason);
        match.equipItem(actor, card);
        if (mine) {
          messages.add('You equipped ${card.card.name}.');
        } else {
          events.add(_rivalCardEvent(card));
        }
      case MatchCard<Effect>():
        final reason = match.checkPlayEffect(actor, card);
        if (reason != null) return explain(reason);
        final revealed = match.playEffect(actor, card);
        if (mine) {
          messages.add('You played ${card.card.name}.');
        } else {
          events.add(_rivalCardEvent(card));
        }
        for (final replacement in revealed[actor.opponent]!) {
          events.add(_revealEvent(actor.opponent, replacement));
        }
      default:
        return 'This card cannot be played.';
    }
    messages.addAll([for (final event in events) '${event.caption}.']);
    if (match.phase == MatchPhase.finished) {
      messages.addAll(_endMessages(match));
    }
    _update(messages, newEvents: events);
    return null;
  }

  /// Resuelve el Clash actual.
  ///
  /// Si el estudiante pierde y tiene Commitment sin usar, el Clash queda
  /// pendiente hasta que decida ([useInitialEffect] o [declineCommitment]).
  /// Si pierde el rival, su nivel decide si usa Commitment
  /// ([SystemOpponent.commitmentChoice]): si no lo usa, el Clash se aplica
  /// como se resolvió.
  ///
  /// En 1 vs 1 el estudiante avisa que está listo ("Ready"): el host
  /// resuelve el Clash cuando los dos lo están.
  void clash() {
    if (state == null) return;
    if (_versusSink case final sink?) {
      _sendLocal(sink, ReadyAction(_local));
      return;
    }
    _applyClash(systemDecides: true);
  }

  /// Resuelve el Clash actual. Si lo pierde el rival y tiene Commitment, lo
  /// decide el sistema si [systemDecides]; si no, el Clash espera a que el
  /// rival decida.
  void _applyClash({required bool systemDecides}) {
    final match = state!.match;
    _discardsBeforeClash = {
      for (final player in Player.values)
        player: match.area(player).discardStack.length,
    };
    _clashSnapshot = _ClashSnapshot.of(match, ++_clashNumber, _local);

    match.resolveClash();
    if (match.phase == MatchPhase.afterClash) {
      if (match.awaitingCommitment == _local) {
        _update(['You lost the Clash. You can use Commitment to win it.']);
        return;
      }
      if (!systemDecides) {
        _update([
          'Your opponent lost the Clash and decides if they use Commitment.',
        ]);
        return;
      }
      final choice = _opponent.commitmentChoice(match);
      if (choice == null) {
        match.declineCommitment();
      } else {
        match.useInitialEffect(_rival, choice);
        _finishCommitment(_rival, choice);
        return;
      }
    }
    _finishClash(match);
  }

  /// [actor] usó Commitment con [choice]: gana el Clash y, si eligió una
  /// Creature, esta va al Discard Stack de su rival.
  void _finishCommitment(Player actor, InitialEffectChoice choice) {
    final chosen = switch (choice) {
      CardChoice(:final card) => card,
      _ => null,
    };
    final mine = actor == _local;
    _finishClash(
      state!.match,
      first: [
        mine
            ? 'You used Commitment: you win the Clash.'
            : 'Opponent used Commitment: they win the Clash.',
        if (chosen != null)
          mine
              ? "${chosen.card.name} goes to your opponent's Discard Stack."
              : '${chosen.card.name} goes to your Discard Stack.',
      ],
      movedByCommitment: chosen,
    );
  }

  /// El estudiante decide no usar Commitment: el Clash se aplica como se
  /// resolvió. Puede usarlo en otro Clash.
  void declineCommitment() {
    if (state == null) return;
    if (_versusSink case final sink?) {
      _sendLocal(sink, DeclineCommitmentAction(_local));
      return;
    }
    _applyDeclineCommitment(_local);
  }

  void _applyDeclineCommitment(Player actor) {
    final match = state!.match;
    if (match.phase != MatchPhase.afterClash) return;
    match.declineCommitment();
    _finishClash(
      match,
      first: [
        actor == _local
            ? 'You decided not to use Commitment.'
            : 'Your opponent decided not to use Commitment.',
      ],
    );
  }

  /// El estudiante usa la habilidad activa de su Initial Effect con la
  /// elección [choice] (ver [GameMatch.useInitialEffect]).
  ///
  /// Devuelve un mensaje en inglés si no se puede usar, para mostrárselo al
  /// estudiante; `null` si se usó.
  String? useInitialEffect([InitialEffectChoice choice = const NoChoice()]) {
    if (state == null) return null;
    if (_versusSink case final sink?) {
      return _sendLocal(
        sink,
        UseInitialEffectAction(_local, ChoiceData.of(choice)),
      );
    }
    return _applyUseInitialEffect(_local, choice);
  }

  /// [actor] usa la habilidad activa de su Initial Effect.
  String? _applyUseInitialEffect(Player actor, InitialEffectChoice choice) {
    final match = state!.match;
    final reason = match.checkUseInitialEffect(actor, choice);
    if (reason != null) return explain(reason);
    final kind = match.activeKindOf(actor)!;

    if (actor != _local) {
      // La activa del rival se cuenta como la del sistema: las cartas que
      // se revelen por ella las muestra el propio aviso (Creativity) o
      // viajan con la animación de la mesa.
      final trophiesBefore = match.area(actor).trophyStack.length;
      final creatureBefore = match.area(actor).creatureInPlay?.creature;
      match.useInitialEffect(actor, choice);
      if (kind == InitialEffectKind.commitment) {
        _finishCommitment(actor, choice);
        return null;
      }
      final events = _opponentActiveEvents(
        match,
        UsedInitialEffect(kind: kind, choice: choice),
        trophiesBefore: trophiesBefore,
        creatureBefore: creatureBefore,
      );
      _update([
        for (final event in events) '${event.caption}.',
        if (match.phase == MatchPhase.finished) ..._endMessages(match),
      ], newEvents: events);
      return null;
    }

    final name = initialEffectName(kind);
    final chosen = choice is CardChoice ? choice.card : null;
    // Kindness roba una carta que nadie ha visto: se muestra al usarla.
    final stolen = kind == InitialEffectKind.kindness
        ? match.area(_rival).deck.first
        : null;

    final revealed = match.useInitialEffect(actor, choice);

    if (kind == InitialEffectKind.commitment) {
      _finishCommitment(actor, choice);
      return null;
    }

    final messages = [
      switch (kind) {
        InitialEffectKind.recycle || InitialEffectKind.responsibility =>
          'You used $name: ${chosen!.card.name} goes back to your Deck.',
        InitialEffectKind.leadership =>
          'You used $name: your Creature stays in play for 3 Clashes.',
        InitialEffectKind.kindness =>
          'You used $name: you took ${stolen!.card.name} from your '
              "opponent's Deck.",
        InitialEffectKind.loyalty =>
          'You used $name: ${chosen!.card.name} returns to your Discard '
              'Stack.',
        InitialEffectKind.honesty =>
          'You used $name: you put the top cards back in your order.',
        InitialEffectKind.creativity =>
          'You used $name: ${chosen!.card.name} replaces your Creature.',
        InitialEffectKind.generosity =>
          'You used $name: you took ${chosen!.card.name} from your '
              "opponent's hand.",
        _ => 'You used $name.',
      },
    ];
    final events = <MatchEvent>[
      if (stolen != null)
        MatchEvent(
          card: stolen.card,
          cardId: stolen.id,
          from: Zone(_rival, ZoneKind.deck),
          destination: Zone(_local, ZoneKind.trophy),
          caption: "You took ${stolen.card.name} from your opponent's Deck",
        ),
    ];
    for (final player in Player.values) {
      for (final card in revealed[player]!) {
        final event = _revealEvent(player, card);
        events.add(event);
        messages.add('${event.caption}.');
      }
    }
    if (match.phase == MatchPhase.finished) {
      messages.addAll(_endMessages(match));
    }
    _update(messages, newEvents: events);
    return null;
  }

  /// Registra cómo terminó el Clash que acaba de aplicarse.
  ///
  /// Si el perdedor tiene Tolerance y sus Creatures derrotadas vuelven a su
  /// Discard Stack en vez de ser trofeos, lo explica en el registro: si no,
  /// parecería que el ganador no recibió nada. [movedByCommitment] es la
  /// Creature que Commitment mandó al Discard Stack del rival, que no la
  /// salvó Tolerance.
  void _finishClash(
    GameMatch match, {
    List<String> first = const [],
    MatchCard? movedByCommitment,
  }) {
    final result = match.lastClashResult!;
    final snapshot = _clashSnapshot;
    final messages = [
      ...first,
      if (snapshot != null) ...[
        snapshot.header,
        explainClash(result, snapshot.one.stats, snapshot.two.stats),
      ],
      describe(result, local: _local),
    ];
    if (result case ClashWin(:final winner)) {
      final loser = winner == ClashSide.first ? Player.two : Player.one;
      if (match.hasPassive(loser, InitialEffectKind.tolerance)) {
        final saved = match
            .area(loser)
            .discardStack
            .skip(_discardsBeforeClash[loser] ?? 0)
            .whereType<MatchCard<Creature>>()
            .where((card) => card != movedByCommitment)
            .map((card) => card.card.name)
            .toList();
        if (saved.isNotEmpty) {
          final whose = loser == _local ? 'Your' : "Opponent's";
          final where = loser == _local
              ? 'your Discard Stack instead of the Trophy Stack'
              : "their Discard Stack instead of your Trophy Stack";
          messages.add('$whose Tolerance sends ${saved.join(', ')} to $where.');
        }
      }
    }
    _update(messages, lastResult: result, clashResult: result);
  }

  void _update(
    List<String> messages, {
    ClashResult? lastResult,
    ClashResult? clashResult,
    List<MatchEvent> newEvents = const [],
  }) {
    final current = state!;
    // Las cartas que cambiaron de zona se animan, salvo las que un aviso ya
    // muestra y lleva a su lugar.
    final after = snapshotZones(current.match);
    final moves = diffZones(
      _zones,
      after,
      ignore: {
        for (final event in newEvents)
          if (event.cardId != null) event.cardId!,
      },
    );
    // Si la Creature ganadora tiene Duration y sigue en la mesa, igual se
    // anima el golpe de vuelta a su casilla.
    if (clashResult case ClashWin(:final winner)) {
      final winnerPlayer = winner == ClashSide.first ? Player.one : Player.two;
      final survivor = current.match.area(winnerPlayer).creatureInPlay;
      if (survivor != null) {
        final zone = Zone(winnerPlayer, ZoneKind.creature);
        moves.insertAll(0, [
          MatchMove(card: survivor.creature, from: zone, to: zone),
          for (final item in survivor.items)
            MatchMove(card: item, from: zone, to: zone),
        ]);
      }
    }
    _zones = after;
    final allEvents = [...current.events, ...newEvents];
    final batch = moves.isEmpty
        ? current.moves
        : MoveBatch(id: ++_lastBatchId, moves: moves, clashResult: clashResult);
    final animating = allEvents.isNotEmpty || batch != null;
    state = MatchViewState(
      match: current.match,
      catalog: current.catalog,
      log: [...current.log, ...messages],
      revision: current.revision + 1,
      difficulty: current.difficulty,
      localPlayer: current.localPlayer,
      rivalName: current.rivalName,
      ready: current.ready,
      lastResult: lastResult ?? current.lastResult,
      events: allEvents,
      moves: batch,
      // El registro espera a que las cartas lleguen antes de contar qué pasó.
      logVisible: animating ? (current.logVisible ?? current.log.length) : null,
    );
    if (current.match.phase == MatchPhase.finished) {
      _recordFinished(current.match, current.difficulty, current.isVersus);
    }
  }

  /// Guarda la partida terminada en el historial del estudiante, una sola
  /// vez por partida (RF-09, CU-13).
  ///
  /// En 1 vs 1 se registra con la modalidad local y sin nivel. Una partida
  /// cancelada por desconexión nunca llega aquí (RF-18).
  void _recordFinished(
    GameMatch match,
    OpponentDifficulty difficulty,
    bool versus,
  ) {
    if (_recorded || !_recordHistory) return;
    _recorded = true;
    final repository = ref.read(matchHistoryRepositoryProvider);
    if (repository == null) return;
    final result = match.result;
    final (mine, theirs) = _trophies(result);
    final record = MatchRecord(
      id: _matchId,
      mode: versus ? MatchMode.localOneVsOne : MatchMode.vsSystem,
      difficulty: versus
          ? null
          : switch (difficulty) {
              OpponentDifficulty.easy => MatchDifficulty.easy,
              OpponentDifficulty.normal => MatchDifficulty.normal,
            },
      outcome: result.winner == null
          ? MatchOutcome.draw
          : result.winner == _local
          ? MatchOutcome.win
          : MatchOutcome.loss,
      myTrophies: mine,
      opponentTrophies: theirs,
      playedAt: DateTime.now(),
    );
    // Si no se puede guardar, la partida igual termina con normalidad.
    repository
        .record(record)
        .then(
          (_) => ref.invalidate(matchHistoryProvider),
          onError: (Object _) {},
        );
  }

  /// Trofeos de esta tablet y del rival en [result].
  (int, int) _trophies(MatchResult result) => _local == Player.one
      ? (result.trophiesOfOne, result.trophiesOfTwo)
      : (result.trophiesOfTwo, result.trophiesOfOne);

  String _who(Player player) => player == _local ? 'You' : 'Opponent';

  /// Líneas del registro cuando la partida termina: por qué terminó, qué pasa
  /// con las cartas de la mesa y el resultado. La última siempre empieza con
  /// "Match over.".
  List<String> _endMessages(GameMatch match) => [
    endReasonText(match, local: _local),
    'Creatures still on the table go back to their Discard Stacks without '
        'a Clash.',
    _endMessage(match),
  ];

  String _endMessage(GameMatch match) {
    final result = match.result;
    final (mine, theirs) = _trophies(result);
    final outcome = result.winner == null
        ? "It's a draw!"
        : result.winner == _local
        ? 'You win!'
        : 'You lose.';
    return 'Match over. $outcome Trophies: $mine - $theirs.';
  }
}

/// Explica en inglés por qué terminó la partida: un jugador se quedó sin
/// cartas para revelar la siguiente Creature.
///
/// [local] es el jugador de esta tablet.
String endReasonText(GameMatch match, {Player local = humanPlayer}) {
  final ranOut = match.ranOutOfCards;
  final who = switch ((
    ranOut.contains(local),
    ranOut.contains(local.opponent),
  )) {
    (true, true) => 'Both of you have',
    (true, false) => 'You have',
    (false, true) => 'Your opponent has',
    (false, false) => 'A player has',
  };
  return 'The match ends: $who no cards left to reveal a Creature.';
}

/// Explica en inglés, para el estudiante, por qué no puede jugar una carta.
String explain(InvalidPlayReason reason) => switch (reason) {
  InvalidPlayReason.wrongPhase => 'You can only play cards during a Clash.',
  InvalidPlayReason.notInHand => 'That card is not in your hand.',
  InvalidPlayReason.noCreatureInPlay => 'You need a Creature in play.',
  InvalidPlayReason.creatureAlreadyHasItem =>
    'Your Creature already has an Item.',
  InvalidPlayReason.classMismatch =>
    "This Item does not match your Creature's Class.",
  InvalidPlayReason.forbiddenRarity =>
    "Your Creature's Rarity cannot use this Item.",
  InvalidPlayReason.forbiddenByEnemy =>
    'Your opponent does not allow you to play this now.',
  InvalidPlayReason.alreadyUsed => 'You already used your Initial Effect.',
  InvalidPlayReason.noActiveAbility =>
    'Your Initial Effect has no ability to activate.',
  InvalidPlayReason.noValidTarget => 'There is nothing to use it on.',
  InvalidPlayReason.invalidChoice => 'That is not a valid choice.',
};

/// Describe en inglés el resultado de un Clash, visto por [local], el
/// jugador de esta tablet.
String describe(ClashResult result, {Player local = humanPlayer}) =>
    switch (result) {
      ClashWin(:final winner, :final reason) =>
        '${winner == sideOf(local) ? 'You win' : 'You lose'} the Clash '
            '${switch (reason) {
              WinReason.rarity => 'by Rarity',
              WinReason.power => 'by Power',
              WinReason.commitment => 'thanks to Commitment',
            }}.',
      ClashTie(:final reason) =>
        "Tie! ${reason == TieReason.sameClass ? 'Same Class' : 'Same Power'}. "
            'The next Clash decides it.',
    };

/// Explica en inglés, para el estudiante, qué regla decidió el Clash entre
/// las Creatures con los valores [first] y [second] (RF-04, CU-01).
String explainClash(ClashResult result, ClashStats first, ClashStats second) {
  String rarity(ClashStats stats) => _capitalize(stats.rarity.name);
  switch (result) {
    case ClashWin(:final winner, :final reason):
      final won = winner == ClashSide.first ? first : second;
      final lost = winner == ClashSide.first ? second : first;
      return switch (reason) {
        WinReason.rarity =>
          '${rarity(won)} beats ${rarity(lost)}: the higher Rarity wins.',
        WinReason.power =>
          'Both are ${rarity(won)} with different Classes, so Power decides: '
              '${won.power} beats ${lost.power}.',
        WinReason.commitment => 'Commitment turns the lost Clash into a win.',
      };
    case ClashTie(:final reason):
      final shared = first.classes
          .where(second.classes.contains)
          .map((c) => c.name)
          .join(', ');
      return switch (reason) {
        TieReason.sameClass =>
          'Both are ${rarity(first)} and share the Class $shared: '
              'it is a Tie, whatever the Power.',
        TieReason.samePower =>
          'Both are ${rarity(first)} with different Classes and the same '
              'Power (${first.power}): it is a Tie.',
      };
  }
}

/// Lado del Clash de [player]: `Player.one` es siempre [ClashSide.first].
ClashSide sideOf(Player player) =>
    player == Player.one ? ClashSide.first : ClashSide.second;

String _capitalize(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// Si [message] del registro es la línea que abre un Clash, para destacarla.
bool isClashHeader(String message) => message.startsWith('Clash ');

/// Una Creature enfrentada en un Clash, con sus valores en ese momento.
class _ClashSide {
  const _ClashSide(this.name, this.stats);

  final String name;
  final ClashStats stats;

  String get label =>
      '$name (${_capitalize(stats.rarity.name)} · Power ${stats.power} · '
      '${stats.classes.map((c) => c.name).join(', ')})';
}

/// Las dos Creatures de un Clash antes de resolverlo.
class _ClashSnapshot {
  const _ClashSnapshot(this.number, this.one, this.two, this.local);

  /// Toma las Creatures en la mesa de [match], o `null` si falta alguna.
  /// [local] es el jugador de esta tablet, que se nombra primero.
  static _ClashSnapshot? of(GameMatch match, int number, Player local) {
    _ClashSide? sideOf(Player player) {
      final inPlay = match.area(player).creatureInPlay;
      final stats = match.statsOf(player);
      if (inPlay == null || stats == null) return null;
      return _ClashSide(inPlay.creature.card.name, stats);
    }

    final one = sideOf(Player.one);
    final two = sideOf(Player.two);
    return one == null || two == null
        ? null
        : _ClashSnapshot(number, one, two, local);
  }

  final int number;

  /// Creature de `Player.one` ([ClashSide.first]).
  final _ClashSide one;

  /// Creature de `Player.two` ([ClashSide.second]).
  final _ClashSide two;

  /// Jugador de esta tablet.
  final Player local;

  /// Línea del registro que dice qué Creatures se enfrentaron.
  String get header {
    final (mine, theirs) = local == Player.one ? (one, two) : (two, one);
    return 'Clash $number · You: ${mine.label} vs Opponent: ${theirs.label}';
  }
}

/// Partida en curso de la pantalla de juego.
final matchControllerProvider =
    NotifierProvider<MatchController, MatchViewState?>(MatchController.new);

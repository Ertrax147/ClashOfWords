import 'package:game_engine/game_engine.dart';

/// Una jugada de la partida 1 vs 1 que viaja entre las tablets (RF-17).
///
/// Las cartas se nombran por el id de su [MatchCard], que es el mismo en las
/// dos tablets porque ambas arman la partida con los mismos mazos y la misma
/// semilla. El cliente propone jugadas; el host las valida con el motor, las
/// aplica y las reenvía numeradas para que el cliente las aplique igual.
sealed class VersusAction {
  const VersusAction(this.actor);

  /// Jugador que hace la jugada.
  final Player actor;

  /// Nombre del tipo en el JSON.
  String get type;

  /// Convierte la jugada a JSON.
  Map<String, Object?> toJson() => {
    'type': type,
    'actor': actor.name,
    ..._fields(),
  };

  Map<String, Object?> _fields() => const {};

  /// Lee una jugada de [json]. Lanza [FormatException] si no la reconoce.
  static VersusAction fromJson(Map<String, Object?> json) {
    final actor = Player.values.byName(json['actor'] as String);
    return switch (json['type']) {
      'reveal' => RevealAction(actor),
      'playCard' => PlayCardAction(actor, json['card'] as int),
      'useInitialEffect' => UseInitialEffectAction(
        actor,
        ChoiceData.fromJson(json['choice'] as Map<String, Object?>),
      ),
      'ready' => ReadyAction(actor),
      'clash' => ClashAction(actor),
      'declineCommitment' => DeclineCommitmentAction(actor),
      final other => throw FormatException('Unknown action $other'),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is VersusAction &&
      other.runtimeType == runtimeType &&
      _sameJson(other.toJson(), toJson());

  @override
  int get hashCode => Object.hash(runtimeType, actor);
}

/// Revela las Creatures del próximo Clash. Cualquiera de los dos puede
/// pedirlo.
final class RevealAction extends VersusAction {
  /// Crea la jugada.
  const RevealAction(super.actor);

  @override
  String get type => 'reveal';
}

/// Equipa un Item o juega un Effect de la Hand.
final class PlayCardAction extends VersusAction {
  /// Crea la jugada de la carta [cardId].
  const PlayCardAction(super.actor, this.cardId);

  /// Id de la [MatchCard] jugada.
  final int cardId;

  @override
  String get type => 'playCard';

  @override
  Map<String, Object?> _fields() => {'card': cardId};
}

/// Usa la habilidad activa del Initial Effect, incluido Commitment.
final class UseInitialEffectAction extends VersusAction {
  /// Crea la jugada con la elección [choice].
  const UseInitialEffectAction(super.actor, this.choice);

  /// Lo que eligió el jugador.
  final ChoiceData choice;

  @override
  String get type => 'useInitialEffect';

  @override
  Map<String, Object?> _fields() => {'choice': choice.toJson()};
}

/// El jugador terminó de jugar cartas y está listo para el Clash.
final class ReadyAction extends VersusAction {
  /// Crea la jugada.
  const ReadyAction(super.actor);

  @override
  String get type => 'ready';
}

/// Resuelve el Clash. Solo la emite el host, cuando los dos están listos.
final class ClashAction extends VersusAction {
  /// Crea la jugada.
  const ClashAction(super.actor);

  @override
  String get type => 'clash';
}

/// El perdedor del Clash decide no usar Commitment.
final class DeclineCommitmentAction extends VersusAction {
  /// Crea la jugada.
  const DeclineCommitmentAction(super.actor);

  @override
  String get type => 'declineCommitment';
}

/// Una [InitialEffectChoice] escrita con ids de cartas, para enviarla.
sealed class ChoiceData {
  const ChoiceData();

  /// Escribe [choice] con los ids de sus cartas.
  factory ChoiceData.of(InitialEffectChoice choice) => switch (choice) {
    NoChoice() => const NoChoiceData(),
    CardChoice(:final card) => CardChoiceData(card.id),
    ReorderChoice(:final own, :final enemy) => ReorderChoiceData(
      own: [for (final card in own) card.id],
      enemy: [for (final card in enemy) card.id],
    ),
  };

  /// Lee la elección de [json].
  factory ChoiceData.fromJson(Map<String, Object?> json) =>
      switch (json['kind']) {
        'none' => const NoChoiceData(),
        'card' => CardChoiceData(json['card'] as int),
        'reorder' => ReorderChoiceData(
          own: _ints(json['own']),
          enemy: _ints(json['enemy']),
        ),
        final other => throw FormatException('Unknown choice $other'),
      };

  /// Convierte la elección a JSON.
  Map<String, Object?> toJson();

  /// Arma la elección con las cartas de [match], o `null` si alguna no
  /// existe en la partida.
  InitialEffectChoice? resolve(GameMatch match);
}

/// La habilidad no necesita elegir nada.
final class NoChoiceData extends ChoiceData {
  /// Crea la elección vacía.
  const NoChoiceData();

  @override
  Map<String, Object?> toJson() => {'kind': 'none'};

  @override
  InitialEffectChoice resolve(GameMatch match) => const NoChoice();
}

/// Se elige una carta.
final class CardChoiceData extends ChoiceData {
  /// Crea la elección de la carta [cardId].
  const CardChoiceData(this.cardId);

  /// Id de la carta elegida.
  final int cardId;

  @override
  Map<String, Object?> toJson() => {'kind': 'card', 'card': cardId};

  @override
  InitialEffectChoice? resolve(GameMatch match) {
    final card = findMatchCard(match, cardId);
    return card == null ? null : CardChoice(card);
  }
}

/// Se reordenan las cartas superiores de los Decks (Honesty).
final class ReorderChoiceData extends ChoiceData {
  /// Crea la elección con el nuevo orden de ambos Decks.
  const ReorderChoiceData({required this.own, required this.enemy});

  /// Ids del nuevo orden del Deck propio.
  final List<int> own;

  /// Ids del nuevo orden del Deck del rival.
  final List<int> enemy;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'reorder',
    'own': own,
    'enemy': enemy,
  };

  @override
  InitialEffectChoice? resolve(GameMatch match) {
    List<MatchCard>? cards(List<int> ids) {
      final found = [for (final id in ids) findMatchCard(match, id)];
      return found.contains(null) ? null : found.cast<MatchCard>();
    }

    final ownCards = cards(own);
    final enemyCards = cards(enemy);
    return ownCards == null || enemyCards == null
        ? null
        : ReorderChoice(own: ownCards, enemy: enemyCards);
  }
}

/// Todas las cartas de [match], estén donde estén.
Iterable<MatchCard> allMatchCards(GameMatch match) sync* {
  for (final player in Player.values) {
    final area = match.area(player);
    yield area.initialEffect;
    yield* area.deck;
    yield* area.hand;
    yield* area.discardStack;
    yield* area.trophyStack;
    yield* area.tiedCards;
    if (area.creatureInPlay case final inPlay?) {
      yield inPlay.creature;
      yield* inPlay.items;
    }
    for (final effect in area.effectsInPlay) {
      yield effect.effect;
    }
  }
}

/// La carta [id] de [match], o `null` si no está en la partida.
MatchCard? findMatchCard(GameMatch match, int id) {
  for (final card in allMatchCards(match)) {
    if (card.id == id) return card;
  }
  return null;
}

List<int> _ints(Object? raw) => [for (final item in raw as List) item as int];

bool _sameJson(Object? a, Object? b) {
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every((key) => b.containsKey(key) && _sameJson(a[key], b[key]));
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_sameJson(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

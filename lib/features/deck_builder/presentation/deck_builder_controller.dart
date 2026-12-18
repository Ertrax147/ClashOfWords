import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/auth_providers.dart';
import 'package:game_engine/game_engine.dart';

import '../domain/saved_deck.dart';

/// Mazo que el estudiante está armando en el Deck Builder (RF-03).
///
/// No deja pasar de [DeckRules.maxCopies] copias de una carta ni de
/// [DeckRules.maxCards] cartas, y explica por qué; lo que falta para llegar
/// al mínimo se explica en la pantalla, y guardar solo se permite con un mazo
/// válido.
class DeckBuilderController extends Notifier<SavedDeck> {
  @override
  SavedDeck build() {
    ref.watch(sessionProvider);
    return SavedDeck(id: _newId());
  }

  /// Agrega una copia de [card]. Si es un Initial Effect, pasa a ser el del
  /// mazo en vez de entrar al Deck.
  ///
  /// Devuelve un mensaje en inglés si no se pudo agregar, para mostrárselo al
  /// estudiante; `null` si se agregó.
  String? add(GameCard card) {
    if (card is InitialEffect) {
      state = state.copyWith(initialEffectId: card.id);
      return null;
    }
    if (state.copiesOf(card.id) >= DeckRules.maxCopies) {
      return 'You can have at most ${DeckRules.maxCopies} copies of '
          '${card.name}.';
    }
    if (state.cardCount >= DeckRules.maxCards) {
      return 'Your deck is full: it can have at most ${DeckRules.maxCards} '
          'cards. Remove one to add another.';
    }
    state = state.withCopies(card.id, state.copiesOf(card.id) + 1);
    return null;
  }

  /// Quita una copia de [card]. Si es un Initial Effect, lo quita del mazo.
  void remove(GameCard card) {
    if (card is InitialEffect) {
      if (state.initialEffectId == card.id) {
        state = state.copyWith(clearInitialEffect: true);
      }
      return;
    }
    state = state.withCopies(card.id, state.copiesOf(card.id) - 1);
  }

  /// Cambia el nombre del mazo.
  void rename(String name) => state = state.copyWith(name: name);

  /// Sigue armando un mazo que ya estaba guardado.
  void load(SavedDeck deck) => state = deck;

  /// Empieza un mazo vacío.
  void clear() => state = SavedDeck(id: _newId());

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();
}

/// Mazo en construcción del Deck Builder.
final deckBuilderProvider = NotifierProvider.autoDispose<DeckBuilderController, SavedDeck>(
  DeckBuilderController.new,
);

/// Explica en inglés, para el estudiante, qué regla del mazo no se cumple.
String explainDeckIssue(DeckIssue issue) => switch (issue) {
  TooFewCards(:final count, :final missing) =>
    'Your deck has $count cards. It needs at least ${DeckRules.minCards}: '
        'add $missing more.',
  TooManyCards(:final count, :final excess) =>
    'Your deck has $count cards. It can have at most ${DeckRules.maxCards}: '
        'remove $excess.',
  TooManyCopies(:final card, :final copies) =>
    'You can have at most ${DeckRules.maxCopies} copies of ${card.name} '
        '(you have $copies).',
  MissingInitialEffect() => 'Choose an Initial Effect.',
  InactiveCard(:final card) =>
    '${card.name} was disabled by your teacher: remove it from the deck.',
};

/// Aviso corto, en inglés, de lo que le falta a un mazo para poder guardarse.
///
/// Es la versión breve de [explainDeckIssue], para el aviso naranjo del panel
/// del mazo.
String deckHint(DeckIssue issue) => switch (issue) {
  TooFewCards(:final missing) =>
    '$missing more ${missing == 1 ? 'card' : 'cards'} needed',
  TooManyCards(:final excess) =>
    'Remove $excess ${excess == 1 ? 'card' : 'cards'}',
  TooManyCopies(:final card) =>
    'Too many copies of ${card.name} (max ${DeckRules.maxCopies})',
  MissingInitialEffect() => 'Choose an Initial Effect',
  InactiveCard(:final card) => '${card.name} was disabled',
};

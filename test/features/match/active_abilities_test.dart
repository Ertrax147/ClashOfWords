import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/match/presentation/match_controller.dart';
import 'package:clash_of_words/features/match/presentation/match_zones.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';

import 'match_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  Creature creature(Rarity rarity, [int skip = 0]) =>
      creatureOf(catalog, rarity, skip);

  /// Carta del catálogo con el [name] dado.
  T cardNamed<T extends GameCard>(String name) =>
      catalog.cardsOf<T>().firstWhere((card) => card.name == name);

  /// Partida sin barajar en la que el estudiante tiene [humanKind] y el
  /// sistema [systemKind]. Las Creatures salen en el orden dado.
  ({ProviderContainer container, MatchController controller}) start({
    required List<GameCard> human,
    required List<GameCard> system,
    required InitialEffectKind humanKind,
    InitialEffectKind systemKind = InitialEffectKind.respect,
  }) {
    final container = startGame(
      catalog,
      human: human,
      system: system,
      humanKind: humanKind,
      systemKind: systemKind,
    );
    return (container: container, controller: controllerOf(container));
  }

  group('using the active ability', () {
    test('is rejected outside the play phase, with a message', () {
      final game = start(
        human: [creature(Rarity.uncommon)],
        system: [creature(Rarity.common)],
        humanKind: InitialEffectKind.leadership,
      );

      expect(
        game.controller.useInitialEffect(),
        'You can only play cards during a Clash.',
      );
    });

    test('Leadership keeps the creature for 3 Clashes and is logged', () {
      final game = start(
        human: [creature(Rarity.uncommon)],
        system: [creature(Rarity.common), creature(Rarity.common, 1)],
        humanKind: InitialEffectKind.leadership,
      );
      game.controller.reveal();

      expect(game.controller.useInitialEffect(), isNull);

      final view = viewOf(game.container);
      expect(view.match.hasUsedActive(humanPlayer), isTrue);
      expect(
        view.match.area(humanPlayer).creatureInPlay!.remaining,
        ClashDuration(3),
      );
      expect(view.log.last, startsWith('You used Leadership'));
      expect(game.controller.useInitialEffect(), isNotNull);
    });

    test('Kindness shows the stolen card and puts it in the trophy stack', () {
      final game = start(
        human: [creature(Rarity.uncommon)],
        system: [
          creature(Rarity.common),
          creature(Rarity.common, 1),
          creature(Rarity.common, 2),
        ],
        humanKind: InitialEffectKind.kindness,
      );
      game.controller.reveal();
      final stolen = viewOf(game.container).match.area(systemPlayer).deck.first;

      expect(game.controller.useInitialEffect(), isNull);

      final view = viewOf(game.container);
      expect(view.match.area(humanPlayer).trophyStack, [stolen]);
      expect(view.events.last.card, stolen.card);
      expect(view.log.last, contains('you took ${stolen.card.name}'));
    });

    test('Recycle brings the chosen creature back to the deck', () {
      final game = start(
        human: [creature(Rarity.uncommon), creature(Rarity.uncommon, 1)],
        system: [creature(Rarity.common), creature(Rarity.common, 1)],
        humanKind: InitialEffectKind.recycle,
      );
      game.controller
        ..reveal()
        ..clash()
        ..reveal();
      final match = viewOf(game.container).match;
      final options = match.activeOptions(humanPlayer);
      expect(options, hasLength(1));

      expect(
        game.controller.useInitialEffect(CardChoice(options.single)),
        null,
      );

      final after = viewOf(game.container).match;
      expect(after.area(humanPlayer).deck, [options.single]);
      expect(
        viewOf(game.container).log.last,
        contains('goes back to your Deck'),
      );
    });

    test('is rejected with a message when there is nothing to act on', () {
      final game = start(
        human: [creature(Rarity.uncommon)],
        system: [creature(Rarity.common)],
        humanKind: InitialEffectKind.recycle,
      );
      game.controller.reveal();

      // Sin Creatures en el Discard Stack, Recycle no tiene sobre qué actuar.
      expect(
        game.controller.useInitialEffect(),
        'There is nothing to use it on.',
      );
    });

    test('Responsibility brings the chosen item back to the deck', () {
      final fireAxe = catalog.cardsOf<Item>().firstWhere(
        (item) => item.name == 'Fire Axe',
      );
      final game = start(
        human: [
          fireAxe,
          creature(Rarity.uncommon),
          creature(Rarity.uncommon, 1),
        ],
        system: [creature(Rarity.common), creature(Rarity.common, 1)],
        humanKind: InitialEffectKind.responsibility,
      );
      game.controller.reveal();
      final axe = viewOf(game.container).match.area(humanPlayer).hand.single;
      expect(game.controller.playCard(axe), isNull);
      game.controller
        ..clash()
        ..reveal();
      final options = viewOf(game.container).match.activeOptions(humanPlayer);
      expect(options, [axe]);

      expect(game.controller.useInitialEffect(CardChoice(axe)), isNull);

      final view = viewOf(game.container);
      expect(view.match.area(humanPlayer).deck, [axe]);
      expect(view.log.last, contains('Fire Axe goes back to your Deck'));
    });

    test('Loyalty brings a lost creature back to the discard stack', () {
      final game = start(
        human: [creature(Rarity.common), creature(Rarity.common, 1)],
        system: [creature(Rarity.rare), creature(Rarity.rare, 1)],
        humanKind: InitialEffectKind.loyalty,
      );
      game.controller
        ..reveal()
        ..clash()
        ..reveal();
      final lost = viewOf(game.container).match.activeOptions(humanPlayer);
      expect(lost, hasLength(1));

      expect(game.controller.useInitialEffect(CardChoice(lost.single)), null);

      final match = viewOf(game.container).match;
      expect(match.area(humanPlayer).discardStack, lost);
      expect(match.area(systemPlayer).trophyStack, isEmpty);
      expect(viewOf(game.container).log.last, contains('returns to your'));
    });

    test('Creativity plays the chosen creature from the deck', () {
      final game = start(
        human: [
          creature(Rarity.common),
          creature(Rarity.uncommon),
          creature(Rarity.rare),
        ],
        system: [creature(Rarity.common, 1)],
        humanKind: InitialEffectKind.creativity,
      );
      game.controller.reveal();
      final options = viewOf(game.container).match.activeOptions(humanPlayer);
      expect(options, hasLength(2));
      final chosen = options.last;

      expect(game.controller.useInitialEffect(CardChoice(chosen)), isNull);

      final view = viewOf(game.container);
      expect(view.match.area(humanPlayer).creatureInPlay!.creature, chosen);
      expect(view.log.last, contains('replaces your Creature'));
    });

    test('Generosity takes an item from the rival hand', () {
      // El rival equipa lo que puede apenas se revela; este Item no puede
      // equiparlo por su Class, así que se queda en su Hand.
      final rival = creature(Rarity.common);
      final item = catalog.cardsOf<Item>().firstWhere(
        (item) =>
            item.classes.isNotEmpty &&
            item.forbiddenRarities.isEmpty &&
            !item.canBeEquippedTo(rival),
      );
      final game = start(
        human: [creature(Rarity.uncommon)],
        system: [item, rival],
        humanKind: InitialEffectKind.generosity,
      );
      game.controller.reveal();
      final options = viewOf(game.container).match.activeOptions(humanPlayer);
      expect(options, hasLength(1));

      expect(
        game.controller.useInitialEffect(CardChoice(options.single)),
        null,
      );

      final match = viewOf(game.container).match;
      expect(match.area(humanPlayer).hand, options);
      expect(match.area(systemPlayer).hand, isEmpty);
      expect(
        viewOf(game.container).log.last,
        contains("from your opponent's hand"),
      );
    });
  });

  group('Commitment', () {
    // El estudiante tiene Common y el sistema Legendary: pierde por Rarity.
    ({ProviderContainer container, MatchController controller}) lostClash() {
      final game = start(
        human: [creature(Rarity.common), creature(Rarity.common, 1)],
        system: [creature(Rarity.rare), creature(Rarity.rare, 1)],
        humanKind: InitialEffectKind.commitment,
      );
      game.controller
        ..reveal()
        ..clash();
      return game;
    }

    test('waits for the student when the Clash is lost', () {
      final game = lostClash();

      final view = viewOf(game.container);
      expect(view.awaitingCommitment, isTrue);
      expect(view.match.phase, MatchPhase.afterClash);
      expect(view.match.area(systemPlayer).creatureInPlay, isNotNull);
      expect(view.lastResult, isNull);
    });

    test('using it wins the Clash and says so', () {
      final game = lostClash();

      expect(game.controller.useInitialEffect(), isNull);

      final view = viewOf(game.container);
      expect(view.awaitingCommitment, isFalse);
      expect(view.match.phase, MatchPhase.reveal);
      expect(
        view.lastResult,
        const ClashWin(ClashSide.first, WinReason.commitment),
      );
      expect(view.log, contains('You used Commitment: you win the Clash.'));
      expect(view.log.last, 'You win the Clash thanks to Commitment.');
      expect(view.match.area(humanPlayer).trophyStack, hasLength(1));
    });

    test('declining applies the Clash and keeps the ability for later', () {
      final game = lostClash();

      game.controller.declineCommitment();

      var view = viewOf(game.container);
      expect(view.awaitingCommitment, isFalse);
      expect(
        view.lastResult,
        const ClashWin(ClashSide.second, WinReason.rarity),
      );
      expect(view.match.hasUsedActive(humanPlayer), isFalse);

      // En el Clash siguiente vuelve a perder y la decisión se abre otra vez.
      game.controller
        ..reveal()
        ..clash();
      view = viewOf(game.container);
      expect(view.awaitingCommitment, isTrue);
    });

    test('a loss of the system with Commitment uses it without asking', () {
      final game = start(
        human: [creature(Rarity.rare)],
        system: [creature(Rarity.common)],
        humanKind: InitialEffectKind.respect,
        systemKind: InitialEffectKind.commitment,
      );
      game.controller
        ..reveal()
        ..clash();

      final view = viewOf(game.container);
      expect(view.awaitingCommitment, isFalse);
      expect(view.match.phase, MatchPhase.reveal);
      expect(view.match.hasUsedActive(systemPlayer), isTrue);
      expect(
        view.lastResult,
        const ClashWin(ClashSide.second, WinReason.commitment),
      );
      expect(
        view.log,
        contains('Opponent used Commitment: they win the Clash.'),
      );
      expect(view.match.area(systemPlayer).trophyStack, hasLength(1));
    });

    test('the Normal rival declines Commitment when the Clash costs it '
        'little', () {
      final container = startGame(
        catalog,
        human: [creature(Rarity.rare)],
        // Con 3 cartas en el Deck no es un Deck corto, y el Clash solo le
        // cuesta una carta: Normal prefiere guardar Commitment.
        system: [
          creature(Rarity.common),
          creature(Rarity.common, 1),
          creature(Rarity.common, 2),
          creature(Rarity.common, 3),
        ],
        humanKind: InitialEffectKind.respect,
        systemKind: InitialEffectKind.commitment,
        difficulty: OpponentDifficulty.normal,
      );
      controllerOf(container)
        ..reveal()
        ..clash();

      final view = viewOf(container);
      expect(view.awaitingCommitment, isFalse);
      expect(view.match.hasUsedActive(systemPlayer), isFalse);
      expect(
        view.lastResult,
        const ClashWin(ClashSide.first, WinReason.rarity),
      );
    });
  });

  group("the rival's active ability", () {
    test('the log shows the ability the rival used, with the card it moved', () {
      final game = start(
        human: [creature(Rarity.uncommon), creature(Rarity.uncommon, 1)],
        system: [creature(Rarity.common), creature(Rarity.common, 1)],
        humanKind: InitialEffectKind.respect,
        systemKind: InitialEffectKind.kindness,
      );
      game.controller.reveal();

      final view = viewOf(game.container);
      final stolen = view.match.area(systemPlayer).trophyStack.single;
      expect(view.match.area(humanPlayer).deck, isEmpty);
      expect(
        view.log,
        contains(
          'Opponent used Kindness: they took ${stolen.card.name} from your '
          'Deck.',
        ),
      );
      expect(
        view.events.any((event) => event.cardId == stolen.id),
        isTrue,
      );
    });

    test('the difficulty picks the rival that plays the turn', () {
      // El mismo caso que usa Kindness en Fácil: Normal no la usa porque al
      // Deck del estudiante le queda una sola carta y no va ganando.
      final container = startGame(
        catalog,
        human: [creature(Rarity.uncommon), creature(Rarity.uncommon, 1)],
        system: [creature(Rarity.common), creature(Rarity.common, 1)],
        humanKind: InitialEffectKind.respect,
        systemKind: InitialEffectKind.kindness,
        difficulty: OpponentDifficulty.normal,
      );
      controllerOf(container).reveal();

      final view = viewOf(container);
      expect(view.match.hasUsedActive(systemPlayer), isFalse);
      expect(
        view.log.any((line) => line.startsWith('Opponent used Kindness')),
        isFalse,
      );
    });

    test('Kindness names the card it actually stole after an Effect discarded '
        "the student's Creature", () {
      // Normal juega sus Effects antes de Kindness. Garbage Mountain saca de
      // la mesa a la Creature Usual del estudiante y revela otra carta, así
      // que la superior del Deck ya no es la que estaba al empezar el turno:
      // Kindness se lleva la siguiente.
      final garbageMountain = cardNamed<Effect>('Garbage Mountain');
      final doomed = catalog.cardsOf<Creature>().firstWhere(
        (card) =>
            card.cardClass.name == 'Usual' &&
            card.duration == ClashDuration.one,
      );
      final replacement = creature(Rarity.uncommon);
      final stolen = creature(Rarity.common, 1);
      final extra = creature(Rarity.common, 2);
      final container = startGame(
        catalog,
        human: [doomed, replacement, stolen, extra],
        system: [garbageMountain, creature(Rarity.common)],
        humanKind: InitialEffectKind.respect,
        systemKind: InitialEffectKind.kindness,
        difficulty: OpponentDifficulty.normal,
      );
      controllerOf(container).reveal();

      final view = viewOf(container);
      final replacementInPlay = view.match
          .area(humanPlayer)
          .creatureInPlay!
          .creature;
      expect(replacementInPlay.card, same(replacement));

      final stolenCard = view.match.area(systemPlayer).trophyStack.single;
      expect(stolenCard.card, same(stolen));
      expect(
        view.log,
        contains(
          'Opponent used Kindness: they took ${stolen.name} from your Deck.',
        ),
      );
      final event = view.events.firstWhere(
        (event) => event.caption.startsWith('Opponent used Kindness'),
      );
      expect(event.card, same(stolen));
      expect(event.cardId, stolenCard.id);
      // El aviso no puede quedarse con la carta precapturada del Deck.
      expect(event.cardId, isNot(replacementInPlay.id));
      expect(event.from, const Zone(humanPlayer, ZoneKind.deck));
      expect(event.destination, const Zone(systemPlayer, ZoneKind.trophy));
    });

    test('Generosity shows the card the rival took from the student hand', () {
      // Mutant Zoo le baja el Power a la Creature del estudiante y no puede
      // equiparse, así que Normal lo roba y lo juega en el mismo turno.
      final mutantZoo = cardNamed<Effect>('Mutant Zoo');
      final container = startGame(
        catalog,
        human: [mutantZoo, creature(Rarity.common)],
        system: [creature(Rarity.uncommon)],
        humanKind: InitialEffectKind.respect,
        systemKind: InitialEffectKind.generosity,
        difficulty: OpponentDifficulty.normal,
      );
      controllerOf(container).reveal();

      final view = viewOf(container);
      expect(view.match.area(humanPlayer).hand, isEmpty);
      expect(
        view.log,
        contains(
          'Opponent used Generosity: they took Mutant Zoo from your hand.',
        ),
      );
      final event = view.events.firstWhere(
        (event) => event.caption.startsWith('Opponent used Generosity'),
      );
      expect(event.card, same(mutantZoo));
      expect(event.from, const Zone(humanPlayer, ZoneKind.hand));
      expect(event.destination, const Zone(systemPlayer, ZoneKind.hand));
    });

    test('Creativity shows the Creature the rival played from its Deck', () {
      final strongest = creature(Rarity.rare);
      final container = startGame(
        catalog,
        human: [creature(Rarity.uncommon)],
        system: [creature(Rarity.common), strongest],
        humanKind: InitialEffectKind.respect,
        systemKind: InitialEffectKind.creativity,
        difficulty: OpponentDifficulty.normal,
      );
      controllerOf(container).reveal();

      final view = viewOf(container);
      expect(
        view.match.area(systemPlayer).creatureInPlay!.creature.card,
        same(strongest),
      );
      expect(
        view.log,
        contains(
          'Opponent used Creativity: ${strongest.name} replaces their '
          'Creature.',
        ),
      );
      final event = view.events.firstWhere(
        (event) => event.caption.startsWith('Opponent used Creativity'),
      );
      expect(event.card, same(strongest));
      expect(event.from, const Zone(systemPlayer, ZoneKind.deck));
      expect(event.destination, const Zone(systemPlayer, ZoneKind.creature));
    });

    test('Creativity also shows the Creature it reveals when an Effect '
        'discards the one it played', () {
      // El estudiante jugó Garbage Mountain (Usual, dura 2 Clashes) en el
      // primer Clash. En el segundo, Normal usa Creativity con una Creature
      // Usual: el Effect la descarta y la partida revela otra.
      final garbageMountain = cardNamed<Effect>('Garbage Mountain');
      final firstHuman = cardNamed<Creature>('Thinking Screwdriver');
      final secondHuman = creature(Rarity.uncommon);
      final firstSystem = cardNamed<Creature>('Surgeon Skeleton');
      final systemInPlay = cardNamed<Creature>('Electrician Power Plug');
      final chosen = cardNamed<Creature>('Dinosaur Rubbers');
      final revealed = cardNamed<Creature>('Laughing Goldfish');
      final container = startGame(
        catalog,
        human: [garbageMountain, firstHuman, secondHuman],
        system: [firstSystem, systemInPlay, chosen, revealed],
        humanKind: InitialEffectKind.respect,
        systemKind: InitialEffectKind.creativity,
        difficulty: OpponentDifficulty.normal,
      );
      final controller = controllerOf(container);
      controller.reveal();
      final effect = viewOf(container).match.area(humanPlayer).hand.single;
      expect(controller.playCard(effect), isNull);
      controller.clash();
      controller.reveal();

      final view = viewOf(container);
      expect(
        view.match.area(systemPlayer).creatureInPlay!.creature.card,
        same(revealed),
      );
      expect(
        view.match
            .area(systemPlayer)
            .discardStack
            .map((card) => card.card),
        containsAll([systemInPlay, chosen]),
      );
      expect(
        view.log,
        contains(
          'Opponent used Creativity: ${chosen.name} replaces their Creature.',
        ),
      );
      expect(
        view.log,
        contains('Opponent revealed ${revealed.name} → to the Clash.'),
      );
      final creativity = view.events.firstWhere(
        (event) => event.caption.startsWith('Opponent used Creativity'),
      );
      expect(creativity.card, same(chosen));
      expect(
        view.events.any(
          (event) =>
              event.card == revealed && event.caption.contains('revealed'),
        ),
        isTrue,
      );
    });
  });
}

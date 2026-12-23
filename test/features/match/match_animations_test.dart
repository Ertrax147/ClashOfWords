import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/match/presentation/match_screen.dart';
import 'package:clash_of_words/features/match/presentation/match_zones.dart';
import 'package:clash_of_words/features/match/presentation/widgets/card_view.dart';
import 'package:clash_of_words/features/match/presentation/widgets/clash_result_banner.dart';
import 'package:clash_of_words/features/match/presentation/widgets/event_overlay.dart';
import 'package:clash_of_words/features/match/presentation/widgets/move_layer.dart';
import 'package:clash_of_words/features/match/presentation/widgets/zone_keys.dart';
import 'package:flutter/material.dart';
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

  /// Partida en la que el estudiante gana el primer Clash por Rarity.
  ProviderContainer winningMatch() => startGame(
    catalog,
    human: [creatureOf(catalog, Rarity.uncommon)],
    system: [creatureOf(catalog, Rarity.common)],
    humanKind: InitialEffectKind.leadership,
  );

  Future<void> showMatch(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MatchScreen()),
      ),
    );
  }

  group('the cards of a Clash', () {
    testWidgets('are shown with the result and then sent to their piles', (
      tester,
    ) async {
      final container = winningMatch();
      controllerOf(container).reveal();
      skipEvents(container);
      await showMatch(tester, container);

      controllerOf(container).clash();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(MoveLayer), findsOne);
      // Las cartas siguen a la vista mientras se muestra el resultado, que
      // sale una sola vez, al centro de la mesa.
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        find.descendant(
          of: find.byType(MoveLayer),
          matching: find.text('You win the Clash by Rarity.'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(ClashResultBanner),
          matching: find.text('You win the Clash by Rarity.'),
        ),
        findsOne,
      );
      // La mesa de fondo todavía no cuenta lo que pasó: sin trofeos ni el
      // resultado en el registro.
      expect(find.text('No trophies'), findsNWidgets(2));
      expect(find.text('You win the Clash by Rarity.'), findsOne);

      await tester.pumpAndSettle();

      expect(find.byType(MoveLayer), findsNothing);
      expect(viewOf(container).moves, isNull);
      // Cuando las cartas llegan, la mesa y el registro lo cuentan, pero en
      // pantalla el resultado sigue saliendo una sola vez: el registro está
      // cerrado.
      expect(find.text('No trophies'), findsOne);
      expect(find.byType(ClashResultBanner), findsOne);
      expect(find.text('You win the Clash by Rarity.'), findsOne);
      expect(
        viewOf(container).visibleLog,
        contains('You win the Clash by Rarity.'),
      );
    });

    testWidgets('block the buttons until they arrive', (tester) async {
      final container = winningMatch();
      controllerOf(container).reveal();
      skipEvents(container);
      await showMatch(tester, container);
      controllerOf(container).clash();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('Reveal'), warnIfMissed: false);
      await tester.pump();

      expect(viewOf(container).match.phase, MatchPhase.reveal);
      expect(viewOf(container).events, isEmpty);

      await tester.pumpAndSettle();
      await tester.tap(find.text('Reveal'));
      await tester.pump();
      expect(viewOf(container).match.phase, isNot(MatchPhase.reveal));
    });

    testWidgets('are not animated when the system turns animations off', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final container = winningMatch();
      controllerOf(container).reveal();
      skipEvents(container);
      await showMatch(tester, container);

      controllerOf(container).clash();
      await tester.pump();
      await tester.pump();

      expect(viewOf(container).moves, isNull);
      expect(find.byType(MoveLayer), findsNothing);
    });

    Finder ghostOf(GameCard card) => find.descendant(
      of: find.byType(MoveLayer),
      matching: find.byWidgetPredicate((w) => w is CardView && w.card == card),
    );

    testWidgets(
      'lifts the winner, strikes the rival card, and goes to discard',
      (tester) async {
        final mine = creatureOf(catalog, Rarity.uncommon);
        final theirs = creatureOf(catalog, Rarity.common);
        final container = startGame(
          catalog,
          human: [mine],
          system: [theirs],
          humanKind: InitialEffectKind.leadership,
        );
        controllerOf(container).reveal();
        skipEvents(container);
        await showMatch(tester, container);
        final boardWinnerSize = tester.getSize(
          find.byWidgetPredicate((w) => w is CardView && w.card == mine),
        );

        controllerOf(container).clash();
        await tester.pump();
        // Tras el primer frame, MoveLayer inicia la animación.
        await tester.pump(const Duration(milliseconds: 10));
        final ghostSize = tester.getSize(ghostOf(mine));
        expect(ghostSize.height, closeTo(boardWinnerSize.height, 1));
        expect(ghostSize.width, closeTo(boardWinnerSize.width, 1));
        final startWinnerY = tester.getCenter(ghostOf(mine)).dy;
        final startLoserY = tester.getCenter(ghostOf(theirs)).dy;
        expect(startWinnerY, greaterThan(startLoserY));

        // Al terminar la elevación, la carta ganadora sube ligeramente.
        await tester.pump(MoveLayer.clashLift);
        final liftedWinnerY = tester.getCenter(ghostOf(mine)).dy;
        expect(liftedWinnerY, lessThan(startWinnerY));

        // Justo en el impacto, la ganadora alcanza la posición de la rival.
        await tester.pump(MoveLayer.clashPoise + MoveLayer.clashStrike);
        final strikeWinnerY = tester.getCenter(ghostOf(mine)).dy;
        expect(strikeWinnerY, closeTo(startLoserY, 15));

        await tester.pumpAndSettle();
        expect(find.byType(MoveLayer), findsNothing);
        expect(find.text('No trophies'), findsOne);
      },
    );

    testWidgets(
      'lifts, strikes, and returns to the table when the winner has Duration',
      (tester) async {
        final mine = catalog.cardsOf<Creature>().firstWhere(
          (c) => c.rarity == Rarity.epic && c.duration != ClashDuration.one,
        );
        final theirs = creatureOf(catalog, Rarity.common);
        final container = startGame(
          catalog,
          human: [mine],
          system: [theirs],
          humanKind: InitialEffectKind.leadership,
        );
        controllerOf(container).reveal();
        skipEvents(container);
        await showMatch(tester, container);

        controllerOf(container).clash();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 10));
        final homeY = tester.getCenter(ghostOf(mine)).dy;
        final rivalY = tester.getCenter(ghostOf(theirs)).dy;

        await tester.pump(
          MoveLayer.clashLift + MoveLayer.clashPoise + MoveLayer.clashStrike,
        );
        expect(tester.getCenter(ghostOf(mine)).dy, closeTo(rivalY, 15));

        // Tras regresar, la ganadora vuelve a su casilla mientras el rival
        // viaja al Trophy Stack.
        await tester.pump(MoveLayer.clashReturn);
        expect(tester.getCenter(ghostOf(mine)).dy, closeTo(homeY, 2));

        await tester.pumpAndSettle();
        expect(find.byType(MoveLayer), findsNothing);
        expect(
          viewOf(container).match.area(Player.one).creatureInPlay?.creature.card,
          mine,
        );
        expect(find.text('No trophies'), findsOne);
      },
    );

    testWidgets(
      'also strikes downward when the opponent wins the Clash',
      (tester) async {
        final mine = creatureOf(catalog, Rarity.common);
        final theirs = creatureOf(catalog, Rarity.rare);
        final container = startGame(
          catalog,
          human: [mine],
          system: [theirs],
          humanKind: InitialEffectKind.leadership,
        );
        controllerOf(container).reveal();
        skipEvents(container);
        await showMatch(tester, container);

        controllerOf(container).clash();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 10));
        final humanY = tester.getCenter(ghostOf(mine)).dy;
        final systemY = tester.getCenter(ghostOf(theirs)).dy;
        expect(systemY, lessThan(humanY));

        await tester.pump(
          MoveLayer.clashLift + MoveLayer.clashPoise + MoveLayer.clashStrike,
        );
        expect(tester.getCenter(ghostOf(theirs)).dy, closeTo(humanY, 15));

        await tester.pumpAndSettle();
        expect(find.byType(MoveLayer), findsNothing);
      },
    );

    testWidgets('bounces both Creatures on a Tie and leaves them in place', (tester) async {
      final mine = creatureOf(catalog, Rarity.common, 0);
      final theirs = catalog.cardsOf<Creature>().firstWhere(
        (c) =>
            c.rarity == Rarity.common &&
            c.cardClass == mine.cardClass &&
            c.id != mine.id,
      );
      final container = startGame(
        catalog,
        human: [mine],
        system: [theirs],
        humanKind: InitialEffectKind.leadership,
        systemKind: InitialEffectKind.leadership,
      );
      controllerOf(container).reveal();
      skipEvents(container);
      await showMatch(tester, container);

      controllerOf(container).clash();
      expect(viewOf(container).moves?.clashResult, isA<ClashTie>());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      final startMineY = tester.getCenter(ghostOf(mine)).dy;
      final startTheirsY = tester.getCenter(ghostOf(theirs)).dy;

      // Chocan a medio camino: ninguna llega al lugar de la otra.
      await tester.pump(MoveLayer.clashImpactAt);
      final hitMineY = tester.getCenter(ghostOf(mine)).dy;
      final hitTheirsY = tester.getCenter(ghostOf(theirs)).dy;
      expect(hitMineY, lessThan(startMineY - 5));
      expect(hitTheirsY, greaterThan(startTheirsY + 5));
      expect(hitMineY, greaterThan(hitTheirsY));

      // Y vuelven a su casilla antes de apartarse.
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.getCenter(ghostOf(mine)).dy, closeTo(startMineY, 2));
      expect(tester.getCenter(ghostOf(theirs)).dy, closeTo(startTheirsY, 2));

      await tester.pumpAndSettle();
      expect(find.byType(MoveLayer), findsNothing);
    });

    testWidgets('keeps equipped items behind their Creatures during the Clash', (
      tester,
    ) async {
      final mine = creatureOf(catalog, Rarity.uncommon);
      final theirs = creatureOf(catalog, Rarity.common);
      // Items universales sin cambio de Rarity para no alterar el resultado.
      final genericItems = catalog
          .cardsOf<Item>()
          .where(
            (item) =>
                item.isUniversal &&
                item.forbiddenRarities.isEmpty &&
                item.grantedRarity == null,
          )
          .take(2)
          .toList();
      final myItem = genericItems[0];
      final theirItem = genericItems[1];
      final container = startGame(
        catalog,
        human: [myItem, mine],
        system: [theirItem, theirs],
        humanKind: InitialEffectKind.leadership,
      );
      controllerOf(container).reveal();
      skipEvents(container);
      final humanHand = viewOf(container).match.area(Player.one).hand;
      expect(controllerOf(container).playCard(humanHand.single), isNull);
      skipEvents(container);
      await showMatch(tester, container);

      controllerOf(container).clash();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));

      final paintedCards = tester
          .widgetList<CardView>(
            find.descendant(
              of: find.byType(MoveLayer),
              matching: find.byType(CardView),
            ),
          )
          .map((view) => view.card)
          .toList();

      expect(paintedCards.indexOf(myItem), lessThan(paintedCards.indexOf(mine)));
      expect(
        paintedCards.indexOf(theirItem),
        lessThan(paintedCards.indexOf(theirs)),
      );
      expect(
        paintedCards.indexOf(theirs),
        lessThan(paintedCards.indexOf(mine)),
      );

      await tester.pumpAndSettle();
      expect(find.byType(MoveLayer), findsNothing);
    });

    testWidgets(
      'keeps equipped items behind their Creatures even when item id is higher',
      (tester) async {
        final mine = creatureOf(catalog, Rarity.uncommon);
        final theirs = creatureOf(catalog, Rarity.common);
        final genericItems = catalog
            .cardsOf<Item>()
            .where((item) => item.isUniversal)
            .take(2)
            .toList();
        final myItem = genericItems[0];
        final theirItem = genericItems[1];
        // En partidas barajadas, diffZones ordena por id y puede dejar el Item
        // después de la Creature; MoveLayer igual debe dibujarlo detrás.
        final batch = MoveBatch(
          id: 1,
          clashResult: const ClashWin(ClashSide.first, WinReason.rarity),
          moves: [
            MatchMove(
              card: MatchCard<Creature>(id: 1, owner: Player.one, card: mine),
              from: const Zone(Player.one, ZoneKind.creature),
              to: const Zone(Player.one, ZoneKind.discard),
            ),
            MatchMove(
              card: MatchCard<Creature>(id: 2, owner: Player.two, card: theirs),
              from: const Zone(Player.two, ZoneKind.creature),
              to: const Zone(Player.one, ZoneKind.trophy),
            ),
            MatchMove(
              card: MatchCard<Item>(id: 98, owner: Player.one, card: myItem),
              from: const Zone(Player.one, ZoneKind.creature),
              to: const Zone(Player.one, ZoneKind.discard),
            ),
            MatchMove(
              card: MatchCard<Item>(id: 99, owner: Player.two, card: theirItem),
              from: const Zone(Player.two, ZoneKind.creature),
              to: const Zone(Player.one, ZoneKind.trophy),
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ZoneKeyScope(
              child: Stack(
                children: [
                  Column(
                    children: [
                      const ZoneMarker(
                        zone: Zone(Player.two, ZoneKind.creature),
                        child: SizedBox(width: 100, height: 140),
                      ),
                      const ZoneMarker(
                        zone: Zone(Player.one, ZoneKind.creature),
                        child: SizedBox(width: 100, height: 140),
                      ),
                      const ZoneMarker(
                        zone: Zone(Player.one, ZoneKind.discard),
                        child: SizedBox(width: 100, height: 140),
                      ),
                      const ZoneMarker(
                        zone: Zone(Player.one, ZoneKind.trophy),
                        child: SizedBox(width: 120, height: 120),
                      ),
                    ],
                  ),
                  Positioned.fill(
                    child: MoveLayer(
                      batch: batch,
                      catalog: catalog,
                      onDone: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 10));

        final paintedCards = tester
            .widgetList<CardView>(
              find.descendant(
                of: find.byType(MoveLayer),
                matching: find.byType(CardView),
              ),
            )
            .map((view) => view.card)
            .toList();

        expect(
          paintedCards.indexOf(myItem),
          lessThan(paintedCards.indexOf(mine)),
        );
        expect(
          paintedCards.indexOf(theirItem),
          lessThan(paintedCards.indexOf(theirs)),
        );
        expect(
          paintedCards.indexOf(theirs),
          lessThan(paintedCards.indexOf(mine)),
        );

        await tester.pumpAndSettle();
      },
    );
  });

  group('a revealed card', () {
    testWidgets('travels to its place when the notice closes', (tester) async {
      final container = winningMatch();
      controllerOf(container).reveal();
      expect(viewOf(container).events, isNotEmpty);
      await showMatch(tester, container);
      // Hasta que aterrizan, las Creatures reveladas no están en la mesa.
      expect(find.text('Creature'), findsNWidgets(2));

      await tester.tap(find.byType(EventOverlay));
      await tester.pump(const Duration(milliseconds: 200));
      // Mientras viaja, el aviso sigue en pantalla.
      expect(viewOf(container).events, isNotEmpty);

      // Cada aviso se cierra solo al pasar su tiempo.
      for (var i = 0; i < 20 && viewOf(container).events.isNotEmpty; i++) {
        await tester.pump(EventOverlay.displayTime);
        await tester.pumpAndSettle();
      }

      expect(viewOf(container).events, isEmpty);
      expect(find.byType(EventOverlay), findsNothing);
      expect(find.text('Creature'), findsNothing);
    });
  });
}

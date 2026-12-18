import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/match/presentation/widgets/card_view.dart';
import 'package:clash_of_words/features/match/presentation/widgets/hand_fan.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_engine/game_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardCatalog catalog;

  setUpAll(() async {
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  List<MatchCard> handOf(int count) => [
    for (final (i, card) in catalog.cardsOf<Item>().take(count).indexed)
      MatchCard(id: i, card: card, owner: Player.one),
  ];

  Future<void> showFan(
    WidgetTester tester,
    List<MatchCard> cards, {
    double width = 316,
    void Function(MatchCard card)? onTap,
  }) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // El visor de la carta agrandada lee la voz del dispositivo con Riverpod.
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: HandFan(
                  cards: cards,
                  catalog: catalog,
                  cardHeight: 200,
                  minCardHeight: 120,
                  hoverLift: true,
                  onTap: onTap,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Rect rectOf(WidgetTester tester, int index) =>
      tester.getRect(find.byType(CardView).at(index));

  group('the hand fan', () {
    testWidgets('overlaps the cards but keeps 48 px of each one visible', (
      tester,
    ) async {
      await showFan(tester, handOf(5));

      final cards = find.byType(CardView);
      expect(cards, findsNWidgets(5));
      for (var i = 1; i < 5; i++) {
        final step =
            rectOf(tester, i).center.dx - rectOf(tester, i - 1).center.dx;
        expect(step, greaterThanOrEqualTo(HandFan.minVisible - 1));
        // Están superpuestas: cada una tapa parte de la anterior.
        expect(step, lessThan(rectOf(tester, i).width));
      }
    });

    testWidgets('lifts and brings forward the card under the mouse', (
      tester,
    ) async {
      final hand = handOf(4);
      await showFan(tester, hand);
      final before = rectOf(tester, 1).top;

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      // El borde izquierdo de la segunda carta, que la tercera no tapa.
      await mouse.moveTo(rectOf(tester, 1).centerLeft + const Offset(12, 0));
      await tester.pumpAndSettle();

      // La carta bajo el mouse se dibuja al final, encima de las demás.
      final lifted = tester.widget<CardView>(find.byType(CardView).last);
      expect(lifted.card, hand[1].card);
      expect(rectOf(tester, 3).top, lessThan(before));

      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(
        tester.widget<CardView>(find.byType(CardView).last).card,
        hand[3].card,
      );
    });

    testWidgets('a tap plays the card and a long press shows it bigger', (
      tester,
    ) async {
      final hand = handOf(3);
      MatchCard? tapped;
      await showFan(tester, hand, onTap: (card) => tapped = card);

      await tester.tap(find.byType(CardView).last);
      expect(tapped, hand.last);

      await tester.longPress(find.byType(CardView).first);
      await tester.pumpAndSettle();
      // El visor compartido de cartas, con su botón Listen (RF-05, RF-06).
      expect(find.text('Listen'), findsOne);
    });

    testWidgets('shrinks the cards when many do not fit', (tester) async {
      await showFan(tester, handOf(6), width: 300);

      final height = tester
          .widget<CardView>(find.byType(CardView).first)
          .height;
      expect(height, lessThan(200));
      expect(height, greaterThanOrEqualTo(120));
      expect(tester.takeException(), isNull);
    });
  });
}

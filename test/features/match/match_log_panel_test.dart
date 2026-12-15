import 'package:clash_of_words/features/match/presentation/widgets/match_log_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const messages = ['Clash 1', 'You played Fire Axe.', 'You win the Clash.'];

  Future<void> showPanel(WidgetTester tester) => tester.pumpWidget(
    const MaterialApp(
      home: Scaffold(body: MatchLogPanel(messages: messages)),
    ),
  );

  group('the match log panel', () {
    testWidgets('shows only the last message by default', (tester) async {
      await showPanel(tester);

      expect(find.text('You win the Clash.'), findsOne);
      expect(find.text('Clash 1'), findsNothing);
      expect(find.text('You played Fire Axe.'), findsNothing);
      expect(find.text('Show log'), findsOne);
    });

    testWidgets('the "Show log" button meets the minimum tap target', (
      tester,
    ) async {
      await showPanel(tester);

      final button = tester.getSize(
        find.widgetWithText(OutlinedButton, 'Show log'),
      );
      expect(button.width, greaterThanOrEqualTo(48));
      expect(button.height, greaterThanOrEqualTo(48));
    });

    testWidgets('"Show log" opens the full log with every message', (
      tester,
    ) async {
      await showPanel(tester);

      await tester.tap(find.text('Show log'));
      await tester.pumpAndSettle();

      expect(find.text('Match log'), findsOne);
      for (final message in messages) {
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(message),
          ),
          findsOne,
        );
      }
    });

    testWidgets('"Hide log" closes the full log and shows the strip again', (
      tester,
    ) async {
      await showPanel(tester);
      await tester.tap(find.text('Show log'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Hide log'));
      await tester.pumpAndSettle();

      expect(find.text('Match log'), findsNothing);
      expect(find.text('Clash 1'), findsNothing);
      expect(find.text('You win the Clash.'), findsOne);
      expect(find.text('Show log'), findsOne);
    });
  });
}

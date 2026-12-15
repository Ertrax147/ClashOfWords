import 'package:clash_of_words/features/match/presentation/widgets/match_log_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const messages = ['Clash 1', 'You played Fire Axe.', 'You win the Clash.'];

  /// Muestra el panel en una columna, como en el panel derecho de la
  /// partida: abierto, ocupa el espacio libre.
  Future<void> showPanel(WidgetTester tester) => tester.pumpWidget(
    const MaterialApp(
      home: Scaffold(body: _Host(messages: messages)),
    ),
  );

  group('the match log panel', () {
    testWidgets('closed, it is only the "Show log" button', (tester) async {
      await showPanel(tester);

      expect(find.text('Show log'), findsOne);
      for (final message in messages) {
        expect(find.text(message), findsNothing);
      }
    });

    testWidgets('the button meets the minimum tap target', (tester) async {
      await showPanel(tester);

      final button = tester.getSize(find.byType(OutlinedButton));
      expect(button.width, greaterThanOrEqualTo(48));
      expect(button.height, greaterThanOrEqualTo(48));
    });

    testWidgets('"Show log" opens every message in the free space', (
      tester,
    ) async {
      await showPanel(tester);

      await tester.tap(find.text('Show log'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Hide log'), findsOne);
      for (final message in messages) {
        expect(find.text(message), findsOne);
      }
      // El mensaje más nuevo queda abajo.
      expect(
        tester.getTopLeft(find.text('You win the Clash.')).dy,
        greaterThan(tester.getTopLeft(find.text('Clash 1')).dy),
      );
    });

    testWidgets('"Hide log" closes it and leaves only the button', (
      tester,
    ) async {
      await showPanel(tester);
      await tester.tap(find.text('Show log'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Hide log'));
      await tester.pumpAndSettle();

      expect(find.text('Clash 1'), findsNothing);
      expect(find.text('You win the Clash.'), findsNothing);
      expect(find.text('Show log'), findsOne);
    });
  });
}

/// Columna que abre y cierra el panel como lo hace la pantalla de partida.
class _Host extends StatefulWidget {
  const _Host({required this.messages});

  final List<String> messages;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final panel = MatchLogPanel(
      messages: widget.messages,
      open: _open,
      onToggle: () => setState(() => _open = !_open),
    );
    return Column(
      children: [
        if (_open) Expanded(child: panel) else panel,
        const SizedBox(height: 40),
      ],
    );
  }
}

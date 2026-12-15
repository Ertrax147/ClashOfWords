import 'package:clash_of_words/app.dart';
import 'package:clash_of_words/features/auth/auth_providers.dart';
import 'package:clash_of_words/features/auth/domain/app_user.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sesión fija de estudiante, para no depender de `SharedPreferences`.
class _FixedSession extends SessionController {
  @override
  Future<AppUser?> build() async =>
      const Student(id: 'test-student', username: 'ana', courseId: '');
}

void main() {
  testWidgets('the home screen loads the cards and offers a match', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionProvider.overrideWith(_FixedSession.new)],
        child: const ClashOfWordsApp(),
      ),
    );
    // Dos vueltas: una para que SessionGate muestre el menú del estudiante,
    // y otra para que el catálogo (IO real) alcance a cargar.
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(find.text('Clash of Words'), findsOneWidget);
    expect(find.text('Play vs System (Easy)'), findsOneWidget);
  });
}

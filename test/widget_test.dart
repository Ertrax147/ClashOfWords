import 'package:clash_of_words/app.dart';
import 'package:clash_of_words/features/auth/auth_providers.dart';
import 'package:clash_of_words/features/auth/domain/app_user.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sesión fija de estudiante, para no depender de `SharedPreferences`.
class _FixedSession extends SessionController {
  @override
  Future<AppUser?> build() async =>
      const Student(id: 'test-student', username: 'ana', courseId: '');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the home screen loads the cards and offers a match', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionProvider.overrideWith(_FixedSession.new)],
        child: const ClashOfWordsApp(),
      ),
    );
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    // Sin `pumpAndSettle`: mientras se entrega el mazo inicial (RF-11) el
    // menú muestra un indicador de progreso que gira indefinidamente.
    for (
      var i = 0;
      i < 50 && find.text('Play a Clash').evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(find.text('ana'), findsOneWidget);
    expect(find.text('Play a Clash'), findsOneWidget);

    // La primera vez aparece "Starter Loot" con el mazo inicial (RF-11).
    expect(find.text('Starter Loot'), findsOneWidget);
    expect(find.text('22 Cards'), findsOneWidget);
    await tester.tap(find.text('Open Chest'));
    // El cofre tiembla y se abre (900 ms); después las cartas salen boca
    // abajo y "Skip" las revela de golpe.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('Understood'), findsNothing);
    await tester.tap(find.text('Skip'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Understood'), findsOneWidget);
    await tester.tap(find.text('Understood'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Starter Loot'), findsNothing);

    await tester.tap(find.text('Play a Clash'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    // Sin `pumpAndSettle`: la selección de modo tiene un indicador de
    // progreso mientras carga el catálogo, que gira indefinidamente.
    for (
      var i = 0;
      i < 50 && find.text('Play vs System (Easy)').evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(find.text('Play vs System (Easy)'), findsOneWidget);
  });
}

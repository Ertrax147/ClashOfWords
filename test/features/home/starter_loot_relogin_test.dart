import 'package:clash_of_words/features/auth/auth_providers.dart';
import 'package:clash_of_words/features/auth/data/local_auth_repository.dart';
import 'package:clash_of_words/features/auth/presentation/session_gate.dart';
import 'package:clash_of_words/features/collection/collection_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// Deja correr la E/S real (SharedPreferences, assets) y los frames.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  testWidgets(
    'a student created by the teacher gets the Starter Loot once, even '
    'after signing out and in again',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SessionGate()),
        ),
      );
      await settle(tester);

      // El profesor crea al alumno (misma ruta que el panel de cursos).
      await tester.runAsync(
        () => const LocalAuthRepository(
          teacherPin: '',
        ).createStudentProfile('usuario1', courseId: 'c1'),
      );

      final session = container.read(sessionProvider.notifier);
      await tester.runAsync(() => session.signInStudent('usuario1'));
      await settle(tester);
      expect(find.text('Starter Loot'), findsOneWidget);

      Future<int> cards() async {
        final collection = (await tester.runAsync(
          () => container.read(collectionProvider.future),
        ))!;
        return collection.copies.keys.fold<int>(
          0,
          (sum, id) => sum + collection.copiesOf(id),
        );
      }

      final granted = await cards();
      expect(granted, greaterThan(0));

      // Cierra el diálogo (Open Chest → Skip → Understood).
      await tester.tap(find.text('Open Chest'));
      await settle(tester);
      await tester.tap(find.text('Skip'));
      await settle(tester);
      await tester.tap(find.text('Understood'));
      await settle(tester);
      expect(find.text('Starter Loot'), findsNothing);

      // Cerrar sesión no abre otro Starter Loot.
      await tester.runAsync(session.signOut);
      await tester.pump();
      await settle(tester);
      expect(find.text('Starter Loot'), findsNothing);

      // Volver a entrar con el mismo alumno tampoco.
      await tester.runAsync(() => session.signInStudent('usuario1'));
      await settle(tester);
      expect(find.text('Starter Loot'), findsNothing);
      expect(await cards(), granted);
    },
  );
}

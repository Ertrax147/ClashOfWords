import 'package:clash_of_words/features/auth/auth_providers.dart';
import 'package:clash_of_words/features/auth/domain/app_user.dart';
import 'package:clash_of_words/features/auth/presentation/session_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sesión fija para los tests, sin pasar por `SharedPreferences`.
class _FixedSession extends SessionController {
  _FixedSession(this._user);

  final AppUser? _user;

  @override
  Future<AppUser?> build() async => _user;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // El menú del estudiante lee el perfil (coins) con SharedPreferences.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ProviderContainer containerWith(AppUser? user) {
    final container = ProviderContainer(
      overrides: [sessionProvider.overrideWith(() => _FixedSession(user))],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<void> pump(WidgetTester tester, ProviderContainer container) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SessionGate()),
      ),
    );
    await tester.pump();
  }

  testWidgets('shows the student login when no one is signed in', (
    tester,
  ) async {
    await pump(tester, containerWith(null));

    expect(find.text('Sign In'), findsOne);
  });

  testWidgets('the Teacher tab swaps the form inside the same card', (
    tester,
  ) async {
    await pump(tester, containerWith(null));

    await tester.tap(find.text('Teacher'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Sign In'), findsNothing);

    await tester.tap(find.text('Student'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Email'), findsNothing);
  });

  testWidgets("shows the student's menu for a student session", (tester) async {
    await pump(
      tester,
      containerWith(const Student(id: '1', username: 'ana', courseId: '')),
    );

    expect(find.text('Sign out'), findsOne);
  });

  testWidgets('shows the teacher panel for a teacher session', (tester) async {
    await pump(
      tester,
      containerWith(const Teacher(id: '1', displayName: 'Ms. Smith')),
    );

    expect(find.text('Welcome, Ms. Smith.'), findsOne);
  });
}

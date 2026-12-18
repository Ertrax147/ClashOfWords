import 'package:clash_of_words/features/auth/auth_providers.dart';
import 'package:clash_of_words/features/auth/domain/app_user.dart';
import 'package:clash_of_words/features/auth/domain/auth_repository.dart';
import 'package:clash_of_words/features/auth/presentation/student_login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Rechaza a cualquier estudiante, como `login-estudiante` con un nombre que
/// no existe (401 INVALID_CREDENTIALS).
class _RejectingAuth implements AuthRepository {
  int attempts = 0;

  @override
  Future<AppUser?> restoreSession() async => null;

  @override
  Future<Student> signInStudent(String username) async {
    attempts++;
    throw const AuthException(invalidCredentialsCode);
  }

  @override
  Future<TeacherChallenge> signInTeacher(String email, String password) =>
      throw UnimplementedError();

  @override
  Future<Teacher> verifyTeacherCode(TeacherChallenge challenge, String code) =>
      throw UnimplementedError();

  @override
  Future<void> signOut() async {}
}

void main() {
  testWidgets('an unknown username shows an error and re-enables Sign In', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = _RejectingAuth();
    final signIn = find.descendant(
      of: find.byKey(const ValueKey('student-form')),
      matching: find.text('Sign In'),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(auth)],
        child: const MaterialApp(home: StudentLoginScreen()),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    await tester.enterText(
      find.widgetWithText(TextField, 'Username'),
      'nobody',
    );
    await tester.tap(signIn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text('Username not found. Check it with your teacher.'),
      findsOneWidget,
    );

    // El botón vuelve a funcionar: se puede intentar de nuevo.
    await tester.tap(signIn);
    await tester.pump();
    expect(auth.attempts, 2);
  });
}

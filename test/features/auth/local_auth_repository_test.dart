import 'package:clash_of_words/features/auth/data/local_auth_repository.dart';
import 'package:clash_of_words/features/auth/domain/app_user.dart';
import 'package:clash_of_words/features/auth/domain/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('signInStudent', () {
    test('normalizes the username and creates a profile', () async {
      const repo = LocalAuthRepository(teacherPin: '');

      final student = await repo.signInStudent('  Ana  ');

      expect(student.username, 'ana');
      expect(student.id, isNotEmpty);
    });

    test('reuses the same profile on a later login', () async {
      const repo = LocalAuthRepository(teacherPin: '');

      final first = await repo.signInStudent('Ana');
      final second = await repo.signInStudent('ANA');

      expect(second.id, first.id);
    });
  });

  group('restoreSession', () {
    test('is null before anyone signs in', () async {
      const repo = LocalAuthRepository(teacherPin: '');

      expect(await repo.restoreSession(), isNull);
    });

    test('returns the student that signed in last', () async {
      const repo = LocalAuthRepository(teacherPin: '');
      final student = await repo.signInStudent('Ana');

      final restored = await repo.restoreSession();

      expect(restored, isA<Student>());
      expect((restored as Student).id, student.id);
    });

    test('is null again after signing out', () async {
      const repo = LocalAuthRepository(teacherPin: '');
      await repo.signInStudent('Ana');

      await repo.signOut();

      expect(await repo.restoreSession(), isNull);
    });
  });

  group('teacher login', () {
    test('a wrong password is rejected with INVALID_CREDENTIALS', () {
      const repo = LocalAuthRepository(teacherPin: '1234');

      expect(
        () => repo.signInTeacher(LocalAuthRepository.demoTeacherEmail, 'wrong'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            invalidCredentialsCode,
          ),
        ),
      );
    });

    test(
      'a wrong security code is rejected with INVALID_CREDENTIALS',
      () async {
        const repo = LocalAuthRepository(teacherPin: '1234');
        final challenge = await repo.signInTeacher(
          LocalAuthRepository.demoTeacherEmail,
          LocalAuthRepository.demoTeacherPassword,
        );

        expect(
          () => repo.verifyTeacherCode(challenge, '0000'),
          throwsA(
            isA<AuthException>().having(
              (e) => e.code,
              'code',
              invalidCredentialsCode,
            ),
          ),
        );
      },
    );

    test('the right credentials and code sign the teacher in', () async {
      const repo = LocalAuthRepository(teacherPin: '1234');
      final challenge = await repo.signInTeacher(
        LocalAuthRepository.demoTeacherEmail,
        LocalAuthRepository.demoTeacherPassword,
      );

      final teacher = await repo.verifyTeacherCode(challenge, '1234');

      expect(teacher.displayName, isNotEmpty);
      expect(await repo.restoreSession(), isA<Teacher>());
    });
  });
}

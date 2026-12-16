import 'package:clash_of_words/features/auth/data/local_auth_repository.dart';
import 'package:clash_of_words/features/auth/domain/app_user.dart';
import 'package:clash_of_words/features/teacher/courses/data/local_roster_repository.dart';
import 'package:clash_of_words/features/teacher/courses/domain/roster_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalAuthRepository auth;
  late LocalRosterRepository roster;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    auth = const LocalAuthRepository(teacherPin: '');
    roster = LocalRosterRepository(authRepository: auth);
  });

  group('createCourse', () {
    test('keeps the trimmed name and the year, and lists the course', () async {
      final course = await roster.createCourse('  4th grade  ', 2026);

      expect(course.name, '4th grade');
      expect(course.year, 2026);
      expect(course.id, isNotEmpty);
      final courses = await roster.courses();
      expect(courses.map((value) => value.id), contains(course.id));
    });

    test('a blank name is rejected with VALIDATION_ERROR', () async {
      expect(
        () => roster.createCourse('   ', 2026),
        throwsA(
          isA<RosterException>().having(
            (error) => error.code,
            'code',
            validationErrorCode,
          ),
        ),
      );
      expect(await roster.courses(), isEmpty);
    });

    test('a non-positive year is rejected with VALIDATION_ERROR', () async {
      for (final year in [0, -2026]) {
        expect(
          () => roster.createCourse('4th grade', year),
          throwsA(
            isA<RosterException>().having(
              (error) => error.code,
              'code',
              validationErrorCode,
            ),
          ),
          reason: 'year $year must be rejected',
        );
      }
      expect(await roster.courses(), isEmpty);
    });
  });

  group('createStudent', () {
    test('normalizes the username and starts with 100 coins', () async {
      final course = await roster.createCourse('4th grade', 2026);

      final student = await roster.createStudent('  Ana  ', course.id);

      expect(student.username, 'ana');
      expect(student.courseId, course.id);
      expect(student.coins, 100);
      expect(student.id, isNotEmpty);
      final students = await roster.students(course.id);
      expect(students.single.username, 'ana');
    });

    test('"Ana " and "ana" collide with USERNAME_TAKEN', () async {
      final course = await roster.createCourse('4th grade', 2026);
      await roster.createStudent('Ana ', course.id);

      for (final duplicate in ['ana', 'ANA', ' Ana ']) {
        expect(
          () => roster.createStudent(duplicate, course.id),
          throwsA(
            isA<RosterException>().having(
              (error) => error.code,
              'code',
              usernameTakenCode,
            ),
          ),
          reason: '$duplicate must collide with the first profile',
        );
      }
      expect(await roster.students(course.id), hasLength(1));
    });

    test('a username already used by the login collides too', () async {
      final course = await roster.createCourse('4th grade', 2026);
      await auth.signInStudent('Ana');

      expect(
        () => roster.createStudent('ana', course.id),
        throwsA(
          isA<RosterException>().having(
            (error) => error.code,
            'code',
            usernameTakenCode,
          ),
        ),
      );
    });

    test('the same username cannot be reused in another course', () async {
      final first = await roster.createCourse('First', 2026);
      final second = await roster.createCourse('Second', 2026);
      await roster.createStudent('ana', first.id);

      expect(
        () => roster.createStudent('Ana ', second.id),
        throwsA(
          isA<RosterException>().having(
            (error) => error.code,
            'code',
            usernameTakenCode,
          ),
        ),
      );
      expect(await roster.students(second.id), isEmpty);
    });

    test('lists the students of each course', () async {
      final first = await roster.createCourse('First', 2026);
      final second = await roster.createCourse('Second', 2026);
      await roster.createStudent('ana', first.id);
      await roster.createStudent('ben', second.id);

      expect((await roster.students(first.id)).map((s) => s.username), ['ana']);
      expect((await roster.students(second.id)).map((s) => s.username), [
        'ben',
      ]);
    });

    test('an unknown course is rejected with COURSE_NOT_FOUND', () async {
      expect(
        () => roster.createStudent('ana', 'missing'),
        throwsA(
          isA<RosterException>().having(
            (error) => error.code,
            'code',
            courseNotFoundCode,
          ),
        ),
      );
      expect(
        () => roster.students('missing'),
        throwsA(
          isA<RosterException>().having(
            (error) => error.code,
            'code',
            courseNotFoundCode,
          ),
        ),
      );
    });

    test('a blank username is rejected with VALIDATION_ERROR', () async {
      final course = await roster.createCourse('4th grade', 2026);

      expect(
        () => roster.createStudent('  ', course.id),
        throwsA(
          isA<RosterException>().having(
            (error) => error.code,
            'code',
            validationErrorCode,
          ),
        ),
      );
    });
  });

  group('student created by the teacher', () {
    test('can sign in with the local login and keeps its course', () async {
      final course = await roster.createCourse('4th grade', 2026);
      final created = await roster.createStudent('Ana ', course.id);

      final signedIn = await auth.signInStudent(' ANA ');

      expect(signedIn, isA<Student>());
      expect(signedIn.id, created.id);
      expect(signedIn.username, 'ana');
      expect(signedIn.courseId, course.id);

      final restored = await auth.restoreSession();
      expect(restored, isA<Student>());
      expect((restored! as Student).id, created.id);
      expect((restored as Student).courseId, course.id);
    });
  });

  group('storage failures', () {
    test('a failed course write is reported as STORAGE_ERROR', () async {
      final failing = LocalRosterRepository(
        authRepository: auth,
        write: (_, _) async => false,
      );

      await expectLater(
        failing.createCourse('4th grade', 2026),
        throwsA(
          isA<RosterException>().having(
            (error) => error.code,
            'code',
            storageErrorCode,
          ),
        ),
      );
      expect(await failing.courses(), isEmpty);
    });

    test(
      'a failed roster write removes the profile it had just created',
      () async {
        var writes = 0;
        final failing = LocalRosterRepository(
          authRepository: auth,
          write: (key, value) async {
            writes++;
            // La primera escritura es el curso; la segunda, el estudiante.
            if (writes == 2) return false;
            final prefs = await SharedPreferences.getInstance();
            return prefs.setString(key, value);
          },
        );
        final course = await failing.createCourse('4th grade', 2026);

        await expectLater(
          failing.createStudent('Ana ', course.id),
          throwsA(
            isA<RosterException>().having(
              (error) => error.code,
              'code',
              storageErrorCode,
            ),
          ),
        );

        expect(await failing.students(course.id), isEmpty);
        // El perfil se borró: el login crea uno nuevo, sin curso.
        final signedIn = await auth.signInStudent('ana');
        expect(signedIn.username, 'ana');
        expect(signedIn.courseId, '');
      },
    );
  });

  group('moveStudent and deleteStudent (CU-14)', () {
    test(
      'moving a student changes the course in the roster and the login',
      () async {
        final a = await roster.createCourse('5th A', 2026);
        final b = await roster.createCourse('5th B', 2026);
        await roster.createStudent('ana', a.id);

        final moved = await roster.moveStudent('Ana ', b.id);

        expect(moved.courseId, b.id);
        expect(await roster.students(a.id), isEmpty);
        expect((await roster.students(b.id)).single.username, 'ana');
        expect((await auth.signInStudent('ana')).courseId, b.id);
      },
    );

    test('moving to a missing course or a missing student fails', () async {
      final a = await roster.createCourse('5th A', 2026);
      await roster.createStudent('ana', a.id);

      await expectLater(
        roster.moveStudent('ana', 'nope'),
        throwsA(
          isA<RosterException>().having(
            (e) => e.code,
            'code',
            courseNotFoundCode,
          ),
        ),
      );
      await expectLater(
        roster.moveStudent('nobody', a.id),
        throwsA(
          isA<RosterException>().having(
            (e) => e.code,
            'code',
            studentNotFoundCode,
          ),
        ),
      );
    });

    test('deleting a student removes the account and its data', () async {
      final a = await roster.createCourse('5th A', 2026);
      await roster.createStudent('ana', a.id);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('profile_ana', '{}');
      await prefs.setString('collection_ana', '{}');

      await roster.deleteStudent('ana');

      expect(await roster.students(a.id), isEmpty);
      expect(prefs.getString('profile_ana'), isNull);
      expect(prefs.getString('collection_ana'), isNull);
      // El nombre queda libre y el login crea una cuenta nueva, sin curso.
      expect((await auth.signInStudent('ana')).courseId, '');
      await expectLater(
        roster.deleteStudent('nobody'),
        throwsA(
          isA<RosterException>().having(
            (e) => e.code,
            'code',
            studentNotFoundCode,
          ),
        ),
      );
    });
  });
}

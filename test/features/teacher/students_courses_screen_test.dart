import 'package:clash_of_words/features/auth/data/local_auth_repository.dart';
import 'package:clash_of_words/features/catalog/catalog_providers.dart';
import 'package:clash_of_words/features/catalog/data/asset_catalog_repository.dart';
import 'package:clash_of_words/features/catalog/domain/card_catalog.dart';
import 'package:clash_of_words/features/teacher/courses/data/local_roster_repository.dart';
import 'package:clash_of_words/features/teacher/courses/domain/course.dart';
import 'package:clash_of_words/features/teacher/courses/domain/roster_repository.dart';
import 'package:clash_of_words/features/teacher/courses/domain/student_account.dart';
import 'package:clash_of_words/features/teacher/courses/presentation/students_courses_screen.dart';
import 'package:clash_of_words/features/teacher/courses/roster_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Falla la primera carga de cursos y después delega en [delegate] (CR-04).
class _FlakyCoursesRoster implements RosterRepository {
  _FlakyCoursesRoster(this.delegate);

  final RosterRepository delegate;
  bool _failed = false;

  @override
  Future<List<Course>> courses() async {
    if (!_failed) {
      _failed = true;
      throw StateError('temporary failure');
    }
    return delegate.courses();
  }

  @override
  Future<Course> createCourse(String name, int year) =>
      delegate.createCourse(name, year);

  @override
  Future<List<StudentAccount>> students(String courseId) =>
      delegate.students(courseId);

  @override
  Future<StudentAccount> createStudent(String username, String courseId) =>
      delegate.createStudent(username, courseId);

  @override
  Future<StudentAccount> moveStudent(String username, String courseId) =>
      delegate.moveStudent(username, courseId);

  @override
  Future<void> deleteStudent(String username) =>
      delegate.deleteStudent(username);
}

/// Devuelve un curso pero falla al listar sus estudiantes como API-24.
class _MissingCourseRoster implements RosterRepository {
  _MissingCourseRoster(this.course);

  final Course course;

  @override
  Future<List<Course>> courses() async => [course];

  @override
  Future<List<StudentAccount>> students(String courseId) async =>
      throw const RosterException(courseNotFoundCode);

  @override
  Future<Course> createCourse(String name, int year) async =>
      throw UnimplementedError();

  @override
  Future<StudentAccount> createStudent(
    String username,
    String courseId,
  ) async => throw UnimplementedError();

  @override
  Future<StudentAccount> moveStudent(String username, String courseId) async =>
      throw UnimplementedError();

  @override
  Future<void> deleteStudent(String username) async =>
      throw UnimplementedError();
}

/// Saldo y cartas fijos, sin leer el catálogo ni SharedPreferences.
class _FixedProgress implements StudentProgressRepository {
  @override
  Future<StudentOverview> overview(String username) async =>
      const StudentOverview(coins: 250, totalCards: 22, distinctCards: 20);
}

double _fontSize(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  final size = paragraph.text.style?.fontSize;
  expect(size, isNotNull, reason: '"$text" has no resolved font size');
  return size!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalAuthRepository auth;
  late LocalRosterRepository roster;
  late CardCatalog catalog;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    auth = const LocalAuthRepository(teacherPin: '');
    roster = LocalRosterRepository(authRepository: auth);
    catalog = await AssetCatalogRepository().loadCatalog();
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    RosterRepository? repository,
  }) async {
    await tester.binding.setSurfaceSize(const Size(1000, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith((ref) => catalog),
          rosterRepositoryProvider.overrideWith((ref) => repository ?? roster),
          studentProgressRepositoryProvider.overrideWith(
            (ref) async => _FixedProgress(),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: StudentsCoursesScreen())),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDialog(WidgetTester tester, String button) async {
    await tester.tap(find.widgetWithText(FilledButton, button));
    await tester.pumpAndSettle();
  }

  testWidgets('creating a course lists it and opens its empty roster '
      '(AC-T009-1)', (tester) async {
    await pumpScreen(tester);
    expect(find.text('No courses yet. Create the first one.'), findsOneWidget);

    await openDialog(tester, 'New course');
    await tester.enterText(
      find.byKey(const ValueKey('course-name-field')),
      '  4th grade  ',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create course'));
    await tester.pumpAndSettle();

    // El curso aparece en la lista y como encabezado de sus estudiantes.
    expect(find.text('4th grade'), findsNWidgets(2));
    expect(find.text('Year ${DateTime.now().year}'), findsOneWidget);
    expect(find.text('No students yet.'), findsOneWidget);
    expect(find.text('No courses yet. Create the first one.'), findsNothing);
    expect(await roster.courses(), hasLength(1));
  });

  testWidgets('a course without a name is rejected by validation '
      '(AC-T009-1)', (tester) async {
    await pumpScreen(tester);

    await openDialog(tester, 'New course');
    await tester.enterText(
      find.byKey(const ValueKey('course-name-field')),
      '   ',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create course'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a course name.'), findsOneWidget);
    // El diálogo sigue abierto y no se guardó nada.
    expect(find.text('New course'), findsNWidgets(2));
    expect(await roster.courses(), isEmpty);
  });

  testWidgets('a missing or zero year is rejected by validation (CR-04)', (
    tester,
  ) async {
    await pumpScreen(tester);

    await openDialog(tester, 'New course');
    await tester.enterText(
      find.byKey(const ValueKey('course-name-field')),
      '4th grade',
    );
    await tester.enterText(find.byKey(const ValueKey('course-year-field')), '');
    await tester.tap(find.widgetWithText(FilledButton, 'Create course'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the year, for example 2026.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('course-year-field')),
      '0',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create course'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the year, for example 2026.'), findsOneWidget);
    expect(await roster.courses(), isEmpty);
  });

  testWidgets('a failed course load shows an error and Try again reloads '
      '(CR-04)', (tester) async {
    await pumpScreen(tester, repository: _FlakyCoursesRoster(roster));

    expect(find.text('Could not load the courses.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Could not load the courses.'), findsNothing);
    expect(find.text('No courses yet. Create the first one.'), findsOneWidget);
  });

  testWidgets('COURSE_NOT_FOUND in the students pane is explained (CR-08)', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      repository: _MissingCourseRoster(
        const Course(id: 'course-1', name: '4th grade', year: 2026),
      ),
    );

    expect(find.text('That course no longer exists.'), findsOneWidget);
    expect(find.text('Could not load the students.'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('adding a student shows the normalized username and the real '
      'balance of the account (AC-T009-2, AC-T009-3, CR-02)', (tester) async {
    final course = await roster.createCourse('4th grade', 2026);
    await pumpScreen(tester);

    expect(find.text('No students yet.'), findsOneWidget);
    await openDialog(tester, 'Add student');
    await tester.enterText(
      find.byKey(const ValueKey('student-username-field')),
      '  Ana  ',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create student'));
    await tester.pumpAndSettle();

    expect(find.text('ana'), findsOneWidget);
    // El saldo sale de la cuenta (perfil y colección), no del roster.
    expect(find.textContaining('250 coins'), findsOneWidget);
    expect(find.text('No students yet.'), findsNothing);
    final students = await roster.students(course.id);
    expect(students.single.username, 'ana');
  });

  testWidgets('selecting another course shows its own students (CR-04)', (
    tester,
  ) async {
    final first = await roster.createCourse('First', 2026);
    final second = await roster.createCourse('Second', 2026);
    await roster.createStudent('ana', first.id);
    await roster.createStudent('ben', second.id);
    await pumpScreen(tester);

    expect(find.text('ana'), findsOneWidget);
    expect(find.text('ben'), findsNothing);

    await tester.tap(find.widgetWithText(ListTile, 'Second'));
    await tester.pumpAndSettle();

    expect(find.text('ben'), findsOneWidget);
    expect(find.text('ana'), findsNothing);
  });

  testWidgets('a duplicate username shows USERNAME_TAKEN (AC-T009-2)', (
    tester,
  ) async {
    final course = await roster.createCourse('4th grade', 2026);
    await roster.createStudent('Ana', course.id);
    await pumpScreen(tester);

    await openDialog(tester, 'Add student');
    await tester.enterText(
      find.byKey(const ValueKey('student-username-field')),
      'ana',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create student'));
    await tester.pumpAndSettle();

    expect(
      find.text('Username already taken (USERNAME_TAKEN)'),
      findsOneWidget,
    );
    // El diálogo sigue abierto para corregir el nombre.
    expect(find.text('Add student'), findsNWidgets(2));
    expect(await roster.students(course.id), hasLength(1));
  });

  testWidgets('a student without a username is rejected by validation '
      '(AC-T009-2)', (tester) async {
    final course = await roster.createCourse('4th grade', 2026);
    await pumpScreen(tester);

    await openDialog(tester, 'Add student');
    await tester.enterText(
      find.byKey(const ValueKey('student-username-field')),
      '   ',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create student'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a username.'), findsOneWidget);
    expect(await roster.students(course.id), isEmpty);
  });

  testWidgets('helper, error and floating label are at least 14 sp (RNF-10)', (
    tester,
  ) async {
    await roster.createCourse('4th grade', 2026);
    await pumpScreen(tester);

    await openDialog(tester, 'Add student');
    expect(
      _fontSize(tester, 'Saved in lowercase, without surrounding spaces.'),
      greaterThanOrEqualTo(14.0),
    );

    await tester.enterText(
      find.byKey(const ValueKey('student-username-field')),
      'ana',
    );
    await tester.pump();
    expect(_fontSize(tester, 'Username'), greaterThanOrEqualTo(14.0));

    await tester.enterText(
      find.byKey(const ValueKey('student-username-field')),
      '',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create student'));
    await tester.pumpAndSettle();
    expect(_fontSize(tester, 'Enter a username.'), greaterThanOrEqualTo(14.0));
  });

  group('student actions (CU-14)', () {
    Future<Course> courseWithAna(WidgetTester tester) async {
      final course = await roster.createCourse('5th A', 2026);
      await roster.createStudent('ana', course.id);
      await pumpScreen(tester);
      return course;
    }

    testWidgets('a student row shows the coins and cards', (tester) async {
      await courseWithAna(tester);

      expect(find.text('ana'), findsOneWidget);
      expect(find.text('250 coins · 22 cards (20 different)'), findsOneWidget);
    });

    testWidgets('View opens the coins and cards of the student', (
      tester,
    ) async {
      await courseWithAna(tester);

      await tester.tap(find.byTooltip('View ana'));
      await tester.pumpAndSettle();

      expect(find.text('Coins: '), findsOneWidget);
      expect(find.text('250'), findsOneWidget);
      expect(find.text('Cards: '), findsOneWidget);
      expect(find.text('22'), findsOneWidget);
    });

    testWidgets('Delete asks first and then removes the student', (
      tester,
    ) async {
      final course = await courseWithAna(tester);

      await tester.tap(find.byTooltip('Delete ana'));
      await tester.pumpAndSettle();
      expect(find.text('Delete ana?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect((await roster.students(course.id)), hasLength(1));

      await tester.tap(find.byTooltip('Delete ana'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete student'));
      await tester.pumpAndSettle();

      expect(find.text('No students yet.'), findsOneWidget);
      expect(await roster.students(course.id), isEmpty);
    });

    testWidgets('Move changes the course of the student', (tester) async {
      final from = await courseWithAna(tester);
      final to = await roster.createCourse('5th B', 2026);
      await tester.pumpWidget(const SizedBox());
      await pumpScreen(tester);

      await tester.tap(find.byTooltip('Move ana to another course'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Move student'));
      await tester.pumpAndSettle();

      expect(await roster.students(from.id), isEmpty);
      expect((await roster.students(to.id)).single.username, 'ana');
    });
  });
}

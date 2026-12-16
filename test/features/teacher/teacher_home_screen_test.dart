import 'package:clash_of_words/features/auth/auth_providers.dart';
import 'package:clash_of_words/features/auth/domain/app_user.dart';
import 'package:clash_of_words/features/auth/presentation/session_gate.dart';
import 'package:clash_of_words/features/collection/collection_providers.dart';
import 'package:clash_of_words/features/home/presentation/student_home_screen.dart';
import 'package:clash_of_words/features/profile/domain/player_profile.dart';
import 'package:clash_of_words/features/profile/profile_providers.dart';
import 'package:clash_of_words/features/teacher/cards/presentation/cards_admin_screen.dart';
import 'package:clash_of_words/features/teacher/codes/presentation/reward_codes_screen.dart';
import 'package:clash_of_words/features/teacher/courses/presentation/students_courses_screen.dart';
import 'package:clash_of_words/features/teacher/presentation/teacher_home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

  const teacher = Teacher(id: 'teacher-1', displayName: 'Ms. Smith');
  const student = Student(id: 'student-1', username: 'ana', courseId: '');
  const sections = ['Cards', 'Reward codes', 'Stats', 'Students & courses'];

  /// La etiqueta de una sección dentro del rail, para no confundirla con el
  /// título de la sección que muestra el contenido.
  Finder railItem(String label) => find.descendant(
    of: find.byType(NavigationRail),
    matching: find.text(label),
  );

  Future<void> pumpGate(WidgetTester tester, AppUser? user) async {
    final container = ProviderContainer(
      overrides: [sessionProvider.overrideWith(() => _FixedSession(user))],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SessionGate()),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// Panel del estudiante con el perfil y el mazo inicial ya resueltos, para
  /// que `pumpAndSettle` termine.
  Future<void> pumpStudentGate(WidgetTester tester) async {
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(() => _FixedSession(student)),
        profileProvider.overrideWith(
          (ref) => Stream.value(PlayerProfile(username: 'ana', coins: 100)),
        ),
        starterDeckGrantProvider.overrideWith((ref) async => null),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SessionGate()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a teacher session opens the panel with its four sections '
      '(AC-T008-1)', (tester) async {
    await pumpGate(tester, teacher);

    expect(find.byType(TeacherHomeScreen), findsOneWidget);
    expect(find.text('Teacher panel'), findsOneWidget);
    // El nombre va en el chip de la cuenta, sin un encabezado aparte.
    expect(find.text('Ms. Smith'), findsOneWidget);
    expect(find.textContaining('Welcome'), findsNothing);
    for (final section in sections) {
      expect(railItem(section), findsOneWidget);
    }
    // Cards es la sección inicial y ya está implementada.
    expect(find.byType(CardsAdminScreen), findsOneWidget);
    expect(find.text('Coming soon'), findsNothing);
  });

  testWidgets('every section shows Coming soon until it is implemented '
      '(AC-T008-1)', (tester) async {
    await pumpGate(tester, teacher);

    const expected = {'Stats': 'Statistics are not available yet.'};

    for (final entry in expected.entries) {
      await tester.tap(railItem(entry.key));
      await tester.pump();
      expect(find.text('Coming soon'), findsOneWidget);
      expect(find.text(entry.value), findsOneWidget);
    }
  });

  testWidgets('Reward codes opens the reward codes screen (AC-T010-1)', (
    tester,
  ) async {
    await pumpGate(tester, teacher);

    await tester.tap(railItem('Reward codes'));
    await tester.pumpAndSettle();

    expect(find.byType(RewardCodesScreen), findsOneWidget);
    expect(find.text('Coming soon'), findsNothing);
    expect(
      find.text('No reward codes yet. Create the first one.'),
      findsOneWidget,
    );
  });

  testWidgets('Students & courses opens the courses screen (AC-T009-1)', (
    tester,
  ) async {
    await pumpGate(tester, teacher);

    await tester.tap(railItem('Students & courses'));
    await tester.pumpAndSettle();

    expect(find.byType(StudentsCoursesScreen), findsOneWidget);
    expect(find.text('Coming soon'), findsNothing);
    expect(find.text('No courses yet. Create the first one.'), findsOneWidget);
  });

  testWidgets('a teacher session never shows the student menu (AC-T008-2)', (
    tester,
  ) async {
    await pumpGate(tester, teacher);

    expect(find.byType(NavigationRail), findsOneWidget);
    // El menú del estudiante ofrece "Play"; el panel del profesor no.
    expect(find.text('Play'), findsNothing);
  });

  testWidgets('a student session keeps the student menu (AC-T008-2)', (
    tester,
  ) async {
    await pumpStudentGate(tester);

    expect(find.byType(StudentHomeScreen), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(TeacherHomeScreen), findsNothing);
    expect(find.text('Ms. Smith'), findsNothing);
  });

  testWidgets('rail labels are at least 14 sp (RNF-10)', (tester) async {
    await pumpGate(tester, teacher);

    for (final section in sections) {
      final paragraph = tester.renderObject<RenderParagraph>(railItem(section));
      final fontSize = paragraph.text.style?.fontSize;
      expect(fontSize, isNotNull, reason: '$section has no resolved font size');
      expect(
        fontSize,
        greaterThanOrEqualTo(14.0),
        reason: '$section must be at least 14 sp',
      );
    }
  });

  testWidgets('rail destinations and sign out meet the 48x48 tap target', (
    tester,
  ) async {
    await pumpGate(tester, teacher);

    for (final section in sections) {
      final destination = find.ancestor(
        of: railItem(section),
        matching: find.byWidgetPredicate((widget) => widget is InkResponse),
      );
      expect(destination, findsOneWidget, reason: '$section has no tap target');
      final size = tester.getSize(destination);
      expect(
        size.width,
        greaterThanOrEqualTo(48.0),
        reason: '$section is too narrow',
      );
      expect(
        size.height,
        greaterThanOrEqualTo(48.0),
        reason: '$section is too short',
      );
    }

    final signOut = find.widgetWithText(TextButton, 'Sign out');
    expect(signOut, findsOneWidget);
    expect(tester.getSize(signOut).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(signOut).width, greaterThanOrEqualTo(48));
  });
}

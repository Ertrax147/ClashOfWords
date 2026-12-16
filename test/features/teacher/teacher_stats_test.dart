import 'package:clash_of_words/features/history/domain/match_history_repository.dart';
import 'package:clash_of_words/features/history/domain/match_record.dart';
import 'package:clash_of_words/features/teacher/courses/domain/course.dart';
import 'package:clash_of_words/features/teacher/courses/domain/roster_repository.dart';
import 'package:clash_of_words/features/teacher/courses/domain/student_account.dart';
import 'package:clash_of_words/features/teacher/courses/roster_providers.dart';
import 'package:clash_of_words/features/teacher/stats/data/local_stats_repository.dart';
import 'package:clash_of_words/features/teacher/stats/domain/stats_repository.dart';
import 'package:clash_of_words/features/teacher/stats/presentation/stats_screen.dart';
import 'package:clash_of_words/features/teacher/stats/stats_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

MatchRecord _record(
  String id,
  MatchOutcome outcome, {
  MatchMode mode = MatchMode.vsSystem,
  int day = 1,
}) => MatchRecord(
  id: id,
  mode: mode,
  outcome: outcome,
  myTrophies: outcome == MatchOutcome.win ? 5 : 2,
  opponentTrophies: outcome == MatchOutcome.win ? 2 : 5,
  playedAt: DateTime(2026, 6, day, 10),
);

class _MemoryHistory implements MatchHistoryRepository {
  _MemoryHistory(this.records);

  final List<MatchRecord> records;

  @override
  Future<void> record(MatchRecord record) async => records.add(record);

  @override
  Future<List<MatchRecord>> loadMine() async =>
      [...records]..sort((a, b) => b.playedAt.compareTo(a.playedAt));
}

class _FakeRoster implements RosterRepository {
  static const course = Course(id: 'c1', name: '5th A', year: 2026);
  static const other = Course(id: 'c2', name: '6th B', year: 2026);

  @override
  Future<List<Course>> courses() async => [course, other];

  @override
  Future<List<StudentAccount>> students(String courseId) async =>
      courseId == 'c1'
      ? const [
          StudentAccount(id: '1', username: 'ana', courseId: 'c1'),
          StudentAccount(id: '2', username: 'beto', courseId: 'c1'),
        ]
      : const [];

  @override
  Future<Course> createCourse(String name, int year) async =>
      throw UnimplementedError();

  @override
  Future<StudentAccount> createStudent(String u, String c) async =>
      throw UnimplementedError();

  @override
  Future<StudentAccount> moveStudent(String u, String c) async =>
      throw UnimplementedError();

  @override
  Future<void> deleteStudent(String username) async =>
      throw UnimplementedError();
}

void main() {
  final histories = {
    'ana': [
      _record('a1', MatchOutcome.win, day: 1),
      _record('a2', MatchOutcome.loss, mode: MatchMode.localOneVsOne, day: 2),
      _record('a3', MatchOutcome.win, day: 3),
      _record('a4', MatchOutcome.draw, day: 4),
    ],
    'beto': <MatchRecord>[],
  };

  StatsRepository repository() => LocalStatsRepository(
    roster: _FakeRoster(),
    historyFor: (username) => _MemoryHistory(histories[username] ?? []),
  );

  group('PlayerStats', () {
    test('counts results, modes and the last match', () {
      final stats = PlayerStats.fromRecords('ana', histories['ana']!);
      expect(stats.played, 4);
      expect((stats.wins, stats.losses, stats.draws), (2, 1, 1));
      expect(stats.vsSystem, 3);
      expect(stats.oneVsOne, 1);
      expect(stats.winRatePercent, 50);
      expect(stats.lastPlayedAt, DateTime(2026, 6, 4, 10));
    });

    test('has no win rate or last match without matches', () {
      final stats = PlayerStats.fromRecords('beto', const []);
      expect(stats.played, 0);
      expect(stats.winRatePercent, isNull);
      expect(stats.lastPlayedAt, isNull);
    });
  });

  group('LocalStatsRepository', () {
    test('adds up a course and sorts students by name', () async {
      final stats = await repository().forCourse('c1');
      expect(stats.students.map((s) => s.username), ['ana', 'beto']);
      expect(stats.played, 4);
      expect(stats.activeStudents, 1);
      expect(stats.winRatePercent, 50);
    });

    test('recent matches come newest first and respect the limit', () async {
      final recent = await repository().recentMatches('ana', limit: 2);
      expect(recent.map((r) => r.id), ['a4', 'a3']);
    });

    test('an empty course has no win rate', () async {
      final stats = await repository().forCourse('c2');
      expect(stats.students, isEmpty);
      expect(stats.winRatePercent, isNull);
    });
  });

  group('StatsScreen', () {
    Future<void> pumpScreen(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            rosterRepositoryProvider.overrideWithValue(_FakeRoster()),
            statsRepositoryProvider.overrideWithValue(repository()),
          ],
          child: const MaterialApp(home: Scaffold(body: StatsScreen())),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows the course totals, students and the tablet notice', (
      tester,
    ) async {
      await pumpScreen(tester);

      expect(find.text('This tablet only'), findsOneWidget);
      expect(find.text('ana'), findsOneWidget);
      expect(find.text('beto'), findsOneWidget);
      expect(find.text('2 / 1 / 1'), findsOneWidget);
      expect(find.text('50%'), findsWidgets);
      expect(find.text('Never'), findsOneWidget);
    });

    testWidgets('a course without students says so', (tester) async {
      await pumpScreen(tester);

      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('6th B (2026)').last);
      await tester.pumpAndSettle();

      expect(find.text('No students in this course'), findsOneWidget);
    });

    testWidgets('tapping a student lists their recent matches', (tester) async {
      await pumpScreen(tester);

      await tester.tap(find.text('ana'));
      await tester.pumpAndSettle();

      expect(find.text('Recent matches · ana'), findsOneWidget);
      expect(find.text('Victory'), findsNWidgets(2));
      expect(find.textContaining('Placeholder'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Recent matches · ana'), findsNothing);
    });
  });
}

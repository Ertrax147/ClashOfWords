import 'package:clash_of_words/features/history/domain/match_record.dart';
import 'package:clash_of_words/features/history/history_providers.dart';
import 'package:clash_of_words/features/history/presentation/history_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_match_history_repository.dart';

void main() {
  Future<void> pumpHistory(
    WidgetTester tester,
    List<MatchRecord> records,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          matchHistoryRepositoryProvider.overrideWithValue(
            FakeMatchHistoryRepository(records),
          ),
        ],
        child: const MaterialApp(home: HistoryScreen()),
      ),
    );
    await tester.pump();
  }

  testWidgets('an empty history shows No matches yet (CU-13, 2a)', (
    tester,
  ) async {
    await pumpHistory(tester, const []);

    expect(find.text('Matches'), findsOneWidget);
    expect(find.text('Cards obtained'), findsOneWidget);
    expect(find.text('No matches yet'), findsOneWidget);
  });

  testWidgets('lists each match with its result and trophies', (tester) async {
    await pumpHistory(tester, [
      MatchRecord(
        id: 'a',
        mode: MatchMode.vsSystem,
        difficulty: MatchDifficulty.easy,
        outcome: MatchOutcome.loss,
        myTrophies: 2,
        opponentTrophies: 5,
        playedAt: DateTime(2026, 12, 14, 18, 5),
      ),
      MatchRecord(
        id: 'b',
        mode: MatchMode.vsSystem,
        difficulty: MatchDifficulty.normal,
        outcome: MatchOutcome.win,
        myTrophies: 6,
        opponentTrophies: 3,
        playedAt: DateTime(2026, 12, 15, 9, 30),
      ),
    ]);

    expect(find.text('Victory · 6 – 3 trophies'), findsOneWidget);
    expect(find.text('Defeat · 2 – 5 trophies'), findsOneWidget);
    expect(find.text('vs System (Normal) · 2026-12-15 09:30'), findsOneWidget);
    // Las partidas guardadas solo en la tablet se marcan (CU-13, 2b).
    expect(find.text('Not synced yet'), findsNWidgets(2));
    expect(find.text('No matches yet'), findsNothing);
  });

  testWidgets('Cards obtained is empty until the collection exists', (
    tester,
  ) async {
    await pumpHistory(tester, const []);

    await tester.tap(find.text('Cards obtained'));
    await tester.pumpAndSettle();

    expect(find.text('No cards obtained yet'), findsOneWidget);
  });
}

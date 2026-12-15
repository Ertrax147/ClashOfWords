import 'package:clash_of_words/features/history/data/local_match_history_repository.dart';
import 'package:clash_of_words/features/history/domain/match_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  MatchRecord recordWith(String id, DateTime playedAt) => MatchRecord(
    id: id,
    mode: MatchMode.vsSystem,
    difficulty: MatchDifficulty.normal,
    outcome: MatchOutcome.win,
    myTrophies: 6,
    opponentTrophies: 4,
    playedAt: playedAt,
  );

  test('a new student has no matches', () async {
    const repository = LocalMatchHistoryRepository(username: 'ana');

    expect(await repository.loadMine(), isEmpty);
  });

  test('saves a match and loads it back, newest first', () async {
    const repository = LocalMatchHistoryRepository(username: 'ana');

    await repository.record(recordWith('a', DateTime(2026, 12, 14, 10)));
    await repository.record(recordWith('b', DateTime(2026, 12, 15, 9)));

    final records = await repository.loadMine();
    expect(records.map((r) => r.id), ['b', 'a']);
    final first = records.first;
    expect(first.mode, MatchMode.vsSystem);
    expect(first.difficulty, MatchDifficulty.normal);
    expect(first.outcome, MatchOutcome.win);
    expect(first.myTrophies, 6);
    expect(first.opponentTrophies, 4);
    expect(first.playedAt, DateTime(2026, 12, 15, 9));
    expect(first.synced, isFalse);
  });

  test('the same match id is saved only once', () async {
    const repository = LocalMatchHistoryRepository(username: 'ana');
    final record = recordWith('a', DateTime(2026, 12, 15));

    await repository.record(record);
    await repository.record(record);

    expect(await repository.loadMine(), hasLength(1));
  });

  test('stores the values with the API contract names', () async {
    const repository = LocalMatchHistoryRepository(username: 'ana');

    await repository.record(
      MatchRecord(
        id: 'a',
        mode: MatchMode.vsSystem,
        difficulty: MatchDifficulty.easy,
        outcome: MatchOutcome.draw,
        myTrophies: 3,
        opponentTrophies: 3,
        playedAt: DateTime(2026, 12, 15),
      ),
    );

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('match_history_ana')!;
    expect(raw, contains('"contra_sistema"'));
    expect(raw, contains('"facil"'));
    expect(raw, contains('"empate"'));
  });

  test('each student has their own history', () async {
    await const LocalMatchHistoryRepository(
      username: 'ana',
    ).record(recordWith('a', DateTime(2026, 12, 15)));

    expect(
      await const LocalMatchHistoryRepository(username: 'luis').loadMine(),
      isEmpty,
    );
  });

  test('new match ids are distinct UUID v4 values', () {
    final first = MatchRecord.newId();
    final second = MatchRecord.newId();

    final uuidV4 = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    expect(first, matches(uuidV4));
    expect(second, matches(uuidV4));
    expect(first, isNot(second));
  });
}

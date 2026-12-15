import 'package:clash_of_words/features/history/domain/match_history_repository.dart';
import 'package:clash_of_words/features/history/domain/match_record.dart';

/// Historial en memoria, para no depender de `SharedPreferences`.
class FakeMatchHistoryRepository implements MatchHistoryRepository {
  /// Crea el historial con los registros [initial].
  FakeMatchHistoryRepository([List<MatchRecord> initial = const []])
    : records = [...initial];

  /// Registros guardados, en el orden en que llegaron.
  final List<MatchRecord> records;

  @override
  Future<void> record(MatchRecord record) async {
    if (records.any((saved) => saved.id == record.id)) return;
    records.add(record);
  }

  @override
  Future<List<MatchRecord>> loadMine() async => [...records.reversed];
}

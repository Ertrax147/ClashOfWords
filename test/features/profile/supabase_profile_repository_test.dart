import 'package:clash_of_words/features/profile/data/shared_prefs_profile_repository.dart';
import 'package:clash_of_words/features/profile/data/supabase_profile_repository.dart';
import 'package:clash_of_words/features/profile/domain/player_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('shows the Supabase balance, not the 100 coins of a fresh install '
      '(RF-12)', () async {
    const local = SharedPrefsProfileRepository(username: 'criss');
    final repository = SupabaseProfileRepository(
      local: local,
      loadCoins: () async => 430,
    );

    final profile = await repository.watch().first;

    expect(profile.coins, 430);
    // La copia de la tablet queda al día para usarla sin conexión.
    expect((await local.load()).coins, 430);
  });

  test('uses the tablet balance when Supabase does not answer', () async {
    const local = SharedPrefsProfileRepository(username: 'criss');
    final repository = SupabaseProfileRepository(
      local: local,
      loadCoins: () async => throw Exception('offline'),
    );

    expect((await repository.load()).coins, initialCoinsBalance);
  });
}

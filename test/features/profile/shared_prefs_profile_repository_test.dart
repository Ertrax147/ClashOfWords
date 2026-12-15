import 'package:clash_of_words/features/profile/data/shared_prefs_profile_repository.dart';
import 'package:clash_of_words/features/profile/domain/player_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('creates a new profile with the initial coins balance (RF-12)', () async {
    const repo = SharedPrefsProfileRepository(username: 'ana');

    final profile = await repo.load();

    expect(profile.username, 'ana');
    expect(profile.coins, initialCoinsBalance);
    expect(profile.starterDeckGranted, isFalse);
  });

  test('keeps separate profiles per username', () async {
    const ana = SharedPrefsProfileRepository(username: 'ana');
    const beto = SharedPrefsProfileRepository(username: 'beto');
    await ana.load();
    await beto.load();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'profile_ana',
      '{"username":"ana","coins":40,"starterDeckGranted":true}',
    );

    final anaProfile = await ana.load();
    final betoProfile = await beto.load();

    expect(anaProfile.coins, 40);
    expect(anaProfile.starterDeckGranted, isTrue);
    expect(betoProfile.coins, initialCoinsBalance);
    expect(betoProfile.starterDeckGranted, isFalse);
  });

  test('watch reports the saved profile', () async {
    const repo = SharedPrefsProfileRepository(username: 'ana');

    final profile = await repo.watch().first;

    expect(profile.username, 'ana');
    expect(profile.coins, initialCoinsBalance);
  });
}

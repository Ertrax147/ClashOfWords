import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/player_profile.dart';
import '../domain/profile_repository.dart';

/// Guarda el perfil en la tablet con `shared_preferences`, separado por
/// [username] para que varios estudiantes puedan usar el mismo dispositivo
/// (RNF-05).
class SharedPrefsProfileRepository implements ProfileRepository {
  /// Crea el repositorio para el estudiante [username].
  const SharedPrefsProfileRepository({required this.username});

  /// Nombre de usuario del estudiante dueño del perfil.
  final String username;

  String get _key => 'profile_$username';

  @override
  Future<PlayerProfile> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return _createDefault(prefs);
    try {
      return _fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      // Perfil dañado: se parte de cero en vez de dejar la app sin perfil.
      return _createDefault(prefs);
    }
  }

  @override
  Stream<PlayerProfile> watch() => Stream.fromFuture(load());

  @override
  Future<void> markStarterDeckGranted() async {
    final prefs = await SharedPreferences.getInstance();
    final profile = (await load()).copyWith(starterDeckGranted: true);
    await prefs.setString(_key, jsonEncode(_toJson(profile)));
  }

  @override
  Future<PlayerProfile> adjustCoins(int delta) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await load();
    final coins = current.coins + delta;
    if (coins < 0) {
      throw StateError('The balance cannot go below zero');
    }
    final updated = current.copyWith(coins: coins);
    await prefs.setString(_key, jsonEncode(_toJson(updated)));
    return updated;
  }

  Future<PlayerProfile> _createDefault(SharedPreferences prefs) async {
    final profile = PlayerProfile(username: username);
    await prefs.setString(_key, jsonEncode(_toJson(profile)));
    return profile;
  }

  Map<String, dynamic> _toJson(PlayerProfile profile) => {
    'username': profile.username,
    'coins': profile.coins,
    'starterDeckGranted': profile.starterDeckGranted,
  };

  PlayerProfile _fromJson(Map<String, dynamic> json) => PlayerProfile(
    username: json['username'] as String,
    coins: json['coins'] as int? ?? initialCoinsBalance,
    starterDeckGranted: json['starterDeckGranted'] as bool? ?? false,
  );
}

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/catalog_admin_repository.dart';

/// Guarda los cambios del profesor sobre el catálogo en la tablet con
/// `shared_preferences` (CU-02, RNF-05).
class LocalCatalogAdminRepository implements CatalogAdminRepository {
  /// Crea el repositorio.
  const LocalCatalogAdminRepository();

  static const _key = 'catalog_overrides';

  @override
  Future<Map<String, CardOverride>> overrides() async {
    final prefs = await SharedPreferences.getInstance();
    return _load(prefs);
  }

  @override
  Future<void> setActive(String cardId, {required bool active}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = _loadRaw(prefs);
    final entry = Map<String, dynamic>.from(
      (raw[cardId] as Map?) ?? const <String, dynamic>{},
    );
    entry['active'] = active;
    raw[cardId] = entry;
    await prefs.setString(_key, jsonEncode(raw));
  }

  Map<String, dynamic> _loadRaw(SharedPreferences prefs) {
    final raw = prefs.getString(_key);
    if (raw == null) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } on Object {
      // Datos dañados: se parte sin cambios en vez de romper el catálogo.
      return {};
    }
  }

  Map<String, CardOverride> _load(SharedPreferences prefs) => {
    for (final entry in _loadRaw(prefs).entries)
      entry.key: CardOverride(active: (entry.value as Map)['active'] as bool?),
  };
}

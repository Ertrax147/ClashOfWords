import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/catalog_admin_repository.dart';

/// Guarda los cambios del profesor sobre el catálogo en la tablet con
/// `shared_preferences` (CU-02, RNF-05).
class LocalCatalogAdminRepository implements CatalogAdminRepository {
  /// Crea el repositorio.
  const LocalCatalogAdminRepository();

  static const _key = 'catalog_overrides';
  static const _customKey = 'catalog_custom_cards';

  @override
  Future<Map<String, CardOverride>> overrides() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      for (final entry in _loadRaw(prefs).entries)
        entry.key: _fromJson(Map<String, dynamic>.from(entry.value as Map)),
    };
  }

  @override
  Future<void> setActive(String cardId, {required bool active}) =>
      saveOverride(cardId, CardOverride(active: active));

  @override
  Future<void> saveOverride(String cardId, CardOverride change) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = _loadRaw(prefs);
    final current = raw[cardId] == null
        ? const CardOverride()
        : _fromJson(Map<String, dynamic>.from(raw[cardId] as Map));
    raw[cardId] = _toJson(current.merge(change));
    await prefs.setString(_key, jsonEncode(raw));
  }

  @override
  Future<List<Map<String, dynamic>>> customCards() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_customKey);
    if (raw == null) return [];
    try {
      return [
        for (final card in jsonDecode(raw) as List)
          Map<String, dynamic>.from(card as Map),
      ];
    } on Object {
      return [];
    }
  }

  @override
  Future<void> addCustomCard(Map<String, dynamic> card) async {
    final prefs = await SharedPreferences.getInstance();
    final cards = await customCards();
    await prefs.setString(_customKey, jsonEncode([...cards, card]));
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

  CardOverride _fromJson(Map<String, dynamic> json) => CardOverride(
    active: json['active'] as bool?,
    name: json['name'] as String?,
    description: json['description'] as String?,
    translation: json['translation'] as String?,
    image: json['image'] as String?,
    audio: json['audio'] as String?,
  );

  Map<String, dynamic> _toJson(CardOverride change) => {
    if (change.active != null) 'active': change.active,
    if (change.name != null) 'name': change.name,
    if (change.description != null) 'description': change.description,
    if (change.translation != null) 'translation': change.translation,
    if (change.image != null) 'image': change.image,
    if (change.audio != null) 'audio': change.audio,
  };
}

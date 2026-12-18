import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../../catalog/domain/card_catalog.dart';
import '../../deck_builder/domain/saved_deck.dart';
import '../domain/collection.dart';
import '../domain/collection_repository.dart';

/// Guarda la colección en la tablet con `shared_preferences`, separada por
/// [username] (RNF-05).
class LocalCollectionRepository implements CollectionRepository {
  /// Crea el repositorio para el estudiante [username]. [catalog] es de
  /// donde sale el mazo inicial al llamar [grantStarterDeck].
  LocalCollectionRepository({
    required this.username,
    required this.catalog,
    Random? random,
  }) : random = random ?? Random();

  /// Nombre de usuario del estudiante dueño de la colección.
  final String username;

  /// Catálogo con el que se arma el mazo inicial.
  final CardCatalog catalog;

  /// Generador usado para armar el mazo inicial al azar.
  final Random random;

  String get _key => 'collection_$username';

  @override
  Future<Collection> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return const Collection();
    try {
      return _fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      // Colección dañada: se parte de cero en vez de dejar al estudiante sin
      // colección.
      return const Collection();
    }
  }

  @override
  Future<SavedDeck> grantStarterDeck() async {
    final deck = starterSavedDeck(catalog, random, _newId());
    final cardIds = [
      for (final entry in deck.copies.entries)
        for (var i = 0; i < entry.value; i++) entry.key,
      ?deck.initialEffectId,
    ];
    await addCards(cardIds, CardOrigin.starterDeck);
    return deck;
  }

  @override
  Future<void> addCards(List<String> cardIds, CardOrigin origin) async {
    final collection = await load();
    await _save(collection.withAdded(cardIds, origin));
  }

  @override
  Future<void> removeCards(List<String> cardIds) async {
    final collection = await load();
    await _save(collection.withRemoved(cardIds));
  }

  Future<void> _save(Collection collection) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_toJson(collection)));
  }

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

  Map<String, dynamic> _toJson(Collection collection) => {
    for (final entry in collection.copies.entries)
      entry.key: {
        for (final originEntry in entry.value.entries)
          originEntry.key.name: originEntry.value,
      },
  };

  Collection _fromJson(Map<String, dynamic> json) => Collection(
    copies: json.map(
      (cardId, origins) => MapEntry(cardId, {
        for (final originEntry in (origins as Map<String, dynamic>).entries)
          CardOrigin.values.byName(originEntry.key): originEntry.value as int,
      }),
    ),
  );
}

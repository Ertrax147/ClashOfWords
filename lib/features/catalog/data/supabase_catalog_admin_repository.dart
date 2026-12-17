import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/catalog_admin_repository.dart';

/// Administración del catálogo de cartas en Supabase (API-07, API-08, API-09).
///
/// Como las cartas creadas y editadas por el profesor ya llegan en API-04
/// (`SupabaseCatalogRepository`), [overrides] y [customCards] devuelven vacío.
class SupabaseCatalogAdminRepository implements CatalogAdminRepository {
  /// Crea el repositorio conectado a [client].
  const SupabaseCatalogAdminRepository({required this.client});

  /// Cliente de Supabase.
  final SupabaseClient client;

  @override
  Future<Map<String, CardOverride>> overrides() async => const {};

  @override
  Future<List<Map<String, dynamic>>> customCards() async => const [];

  @override
  Future<void> setActive(String cardId, {required bool active}) =>
      saveOverride(cardId, CardOverride(active: active));

  @override
  Future<void> saveOverride(String cardId, CardOverride change) async {
    final payload = <String, dynamic>{
      'actualizada_en': DateTime.now().toUtc().toIso8601String(),
      if (change.active != null) 'activa': change.active,
      if (change.name != null) 'nombre': change.name,
      if (change.description != null) 'descripcion': change.description,
      if (change.translation != null)
        'traduccion_habilidad': change.translation,
      if (change.image != null) 'imagen_url': change.image,
      if (change.audio != null) 'audio_url': change.audio,
    };

    if (payload.length == 1) return; // Solo venía actualizada_en.

    await client.from('carta').update(payload).eq('id', cardId);
  }

  @override
  Future<void> addCustomCard(Map<String, dynamic> card) async {
    final id = card['id'] as String;
    final rawType = card['type'] as String? ?? 'creature';
    final tipo = rawType == 'initialEffect' ? 'initial_effect' : rawType;

    final duration = card['duration'];
    final isInfinite = duration == 'infinite';
    final grantedDuration = card['grantedDuration'];
    final isGrantedInfinite = grantedDuration == 'infinite';

    final row = <String, dynamic>{
      'id': id,
      'tipo': tipo,
      'nombre': card['name'],
      'rareza': card['rarity'] ?? 'common',
      'power': card['power'],
      'power_bonus': card['powerBonus'],
      'duracion': isInfinite ? null : duration,
      'duracion_infinita': isInfinite,
      'rareza_otorgada': card['grantedRarity'],
      'duracion_otorgada': isGrantedInfinite ? null : grantedDuration,
      'duracion_otorgada_infinita': isGrantedInfinite,
      'habilidades': card['abilities'] ?? const [],
      'descripcion': card['description'],
      'traduccion_habilidad': card['translation'],
      'imagen_url': card['image'] ?? 'assets/cards/$id.jpg',
      'audio_url': card['audio'],
      'activa': card['active'] as bool? ?? true,
      'actualizada_en': DateTime.now().toUtc().toIso8601String(),
    };

    await client.from('carta').insert(row);

    final classNames = <String>[
      if (card['class'] is String) card['class'] as String,
      if (card['classes'] is List)
        for (final c in card['classes'] as List)
          if (c is String) c,
    ];

    for (final className in classNames.toSet()) {
      final clase = await client
          .from('clase')
          .select('id')
          .eq('nombre', className)
          .maybeSingle();
      if (clase != null) {
        await client.from('carta_clase').insert({
          'carta_id': id,
          'clase_id': clase['id'],
        });
      }
    }
  }
}

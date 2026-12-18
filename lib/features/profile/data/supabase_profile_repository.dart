import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/player_profile.dart';
import '../domain/profile_repository.dart';

/// Lee el saldo de coins del estudiante en Supabase, o `null` si no se
/// puede. Permite probar sin red.
typedef RemoteCoinsLoader = Future<int?> Function();

/// Perfil del estudiante con sesión de Supabase (RF-12).
///
/// El saldo de coins sale de `estudiante.coins` en la nube, que es la fuente
/// de verdad: así, después de instalar la app de nuevo, no se muestran las
/// 100 coins del perfil nuevo de la tablet. La copia de la tablet
/// ([local]) se actualiza con ese saldo y se usa sin conexión.
class SupabaseProfileRepository implements ProfileRepository {
  /// Crea el repositorio.
  SupabaseProfileRepository({
    required ProfileRepository local,
    RemoteCoinsLoader? loadCoins,
    SupabaseClient? client,
  }) : _local = local,
       _loadCoins = loadCoins,
       _client = client;

  final ProfileRepository _local;
  final RemoteCoinsLoader? _loadCoins;
  final SupabaseClient? _client;

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  Future<int?> _remoteCoins() async {
    final custom = _loadCoins;
    if (custom != null) return custom();
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return null;
    final row = await _supabase
        .from('estudiante')
        .select('coins')
        .eq('id', userId)
        .maybeSingle();
    return (row?['coins'] as num?)?.toInt();
  }

  @override
  Future<PlayerProfile> load() async {
    final profile = await _local.load();
    final int? coins;
    try {
      coins = await _remoteCoins();
    } on Object {
      // Sin conexión: se usa el saldo de la tablet.
      return profile;
    }
    if (coins == null || coins < 0 || coins == profile.coins) return profile;
    return _local.adjustCoins(coins - profile.coins);
  }

  /// Emite el perfil con el saldo de la nube, no el de la tablet: mientras
  /// llega, la interfaz muestra que está cargando.
  @override
  Stream<PlayerProfile> watch() => Stream.fromFuture(load());

  @override
  Future<void> markStarterDeckGranted() => _local.markStarterDeckGranted();

  @override
  Future<PlayerProfile> adjustCoins(int delta) => _local.adjustCoins(delta);
}

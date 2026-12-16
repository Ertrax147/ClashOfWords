import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Configuración del cliente Supabase inyectada por `--dart-define`.
class SupabaseConfig {
  const SupabaseConfig._();

  /// URL del proyecto Supabase (`--dart-define=SUPABASE_URL=...`).
  static const String url = String.fromEnvironment('SUPABASE_URL');

  /// Clave pública/anon (`--dart-define=SUPABASE_ANON_KEY=...`).
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Indica si se entregaron credenciales válidas para conectar a la nube.
  static bool get isConfigured =>
      url.trim().isNotEmpty && anonKey.trim().isNotEmpty;

  static bool _initialized = false;

  /// Si [Supabase.initialize] ya fue ejecutado con éxito.
  static bool get isInitialized => _initialized;

  /// Inicializa Supabase solo si [isConfigured] es true.
  /// En builds sin claves o en tests sigue funcionando el modo sin conexión.
  static Future<void> initializeIfConfigured() async {
    if (!isConfigured || _initialized) return;
    await Supabase.initialize(
      url: url.trim(),
      publishableKey: anonKey.trim(),
      debug: kDebugMode,
    );
    _initialized = true;
  }
}

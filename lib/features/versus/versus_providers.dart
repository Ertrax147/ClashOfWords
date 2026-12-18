import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../core/supabase/supabase_config.dart';
import '../auth/auth_providers.dart';
import '../auth/domain/app_user.dart';
import 'data/local_trade_repository.dart';
import 'data/nearby_versus_transport.dart';
import 'data/supabase_trade_registrar.dart';
import 'domain/card_trade.dart';
import 'domain/trade_registrar.dart';
import 'domain/versus_transport.dart';
import 'presentation/versus_session.dart';
import 'presentation/versus_state.dart';

/// Conexión entre tablets del 1 vs 1 local (RF-16). Los tests la reemplazan
/// por una en memoria.
final versusTransportProvider = Provider<VersusTransport>(
  (ref) => NearbyVersusTransport(),
);

/// Intercambios del estudiante con la sesión activa, o `null` si no hay un
/// estudiante con sesión (RF-13). Los tests pueden reemplazarlo.
final tradeRepositoryProvider = Provider<TradeRepository?>((ref) {
  final user = ref.watch(sessionProvider).value;
  return switch (user) {
    Student(:final username) => LocalTradeRepository(username: username),
    _ => null,
  };
});

/// Registra el intercambio en Supabase (API-20), o `null` en modo local:
/// sin Supabase o sin un estudiante con sesión de Supabase. Los tests pueden
/// reemplazarlo.
final tradeRegistrarProvider = Provider<TradeRegistrar?>((ref) {
  final user = ref.watch(sessionProvider).value;
  if (user is! Student) return null;
  if (!SupabaseConfig.isConfigured || !SupabaseConfig.isInitialized) {
    return null;
  }
  if (Supabase.instance.client.auth.currentSession == null) return null;
  return SupabaseTradeRegistrar();
});

/// 1 vs 1 en curso en esta tablet. Se descarta al salir de la pantalla del
/// 1 vs 1, y con eso se corta la conexión.
final versusSessionProvider =
    NotifierProvider.autoDispose<VersusSession, VersusState>(
      VersusSession.new,
    );

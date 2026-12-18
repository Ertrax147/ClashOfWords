import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../auth/domain/app_user.dart';
import 'data/local_trade_repository.dart';
import 'data/nearby_versus_transport.dart';
import 'domain/card_trade.dart';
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

/// 1 vs 1 en curso en esta tablet. Se descarta al salir de la pantalla del
/// 1 vs 1, y con eso se corta la conexión.
final versusSessionProvider =
    NotifierProvider.autoDispose<VersusSession, VersusState>(
      VersusSession.new,
    );

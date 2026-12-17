import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/nearby_versus_transport.dart';
import 'domain/versus_transport.dart';
import 'presentation/versus_session.dart';
import 'presentation/versus_state.dart';

/// Conexión entre tablets del 1 vs 1 local (RF-16). Los tests la reemplazan
/// por una en memoria.
final versusTransportProvider = Provider<VersusTransport>(
  (ref) => NearbyVersusTransport(),
);

/// 1 vs 1 en curso en esta tablet. Se descarta al salir de la pantalla del
/// 1 vs 1, y con eso se corta la conexión.
final versusSessionProvider =
    NotifierProvider.autoDispose<VersusSession, VersusState>(
      VersusSession.new,
    );

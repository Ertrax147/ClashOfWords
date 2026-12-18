import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Registro de la conexión del 1 vs 1, para ver en la tablet qué pasa sin
/// conectarla por USB: permisos, lo que respondió Nearby a cada paso y las
/// decisiones del lobby.
///
/// Guarda las últimas [maxLines] líneas, con la hora. No se descarta al
/// salir del lobby, para poder volver a mirarlo.
class VersusLog extends Notifier<List<String>> {
  /// Líneas que se guardan.
  static const maxLines = 150;

  @override
  List<String> build() => const [];

  /// Agrega [text] con la hora actual.
  void add(String text) {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    final line =
        '${two(now.hour)}:${two(now.minute)}:${two(now.second)} $text';
    final kept = state.length >= maxLines
        ? state.sublist(state.length - maxLines + 1)
        : state;
    state = [...kept, line];
  }

  /// Borra el registro.
  void clear() => state = const [];
}

/// Registro de la conexión del 1 vs 1.
final versusLogProvider = NotifierProvider<VersusLog, List<String>>(
  VersusLog.new,
);

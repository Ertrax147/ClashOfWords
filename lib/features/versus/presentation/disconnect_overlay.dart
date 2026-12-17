import 'package:flutter/material.dart';

/// Aviso de partida pausada porque se perdió la conexión (RF-18).
///
/// Cubre la mesa para que nadie juegue mientras tanto y cuenta los segundos
/// que quedan para que la conexión vuelva; si no vuelve, la partida se
/// cancela sin intercambio ni registro.
class DisconnectOverlay extends StatelessWidget {
  /// Crea el aviso.
  const DisconnectOverlay({
    super.key,
    required this.rivalName,
    required this.secondsLeft,
    required this.onLeave,
  });

  /// Nombre del rival.
  final String rivalName;

  /// Segundos que quedan para cancelar.
  final int secondsLeft;

  /// El estudiante prefiere salir ya.
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black87,
      child: Center(
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.wifi_off, size: 48, color: Colors.amberAccent),
                const SizedBox(height: 12),
                Text(
                  'Match paused',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  'The connection with $rivalName was lost. Keep both '
                  'tablets close, with Bluetooth and Wi-Fi turned on.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Text(
                  'Reconnecting… $secondsLeft s',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.amberAccent,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'If it does not come back, the match is cancelled without '
                  'a trade or a result.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 16),
                TextButton(onPressed: onLeave, child: const Text('Leave match')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

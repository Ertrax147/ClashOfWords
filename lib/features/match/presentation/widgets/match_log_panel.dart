import 'package:flutter/material.dart';

import '../match_controller.dart';

/// Registro de la partida en el panel derecho, ocultable para dejarle más
/// espacio a la mano (RNF-10).
///
/// Cerrado, es solo el botón "Show log": el resultado del Clash ya se ve al
/// centro de la mesa. Abierto, el registro completo ocupa el espacio libre
/// del panel, entre los botones de acción y la mano, con el mensaje más
/// nuevo abajo, y el botón pasa a decir "Hide log". Abierto necesita un
/// alto acotado, por ejemplo dentro de un [Expanded].
class MatchLogPanel extends StatelessWidget {
  /// Crea el panel con los [messages] visibles del registro, del más
  /// antiguo al más nuevo.
  const MatchLogPanel({
    super.key,
    required this.messages,
    required this.open,
    required this.onToggle,
    this.compact = false,
  });

  /// Mensajes del registro, del más antiguo al más nuevo.
  final List<String> messages;

  /// Si el registro completo está abierto.
  final bool open;

  /// Acción del botón "Show log" / "Hide log".
  final VoidCallback onToggle;

  /// Si se muestra más chico, para pantallas bajas.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final button = Align(
      alignment: Alignment.centerRight,
      child: OutlinedButton.icon(
        onPressed: onToggle,
        icon: Icon(open ? Icons.expand_more : Icons.notes, size: 18),
        label: Text(
          open ? 'Hide log' : 'Show log',
          style: const TextStyle(fontSize: 14),
        ),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: Colors.white,
          side: const BorderSide(color: Colors.white54),
        ),
      ),
    );
    if (!open) return button;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        button,
        SizedBox(height: compact ? 4 : 6),
        Expanded(child: _LogList(messages: messages)),
      ],
    );
  }
}

/// Lista del registro completo, del más nuevo (abajo) al más antiguo.
class _LogList extends StatelessWidget {
  const _LogList({required this.messages});

  final List<String> messages;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black45,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white24),
      ),
      child: messages.isEmpty
          ? const Text(
              'No messages yet.',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            )
          : ListView(
              reverse: true,
              children: [
                for (final message in messages.reversed)
                  Padding(
                    padding: EdgeInsets.only(
                      top: isClashHeader(message) ? 8 : 2,
                      bottom: 2,
                    ),
                    child: Text(
                      message,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: isClashHeader(message)
                            ? FontWeight.bold
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

import 'package:flutter/material.dart';

import '../match_controller.dart';

/// Registro de la partida: los mensajes del más nuevo al más antiguo.
class MatchLogPanel extends StatelessWidget {
  /// Crea el panel con los [messages] visibles del registro, del más
  /// antiguo al más nuevo.
  const MatchLogPanel({super.key, required this.messages, this.compact = false});

  final List<String> messages;

  /// Si se muestra más chico, para pantallas bajas.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(compact ? 6 : 8),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(8),
      ),
      child: ListView(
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
                  fontSize: compact ? 12 : 13,
                  fontWeight: isClashHeader(message) ? FontWeight.bold : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

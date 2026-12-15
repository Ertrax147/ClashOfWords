import 'package:flutter/material.dart';

import '../match_controller.dart';

/// Registro de la partida, ocultable para dejarle más espacio a la mesa y a
/// las manos (RNF-10).
///
/// Por defecto se ve solo el último mensaje, en una franja de 1 a 2 líneas.
/// El botón "Show log" abre el registro completo en un diálogo.
class MatchLogPanel extends StatelessWidget {
  /// Crea el panel con los [messages] visibles del registro, del más
  /// antiguo al más nuevo.
  const MatchLogPanel({
    super.key,
    required this.messages,
    this.compact = false,
  });

  final List<String> messages;

  /// Si se muestra más chico, para pantallas bajas.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final last = messages.isEmpty ? null : messages.last;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              last ?? 'No messages yet.',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: compact ? 13 : 14,
                fontWeight: last != null && isClashHeader(last)
                    ? FontWeight.bold
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => _openLog(context),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white54),
            ),
            child: const Text('Show log', style: TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
  }

  void _openLog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => _FullLogDialog(messages: messages),
    );
  }
}

/// Diálogo con el registro completo de la partida, del más nuevo al más
/// antiguo.
class _FullLogDialog extends StatelessWidget {
  const _FullLogDialog({required this.messages});

  final List<String> messages;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Match log'),
      content: SizedBox(
        width: 420,
        height: 420,
        child: messages.isEmpty
            ? const Text('No messages yet.', style: TextStyle(fontSize: 14))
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
                          fontSize: 14,
                          fontWeight: isClashHeader(message)
                              ? FontWeight.bold
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Hide log', style: TextStyle(fontSize: 14)),
        ),
      ],
    );
  }
}

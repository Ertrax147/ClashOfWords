import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../deck_builder/deck_providers.dart';
import '../../deck_builder/domain/saved_deck.dart';
import '../../match/presentation/match_screen.dart';
import '../versus_providers.dart';
import 'disconnect_overlay.dart';
import 'trade_screen.dart';
import 'versus_log.dart';
import 'versus_state.dart';

/// Pantalla del 1 vs 1 local (RF-16, CU-04): muestra el lobby, el desafío,
/// la confirmación de mazos y la partida, según la etapa de la sesión.
///
/// Al salir de esta pantalla se corta la conexión.
class VersusScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const VersusScreen({super.key});

  @override
  ConsumerState<VersusScreen> createState() => _VersusScreenState();
}

class _VersusScreenState extends ConsumerState<VersusScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(versusSessionProvider.notifier).open());
  }

  @override
  Widget build(BuildContext context) {
    // Lo que el host no aceptó se explica con un aviso corto.
    ref.listen(versusSessionProvider.select((s) => s.noticeId), (_, _) {
      final notice = ref.read(versusSessionProvider).notice;
      if (notice == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(notice)));
    });
    final session = ref.watch(versusSessionProvider);
    final inMatch = switch (session.stage) {
      VersusStage.playing || VersusStage.paused || VersusStage.trade => true,
      _ => false,
    };
    // Con el intercambio terminado se puede salir sin preguntar.
    final canLeave = !inMatch || (session.trade?.done ?? false);
    return PopScope(
      canPop: canLeave,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave(context) && context.mounted) {
          await ref.read(versusSessionProvider.notifier).leave();
          if (context.mounted) Navigator.of(context).pop();
        }
      },
      child: inMatch ? _matchStage(session) : _LobbyView(session: session),
    );
  }

  Widget _matchStage(VersusState session) {
    final paused = session.stage == VersusStage.paused;
    final overlay = paused
        ? DisconnectOverlay(
            rivalName: session.rival?.username ?? 'your opponent',
            secondsLeft: session.pauseSecondsLeft ?? 0,
            onLeave: _leave,
          )
        : null;
    final trading =
        session.stage == VersusStage.trade ||
        (paused && session.stageBeforePause == VersusStage.trade);
    if (trading) {
      return Stack(
        children: [
          TradeScreen(onDone: _leave),
          if (overlay != null) Positioned.fill(child: overlay),
        ],
      );
    }
    return MatchScreen(
      onContinue: ref.read(versusSessionProvider.notifier).openTrade,
      overlay: overlay,
    );
  }

  Future<void> _leave() async {
    await ref.read(versusSessionProvider.notifier).leave();
    if (mounted) Navigator.of(context).pop();
  }
}

/// Pregunta si el estudiante quiere salir de la partida en curso.
Future<bool> _confirmLeave(BuildContext context) async {
  final leave = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Leave the match?'),
      content: const Text(
        'The match will be cancelled for both players, without a trade or '
        'a result.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Stay'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Leave'),
        ),
      ],
    ),
  );
  return leave ?? false;
}

/// Lobby: tablets cercanas, desafíos y confirmación de mazos.
class _LobbyView extends ConsumerWidget {
  const _LobbyView({required this.session});

  final VersusState session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(versusSessionProvider.notifier);
    final message = session.message;
    final body = switch (session.stage) {
      VersusStage.idle => const Center(child: CircularProgressIndicator()),
      VersusStage.unavailable || VersusStage.cancelled => _Notice(
        icon: session.stage == VersusStage.cancelled
            ? Icons.link_off
            : Icons.bluetooth_disabled,
        text: message ?? 'Something went wrong.',
        actions: [
          FilledButton(
            onPressed: session.stage == VersusStage.unavailable
                ? notifier.open
                : notifier.searchAgain,
            child: const Text('Try again'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Back to menu'),
          ),
        ],
      ),
      VersusStage.searching => _PeerList(session: session),
      VersusStage.challenging => _Notice(
        icon: Icons.hourglass_top,
        text: 'Waiting for ${session.target?.username} to answer…',
        busy: true,
        actions: [
          TextButton(
            onPressed: notifier.searchAgain,
            child: const Text('Cancel'),
          ),
        ],
      ),
      VersusStage.challenged => _Notice(
        icon: Icons.sports_kabaddi,
        text: '${session.incoming?.username} challenges you!',
        actions: [
          FilledButton(
            onPressed: () => notifier.answer(accept: true),
            child: const Text('Accept'),
          ),
          OutlinedButton(
            onPressed: () => notifier.answer(accept: false),
            child: const Text('Reject'),
          ),
        ],
      ),
      VersusStage.deckSelection => _DeckConfirmation(session: session),
      _ => const SizedBox.shrink(),
    };
    return Scaffold(
      appBar: AppBar(title: const Text('1 vs 1 Local')),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(padding: const EdgeInsets.all(16), child: body),
              ),
            ),
          ),
          const _ConnectionLog(),
        ],
      ),
    );
  }
}

/// Lista de tablets cercanas para desafiar (CU-04, pasos 1 y 2).
class _PeerList extends ConsumerWidget {
  const _PeerList({required this.session});

  final VersusState session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(versusSessionProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (session.message case final message?)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.amberAccent, fontSize: 16),
            ),
          ),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 10),
            Text('Searching for nearby tablets…'),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: session.peers.isEmpty
              ? const Center(
                  child: Text(
                    'No tablets found yet. Ask your classmate to open '
                    '1 vs 1 Local, with Bluetooth and Wi-Fi turned on.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70),
                  ),
                )
              : ListView(
                  children: [
                    for (final peer in session.peers)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.tablet_android),
                          title: Text(peer.username),
                          trailing: FilledButton(
                            onPressed: () => notifier.challenge(peer),
                            child: const Text('Challenge'),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
        TextButton.icon(
          onPressed: notifier.searchAgain,
          icon: const Icon(Icons.refresh),
          label: const Text('Search again'),
        ),
      ],
    );
  }
}

/// Cada uno confirma su mazo activo antes de empezar (CU-04, paso 5).
class _DeckConfirmation extends ConsumerWidget {
  const _DeckConfirmation({required this.session});

  final VersusState session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rival = session.rival?.username ?? 'your opponent';
    final catalog = ref.watch(catalogProvider).value;
    final decks = ref.watch(savedDecksProvider).value ?? const <SavedDeck>[];
    final activeId = ref.watch(activeDeckIdProvider).value;
    SavedDeck? active;
    for (final deck in decks) {
      if (deck.id == activeId) active = deck;
    }
    if (catalog == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final playable = active != null && active.issuesIn(catalog).isEmpty
        ? active
        : null;
    final confirmed = session.myDeck != null;
    final deckText = playable == null
        ? 'No active deck: you will play with a random deck.'
        : 'Active deck: ${playable.name} (${playable.cardCount} cards, '
              '${playable.initialEffectIn(catalog)!.name})';

    return _Notice(
      icon: Icons.style,
      text: confirmed
          ? 'Waiting for $rival to confirm their deck…'
          : 'Connected with $rival.\n\n$deckText',
      busy: confirmed,
      actions: [
        if (!confirmed)
          FilledButton(
            onPressed: () => ref
                .read(versusSessionProvider.notifier)
                .confirmDeck(_deckFor(catalog, playable)),
            child: const Text('Confirm deck'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Leave'),
        ),
      ],
    );
  }

  /// Mazo con que se juega: el activo si cumple las reglas, o uno al azar,
  /// como contra el sistema.
  static PlayerDeck _deckFor(CardCatalog catalog, SavedDeck? deck) =>
      deck == null
      ? randomDeck(catalog.activeCards, Random())
      : PlayerDeck(
          cards: deck.cardsIn(catalog),
          initialEffect: deck.initialEffectIn(catalog)!,
        );
}

/// Un aviso al centro con ícono, texto y botones.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.text,
    this.actions = const [],
    this.busy = false,
  });

  final IconData icon;
  final String text;
  final List<Widget> actions;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 56, color: Colors.amberAccent),
        const SizedBox(height: 16),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18),
        ),
        if (busy) ...[
          const SizedBox(height: 16),
          const CircularProgressIndicator(),
        ],
        const SizedBox(height: 20),
        Wrap(spacing: 12, runSpacing: 8, children: actions),
      ],
    );
  }
}

/// Registro de la conexión al pie del lobby, plegado por defecto, para ver
/// en la tablet qué falla sin conectarla por USB. "Copy" lo copia para
/// enviarlo por mensaje.
class _ConnectionLog extends ConsumerWidget {
  const _ConnectionLog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lines = ref.watch(versusLogProvider);
    final last = lines.isEmpty ? 'No events yet' : lines.last;
    return Material(
      color: Colors.black54,
      child: ExpansionTile(
        dense: true,
        leading: const Icon(Icons.terminal, size: 20),
        title: const Text('Connection log'),
        subtitle: Text(
          last,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
        children: [
          SizedBox(
            height: 220,
            child: ListView.builder(
              reverse: true,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: lines.length,
              itemBuilder: (context, index) => SelectableText(
                lines[lines.length - 1 - index],
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () => ref.read(versusLogProvider.notifier).clear(),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Clear'),
              ),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: lines.join('\n')),
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Log copied.')),
                  );
                },
                icon: const Icon(Icons.copy),
                label: const Text('Copy'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
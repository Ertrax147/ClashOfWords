import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../catalog/domain/card_catalog.dart';
import '../../match/presentation/match_controller.dart';
import '../../match/presentation/widgets/card_view.dart';
import '../domain/card_trade.dart';
import '../versus_providers.dart';

/// Intercambio de cartas al terminar una partida 1 vs 1 (RF-13, CU-07).
///
/// El ganador elige la carta de su Trophy Stack que se queda y, si tiene
/// cartas propias en el Trophy Stack del rival, la que le entrega. El
/// perdedor espera y ve el resultado. Con empate no hay intercambio.
class TradeScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const TradeScreen({super.key, required this.onDone});

  /// El estudiante vuelve al menú.
  final VoidCallback onDone;

  @override
  ConsumerState<TradeScreen> createState() => _TradeScreenState();
}

class _TradeScreenState extends ConsumerState<TradeScreen> {
  MatchCard? _keep;
  MatchCard? _give;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(versusSessionProvider);
    final view = ref.watch(matchControllerProvider);
    final trade = session.trade;
    final rival = session.rival?.username ?? 'your opponent';
    if (trade == null || view == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final options = trade.options;
    final catalog = view.catalog;

    final Widget body;
    if (!options.hasTrade) {
      body = _Message(
        icon: Icons.balance,
        text: "It's a draw: no cards are traded.",
        onDone: widget.onDone,
      );
    } else if (trade.record case final record?) {
      body = _Result(
        record: record,
        catalog: catalog,
        rival: rival,
        decksToComplete: trade.decksToComplete,
        collectionUpdated: trade.collectionUpdated,
        onDone: widget.onDone,
      );
    } else if (!trade.iWon) {
      body = _Message(
        icon: Icons.hourglass_top,
        text: '$rival won the match and is choosing the trade…',
        busy: true,
      );
    } else if (trade.sent) {
      body = _Message(
        icon: Icons.hourglass_top,
        text: 'Sending the trade to $rival…',
        busy: true,
      );
    } else {
      body = _picker(options, catalog, rival);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Card trade'),
        automaticallyImplyLeading: false,
      ),
      body: Padding(padding: const EdgeInsets.all(16), child: body),
    );
  }

  /// El ganador elige qué carta se queda y cuál entrega (CU-07, pasos 1 a 4).
  Widget _picker(TradeOptions options, CardCatalog catalog, String rival) {
    final canConfirm = _keep != null && (options.onlyReceives || _give != null);
    return ListView(
      children: [
        Text(
          'You win! Choose a card from your Trophy Stack to keep.',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        _CardChoices(
          cards: options.keepOptions,
          selected: _keep,
          catalog: catalog,
          onSelect: (card) => setState(() => _keep = card),
        ),
        const SizedBox(height: 20),
        if (options.onlyReceives)
          Text(
            '$rival has none of your cards in their Trophy Stack: you only '
            'receive.',
            style: const TextStyle(color: Colors.white70, fontSize: 16),
          )
        else ...[
          Text(
            "Choose one of your cards from $rival's Trophy Stack to give "
            'back.',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          _CardChoices(
            cards: options.giveOptions,
            selected: _give,
            catalog: catalog,
            onSelect: (card) => setState(() => _give = card),
          ),
        ],
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: canConfirm ? _confirm : null,
            child: const Text('Confirm trade'),
          ),
        ),
      ],
    );
  }

  Future<void> _confirm() async {
    final keep = _keep;
    if (keep == null) return;
    final error = await ref
        .read(versusSessionProvider.notifier)
        .submitTrade(keep, _give);
    if (error != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error)));
    }
  }
}

/// Fila de cartas para elegir una.
class _CardChoices extends StatelessWidget {
  const _CardChoices({
    required this.cards,
    required this.selected,
    required this.catalog,
    required this.onSelect,
  });

  final List<MatchCard> cards;
  final MatchCard? selected;
  final CardCatalog catalog;
  final ValueChanged<MatchCard> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 190,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cards.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final card = cards[index];
          final isSelected = card == selected;
          return Semantics(
            selected: isSelected,
            button: true,
            label: card.card.name,
            child: CardView(
              card: card.card,
              catalog: catalog,
              height: 180,
              highlighted: isSelected,
              dimmed: selected != null && !isSelected,
              borderColor: isSelected ? Colors.amberAccent : null,
              onTap: () => onSelect(card),
            ),
          );
        },
      ),
    );
  }
}

/// Resultado del intercambio (CU-07, paso 5).
class _Result extends StatelessWidget {
  const _Result({
    required this.record,
    required this.catalog,
    required this.rival,
    required this.decksToComplete,
    required this.collectionUpdated,
    required this.onDone,
  });

  final TradeRecord record;
  final CardCatalog catalog;
  final String rival;
  final List<String> decksToComplete;
  final bool collectionUpdated;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    Widget card(String? id, String caption) {
      final entry = id == null ? null : catalog.byId(id);
      return Column(
        children: [
          Text(caption, style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          if (entry != null)
            CardView(card: entry.card, catalog: catalog, height: 200)
          else
            const SizedBox(
              height: 200,
              child: Center(child: Text('No card')),
            ),
        ],
      );
    }

    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              record.won ? 'Trade complete!' : '$rival chose the trade.',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 32,
              runSpacing: 16,
              alignment: WrapAlignment.center,
              children: [
                card(record.receivedCardId, 'You receive'),
                if (!record.won || record.givenCardId != null)
                  card(record.givenCardId, 'You give'),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              collectionUpdated
                  ? 'Your collection is updated.'
                  : 'Your collection could not be updated. '
                        'Tell your teacher.',
              style: const TextStyle(color: Colors.white70),
            ),
            // CU-07 5a: la carta entregada estaba en un mazo.
            if (decksToComplete.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                constraints: const BoxConstraints(maxWidth: 520),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orangeAccent),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber, color: Colors.orangeAccent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(_completeDecksText(decksToComplete)),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(onPressed: onDone, child: const Text('Back to menu')),
          ],
        ),
      ),
    );
  }
}

/// Aviso de que los mazos [names] perdieron la carta entregada (CU-07 5a).
String _completeDecksText(List<String> names) {
  final one = names.length == 1;
  final quoted = names.map((name) => '"$name"').join(', ');
  return 'The card you gave was in your deck${one ? '' : 's'} $quoted. '
      'Complete ${one ? 'it' : 'them'} in the Deck Builder.';
}

/// Aviso al centro con ícono y texto.
class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.text,
    this.busy = false,
    this.onDone,
  });

  final IconData icon;
  final String text;
  final bool busy;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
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
          if (onDone != null) ...[
            const SizedBox(height: 20),
            FilledButton(onPressed: onDone, child: const Text('Back to menu')),
          ],
        ],
      ),
    );
  }
}


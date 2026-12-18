import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:game_engine/game_engine.dart';

import '../../../core/layout/screen_size.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_panel.dart';
import '../../../core/widgets/card_back.dart';
import '../../../core/widgets/game_ui.dart';
import '../../catalog/catalog_providers.dart';
import '../../catalog/domain/card_catalog.dart';
import '../../deck_builder/deck_providers.dart';
import '../../deck_builder/domain/saved_deck.dart';
import '../../deck_builder/presentation/deck_builder_screen.dart';
import '../../match/presentation/match_controller.dart';
import '../../match/presentation/match_screen.dart';
import '../../versus/presentation/versus_screen.dart';

/// Elige contra quién jugar: el sistema, en dos niveles, o 1 vs 1 local
/// (RF-15, RF-16). Arriba muestra el mazo activo con un acceso para
/// cambiarlo; abajo, cada modo es una tarjeta grande.
class ModeSelectionScreen extends ConsumerWidget {
  /// Crea la pantalla.
  const ModeSelectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final decks = ref.watch(savedDecksProvider).value ?? const <SavedDeck>[];
    final activeId = ref.watch(activeDeckIdProvider).value;
    SavedDeck? active;
    for (final deck in decks) {
      if (deck.id == activeId) active = deck;
    }
    final phone = context.isPhone;
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AppBackground(
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(phone ? 10 : 20),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      icon: const Icon(Icons.arrow_back),
                      color: AppColors.textPrimary,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Choose mode',
                        style:
                            (phone
                                    ? theme.textTheme.titleLarge
                                    : theme.textTheme.headlineSmall)
                                ?.copyWith(color: AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: phone ? 6 : 12),
                Expanded(
                  child: catalog.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, _) => Center(
                      child: Text(
                        'Could not load the cards: $error',
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                    data: (catalog) {
                      // Solo se juega con el mazo activo si cumple las reglas.
                      final playable =
                          active != null && active.issuesIn(catalog).isEmpty
                          ? active
                          : null;
                      return SingleChildScrollView(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 980),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _DeckBanner(
                                  catalog: catalog,
                                  deck: playable,
                                  compact: phone,
                                ),
                                SizedBox(height: phone ? 10 : 20),
                                _ModeCards(
                                  catalog: catalog,
                                  activeDeck: playable,
                                  compact: phone,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// El mazo con el que se juega, con un acceso al Deck Builder para
/// cambiarlo. Sin mazo activo válido avisa que se juega con uno al azar.
class _DeckBanner extends ConsumerWidget {
  const _DeckBanner({
    required this.catalog,
    required this.deck,
    required this.compact,
  });

  final CardCatalog catalog;
  final SavedDeck? deck;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final deck = this.deck;
    final effect = deck?.initialEffectIn(catalog);
    return AppPanel(
      borderColor: deck == null ? AppColors.orange : AppColors.accent,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 18,
        vertical: compact ? 8 : 14,
      ),
      child: Row(
        children: [
          SizedBox(
            width: compact ? 40 : 56,
            height: compact ? 44 : 60,
            child: CardBackStack(height: compact ? 42 : 58),
          ),
          SizedBox(width: compact ? 10 : 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  deck == null ? 'NO ACTIVE DECK' : 'ACTIVE DECK',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: deck == null ? AppColors.orange : AppColors.lavender,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  deck == null
                      ? 'You will play with a random deck.'
                      : (deck.name.isEmpty ? 'Unnamed deck' : deck.name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      (compact
                              ? theme.textTheme.titleMedium
                              : theme.textTheme.titleLarge)
                          ?.copyWith(color: AppColors.textPrimary),
                ),
                if (deck != null) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _Tag(
                        icon: Icons.style,
                        text: '${deck.cardCount} cards',
                      ),
                      if (effect != null)
                        _Tag(icon: Icons.auto_awesome, text: effect.name),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: AppColors.gift),
            icon: const Icon(Icons.edit, size: 18),
            label: Text(deck == null ? 'Build a deck' : 'Change'),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const DeckBuilderScreen(),
                ),
              );
              ref
                ..invalidate(savedDecksProvider)
                ..invalidate(activeDeckIdProvider);
            },
          ),
        ],
      ),
    );
  }
}

/// Etiqueta chica con ícono, para los datos del mazo.
class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.input,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.panelBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.lavender),
          const SizedBox(width: 4),
          Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textPrimary),
          ),
        ],
      ),
    );
  }
}

/// Un modo de juego: ícono, título, descripción y etiqueta.
class _Mode {
  const _Mode({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String badge;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

/// Las tres tarjetas de modo: en fila si hay ancho, una debajo de otra si
/// no.
class _ModeCards extends ConsumerWidget {
  const _ModeCards({
    required this.catalog,
    required this.activeDeck,
    required this.compact,
  });

  final CardCatalog catalog;
  final SavedDeck? activeDeck;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Con mazo activo juegas con él; el rival lo arma el sistema según el
    // nivel elegido (RF-15).
    void playVsSystem(OpponentDifficulty difficulty) {
      final deck = activeDeck;
      ref
          .read(matchControllerProvider.notifier)
          .startMatch(
            catalog,
            difficulty: difficulty,
            humanDeck: deck == null
                ? null
                : PlayerDeck(
                    cards: deck.cardsIn(catalog),
                    initialEffect: deck.initialEffectIn(catalog)!,
                  ),
          );
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const MatchScreen()));
    }

    final modes = [
      _Mode(
        title: 'Play vs System (Easy)',
        subtitle: 'The system plays a random deck.',
        badge: 'EASY',
        icon: Icons.smart_toy_outlined,
        color: AppColors.success,
        onTap: () => playVsSystem(OpponentDifficulty.easy),
      ),
      _Mode(
        title: 'Play vs System (Normal)',
        subtitle: 'Its Items and Effects match its Creatures.',
        badge: 'NORMAL',
        icon: Icons.psychology_outlined,
        color: AppColors.orange,
        onTap: () => playVsSystem(OpponentDifficulty.normal),
      ),
      // Dos tablets cercanas, sin internet (RF-16, CU-04). El mazo se
      // confirma en el lobby, después de conectarse.
      _Mode(
        title: '1 vs 1 Local',
        subtitle: 'Two tablets nearby, no internet needed.',
        badge: 'WITH A FRIEND',
        icon: Icons.people_outline,
        color: AppColors.magenta,
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const VersusScreen())),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 560;
        if (wide) {
          return SizedBox(
            height: compact ? 196 : 264,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < modes.length; i++) ...[
                  if (i > 0) SizedBox(width: compact ? 10 : 16),
                  Expanded(
                    child: _ModeCard(mode: modes[i], compact: compact),
                  ),
                ],
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < modes.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _ModeCard(mode: modes[i], compact: true, horizontal: true),
            ],
          ],
        );
      },
    );
  }
}

/// Tarjeta grande de un modo. Es un botón (así lo encuentran los lectores
/// de pantalla y las pruebas) con el estilo de las tarjetas del menú.
class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.mode,
    required this.compact,
    this.horizontal = false,
  });

  final _Mode mode;
  final bool compact;

  /// Ícono a la izquierda y texto a la derecha, para pantallas angostas.
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = Text(
      mode.title,
      textAlign: horizontal ? TextAlign.start : TextAlign.center,
      style: (compact ? theme.textTheme.titleMedium : theme.textTheme.titleLarge)
          ?.copyWith(color: AppColors.textPrimary),
    );
    final subtitle = Text(
      mode.subtitle,
      textAlign: horizontal ? TextAlign.start : TextAlign.center,
      style: theme.textTheme.bodySmall?.copyWith(color: AppColors.lavender),
    );
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: mode.color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: mode.color.withValues(alpha: 0.7)),
      ),
      child: Text(
        mode.badge,
        style: theme.textTheme.labelSmall?.copyWith(
          color: mode.color,
          letterSpacing: 1.1,
        ),
      ),
    );
    final medallion = Medallion(
      icon: mode.icon,
      size: compact ? 48 : 76,
      ring: mode.color,
    );

    final content = horizontal
        ? Row(
            children: [
              medallion,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [title, const SizedBox(height: 2), subtitle],
                ),
              ),
              const SizedBox(width: 8),
              badge,
            ],
          )
        // Todas las tarjetas de la fila miden lo mismo: si el texto no cabe
        // (texto grande, celular chico), el contenido se achica.
        : LayoutBuilder(
            builder: (context, constraints) => FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: constraints.maxWidth,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    badge,
                    SizedBox(height: compact ? 8 : 14),
                    medallion,
                    SizedBox(height: compact ? 8 : 14),
                    title,
                    const SizedBox(height: 4),
                    subtitle,
                  ],
                ),
              ),
            ),
          );

    return TiltCard(
      glow: mode.color,
      radius: 16,
      idleGlow: 0.14,
      child: FilledButton(
        onPressed: mode.onTap,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.panel,
          foregroundColor: AppColors.textPrimary,
          overlayColor: mode.color,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 14 : 18,
            vertical: compact ? 12 : 22,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: mode.color.withValues(alpha: 0.55), width: 1.5),
          ),
        ),
        child: content,
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../core/widgets/app_panel.dart';
import '../../auth/auth_providers.dart';
import '../../auth/domain/app_user.dart';
import '../../catalog/presentation/catalog_screen.dart';
import '../../collection/collection_providers.dart';
import '../../collection/presentation/collection_screen.dart';
import '../../deck_builder/presentation/deck_builder_screen.dart';
import '../../demo/presentation/demo_setup_screen.dart';
import '../../history/presentation/history_screen.dart';
import '../../profile/profile_providers.dart';
import '../../shop/presentation/redeem_dialog.dart';
import '../../shop/presentation/shop_screen.dart';
import 'game_rules_dialog.dart';
import 'mode_selection_screen.dart';
import 'starter_loot_dialog.dart';

/// Menú principal del estudiante: accesos a jugar, sus mazos, su colección,
/// el historial, el catálogo y la demostración; arriba, sus monedas, la
/// tienda, el canje de códigos y las reglas.
class StudentHomeScreen extends ConsumerWidget {
  /// Crea la pantalla.
  const StudentHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).value;
    final username = switch (user) {
      Student(:final username) => username,
      _ => '',
    };
    final coins = ref.watch(profileProvider).value?.coins;
    // Entrega el mazo inicial la primera vez que el estudiante entra, antes
    // de mostrarle el menú (RF-11).
    final starterDeckReady = ref.watch(starterDeckGrantProvider);
    // Solo la primera vez hay un mazo recién entregado que mostrar.
    ref.listen(starterDeckGrantProvider, (_, next) {
      final deck = next.value;
      if (deck != null) showStarterLootDialog(context, deck);
    });

    void open(Widget screen) => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));

    final menu = _MenuLayout(
      big: [
        _MenuItem(
          icon: Icons.style,
          label: 'Deck Builder',
          subtitle: 'Choose your cards for the next clash',
          accent: AppColors.accent,
          onTap: () => open(const DeckBuilderScreen()),
        ),
        _MenuItem(
          icon: Icons.sports_martial_arts,
          label: 'Play a Clash',
          subtitle: 'Start a new match',
          accent: AppColors.orange,
          titleColor: AppColors.orange,
          onTap: () => open(const ModeSelectionScreen()),
        ),
      ],
      small: [
        _MenuItem(
          icon: Icons.collections,
          label: 'Collection',
          subtitle: 'The cards you own',
          accent: AppColors.accent,
          onTap: () => open(const CollectionScreen()),
        ),
        _MenuItem(
          icon: Icons.history,
          label: 'History',
          subtitle: 'Your past matches',
          accent: AppColors.accent,
          onTap: () => open(const HistoryScreen()),
        ),
        _MenuItem(
          icon: Icons.collections_bookmark,
          label: 'Card catalog',
          subtitle: 'Browse every card',
          accent: AppColors.accent,
          onTap: () => open(const CatalogScreen()),
        ),
        _MenuItem(
          icon: Icons.slideshow,
          label: 'Demo mode',
          subtitle: 'Try a sample match',
          accent: AppColors.accent,
          onTap: () => open(const DemoSetupScreen()),
        ),
      ],
    );

    // El menú se muestra mientras se entrega el mazo inicial; la cuenta y
    // "Sign out" están siempre, incluso si la entrega falla.
    final menuBody = starterDeckReady.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Center(
        child: Text(
          'Could not set up your account: $error',
          style: const TextStyle(color: AppColors.error),
        ),
      ),
      data: (_) => menu,
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AppBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 720;
              final topBar = _TopBar(
                coins: coins,
                onShop: () => showShopDialog(context),
                onRedeem: () => showRedeemDialog(context),
                onRules: () => showGameRulesDialog(context),
              );
              final account = _AccountRow(
                username: username,
                onSignOut: () => ref.read(sessionProvider.notifier).signOut(),
              );
              if (wide) {
                return Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 220,
                        child: Column(
                          children: [
                            const AppLogo(size: 88),
                            const SizedBox(height: 24),
                            account,
                          ],
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            topBar,
                            const SizedBox(height: 16),
                            Expanded(
                              child: SingleChildScrollView(child: menuBody),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AppLogo(size: 64, showTagline: false),
                    const SizedBox(height: 12),
                    topBar,
                    const SizedBox(height: 16),
                    menuBody,
                    const SizedBox(height: 16),
                    account,
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Fila de arriba: monedas, tienda, canje de códigos y reglas.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.coins,
    required this.onShop,
    required this.onRedeem,
    required this.onRules,
  });

  final int? coins;
  final VoidCallback onShop;
  final VoidCallback onRedeem;
  final VoidCallback onRules;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.panel,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.panelBorder, width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.monetization_on, color: AppColors.orange),
              const SizedBox(width: 6),
              Text(
                '${coins ?? '…'}',
                style: const TextStyle(
                  fontFamily: 'Fredoka',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.orange,
                ),
              ),
            ],
          ),
        ),
        IconButton.filled(
          tooltip: 'Shop',
          icon: const Icon(Icons.shopping_bag_outlined),
          style: IconButton.styleFrom(
            backgroundColor: AppColors.panel,
            foregroundColor: AppColors.textPrimary,
            minimumSize: const Size(minTouchTarget, minTouchTarget),
            side: const BorderSide(color: AppColors.panelBorder, width: 1.5),
          ),
          onPressed: onShop,
        ),
        IconButton.filled(
          tooltip: 'Redeem code',
          icon: const Icon(Icons.card_giftcard),
          style: IconButton.styleFrom(
            backgroundColor: AppColors.gift,
            foregroundColor: AppColors.onPrimary,
            minimumSize: const Size(minTouchTarget, minTouchTarget),
          ),
          onPressed: onRedeem,
        ),
        FilledButton.icon(
          onPressed: onRules,
          icon: const Icon(Icons.menu_book),
          label: const Text('Game Rules'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.lavender,
            foregroundColor: AppColors.onLavender,
            minimumSize: const Size(minTouchTarget, minTouchTarget),
            textStyle: const TextStyle(
              fontFamily: 'Fredoka',
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Nombre del estudiante y salir de la sesión.
class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.username, required this.onSignOut});

  final String username;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.account_circle_outlined,
              color: AppColors.lavender,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                username,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        TextButton.icon(
          onPressed: onSignOut,
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
        ),
      ],
    );
  }
}

class _MenuItem {
  const _MenuItem({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.accent,
    required this.onTap,
    this.titleColor = AppColors.textPrimary,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final Color accent;
  final Color titleColor;
  final VoidCallback onTap;
}

/// Dos tarjetas grandes arriba y las demás en una grilla debajo.
class _MenuLayout extends StatelessWidget {
  const _MenuLayout({required this.big, required this.small});

  final List<_MenuItem> big;
  final List<_MenuItem> small;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns = constraints.maxWidth >= 520;
            final cards = [
              for (final item in big) _MenuCard(item: item, large: true),
            ];
            return twoColumns
                ? IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: cards[0]),
                        const SizedBox(width: 16),
                        Expanded(child: cards[1]),
                      ],
                    ),
                  )
                : Column(
                    children: [cards[0], const SizedBox(height: 12), cards[1]],
                  );
          },
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            // Cuatro por fila si caben a 170 dp o más; si no, dos.
            const gap = 12.0;
            final columns = constraints.maxWidth >= 4 * 170 + 3 * gap ? 4 : 2;
            final width =
                (constraints.maxWidth - (columns - 1) * gap) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final item in small)
                  SizedBox(
                    width: width,
                    child: _MenuCard(item: item),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Tarjeta oscura del menú, con un ícono dentro de un recuadro de color.
class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.item, this.large = false});

  final _MenuItem item;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tile = large ? 64.0 : 48.0;
    return Semantics(
      button: true,
      label: item.label,
      excludeSemantics: true,
      child: AppPanel(
        key: ValueKey('menu-${item.label}'),
        onTap: item.onTap,
        padding: EdgeInsets.all(large ? 20 : 12),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: large ? 96 : minTouchTarget),
          child: Row(
            children: [
              Container(
                width: tile,
                height: tile,
                decoration: BoxDecoration(
                  color: item.accent.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  item.icon,
                  size: tile * 0.55,
                  color: item.accent == AppColors.accent
                      ? AppColors.lavender
                      : item.accent,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.label,
                      style:
                          (large
                                  ? theme.textTheme.titleLarge
                                  : theme.textTheme.titleMedium)
                              ?.copyWith(color: item.titleColor),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.lavender,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

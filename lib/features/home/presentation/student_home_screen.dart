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
      deckBuilder: _MenuItem(
        icon: Icons.style,
        label: 'Deck Builder',
        subtitle: 'Choose your cards for the next clash',
        accent: AppColors.accent,
        onTap: () => open(const DeckBuilderScreen()),
      ),
      play: _MenuItem(
        icon: Icons.sports_martial_arts,
        label: 'Play a Clash',
        subtitle: 'Start a new match',
        accent: AppColors.orange,
        titleColor: AppColors.orange,
        onTap: () => open(const ModeSelectionScreen()),
      ),
      small: [
        _MenuItem(
          icon: Icons.collections,
          label: 'Collection',
          subtitle: '',
          accent: AppColors.accent,
          onTap: () => open(const CollectionScreen()),
        ),
        _MenuItem(
          icon: Icons.history,
          label: 'History',
          subtitle: '',
          accent: AppColors.accent,
          onTap: () => open(const HistoryScreen()),
        ),
        _MenuItem(
          icon: Icons.collections_bookmark,
          label: 'Card catalog',
          subtitle: '',
          accent: AppColors.accent,
          onTap: () => open(const CatalogScreen()),
        ),
      ],
      demo: _MenuItem(
        icon: Icons.slideshow,
        label: 'Demo mode',
        subtitle: '',
        accent: AppColors.lavender,
        onTap: () => open(const DemoSetupScreen()),
      ),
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
              final account = _AccountChip(
                username: username,
                onSignOut: () => ref.read(sessionProvider.notifier).signOut(),
              );
              if (wide) {
                // Cuenta a la izquierda y botones a la derecha arriba; el
                // logo y el menú, centrados en el resto de la pantalla.
                return Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          account,
                          const SizedBox(width: 16),
                          Expanded(child: topBar),
                        ],
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, area) => SingleChildScrollView(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: area.maxHeight,
                              ),
                              child: Center(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    const SizedBox(
                                      width: 240,
                                      child: AppLogo(size: 88),
                                    ),
                                    const SizedBox(width: 24),
                                    Flexible(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 680,
                                        ),
                                        child: menuBody,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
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
                    Align(alignment: Alignment.centerLeft, child: account),
                    const SizedBox(height: 12),
                    const AppLogo(size: 64, showTagline: false),
                    const SizedBox(height: 12),
                    topBar,
                    const SizedBox(height: 16),
                    menuBody,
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

/// Chip pequeño con el nombre del estudiante y "Sign out".
class _AccountChip extends StatelessWidget {
  const _AccountChip({required this.username, required this.onSignOut});

  final String username;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: minTouchTarget),
      padding: const EdgeInsets.only(left: 14, right: 4),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.panelBorder, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.account_circle_outlined,
            color: AppColors.lavender,
            size: 20,
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: Text(
              username,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          const SizedBox(width: 4),
          TextButton(
            onPressed: onSignOut,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.lavender,
              shape: const StadiumBorder(),
            ),
            child: const Text('Sign out'),
          ),
        ],
      ),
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

/// Menú: dos tarjetas altas (Deck Builder y Play a Clash), una fila más
/// chica con tres accesos y, debajo, un botón discreto para el modo demo.
/// Los elementos aparecen escalonados al entrar (300 ms cada uno).
class _MenuLayout extends StatefulWidget {
  const _MenuLayout({
    required this.deckBuilder,
    required this.play,
    required this.small,
    required this.demo,
  });

  final _MenuItem deckBuilder;
  final _MenuItem play;
  final List<_MenuItem> small;
  final _MenuItem demo;

  @override
  State<_MenuLayout> createState() => _MenuLayoutState();
}

class _MenuLayoutState extends State<_MenuLayout>
    with SingleTickerProviderStateMixin {
  // 6 elementos escalonados cada 80 ms, de 300 ms cada uno: 700 ms en total.
  static const _total = Duration(milliseconds: 700);
  static const _step = 80;
  static const _each = 300;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _total,
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _entrance(int index, Widget child) {
    final start = index * _step / _total.inMilliseconds;
    final end = start + _each / _total.inMilliseconds;
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, end.clamp(0, 1).toDouble(), curve: Curves.easeOut),
    );
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.08),
          end: Offset.zero,
        ).animate(curve),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns = constraints.maxWidth >= 480;
            final deck = _entrance(0, _BigCard(item: widget.deckBuilder));
            final play = _entrance(1, _BigCard(item: widget.play, glow: true));
            return twoColumns
                ? IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: deck),
                        const SizedBox(width: 16),
                        Expanded(child: play),
                      ],
                    ),
                  )
                : Column(children: [deck, const SizedBox(height: 12), play]);
          },
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 12.0;
            final columns = constraints.maxWidth >= 3 * 150 + 2 * gap ? 3 : 1;
            final width =
                (constraints.maxWidth - (columns - 1) * gap) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < widget.small.length; i++)
                  SizedBox(
                    width: width,
                    child: _entrance(2 + i, _SmallCard(item: widget.small[i])),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        _entrance(
          5,
          Center(
            child: TextButton.icon(
              key: ValueKey('menu-${widget.demo.label}'),
              onPressed: widget.demo.onTap,
              icon: Icon(widget.demo.icon),
              label: Text(widget.demo.label),
              style: TextButton.styleFrom(foregroundColor: AppColors.lavender),
            ),
          ),
        ),
      ],
    );
  }
}

/// Envuelve una tarjeta para que suba un poco y brille al pasar el mouse o
/// al enfocarla con el teclado (200 ms).
class _Lift extends StatefulWidget {
  const _Lift({required this.child, this.glowColor = AppColors.accent});

  final Widget child;
  final Color glowColor;

  @override
  State<_Lift> createState() => _LiftState();
}

class _LiftState extends State<_Lift> {
  bool _active = false;

  void _set(bool value) {
    if (_active != value) setState(() => _active = value);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => _set(true),
      onExit: (_) => _set(false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: _set,
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          offset: _active ? const Offset(0, -0.03) : Offset.zero,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: widget.glowColor.withValues(alpha: _active ? 0.55 : 0),
                  blurRadius: _active ? 24 : 0,
                ),
              ],
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Tarjeta alta: título centrado y el ícono grande abajo. Con [glow], un
/// brillo naranja suave la marca como la acción principal.
class _BigCard extends StatelessWidget {
  const _BigCard({required this.item, this.glow = false});

  final _MenuItem item;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = Semantics(
      button: true,
      label: item.label,
      excludeSemantics: true,
      child: AppPanel(
        key: ValueKey('menu-${item.label}'),
        onTap: item.onTap,
        borderColor: glow ? AppColors.orange : AppColors.panelBorder,
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 170),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                item.label,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: item.titleColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                item.subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.lavender,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: item.accent.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  item.icon,
                  size: 42,
                  color: item.accent == AppColors.accent
                      ? AppColors.lavender
                      : item.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return _Lift(
      glowColor: glow ? AppColors.orange : AppColors.accent,
      child: glow
          ? DecoratedBox(
              // Brillo naranja suave y fijo, siempre visible.
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.orange.withValues(alpha: 0.25),
                    blurRadius: 20,
                  ),
                ],
              ),
              child: card,
            )
          : card,
    );
  }
}

/// Tarjeta chica de la fila de accesos: ícono y nombre.
class _SmallCard extends StatelessWidget {
  const _SmallCard({required this.item});

  final _MenuItem item;

  @override
  Widget build(BuildContext context) {
    return _Lift(
      child: Semantics(
        button: true,
        label: item.label,
        excludeSemantics: true,
        child: AppPanel(
          key: ValueKey('menu-${item.label}'),
          onTap: item.onTap,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(item.icon, size: 24, color: AppColors.lavender),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    item.label,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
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

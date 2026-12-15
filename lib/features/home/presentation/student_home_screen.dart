import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import 'mode_selection_screen.dart';

/// Menú principal del estudiante: accesos a jugar, su colección, sus mazos,
/// la tienda, el historial y el catálogo de cartas.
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

    void open(Widget screen) => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));

    final items = <_MenuItem>[
      _MenuItem(
        icon: Icons.play_arrow_outlined,
        label: 'Play',
        onTap: () => open(const ModeSelectionScreen()),
      ),
      _MenuItem(
        icon: Icons.collections_outlined,
        label: 'Collection',
        onTap: () => open(const CollectionScreen()),
      ),
      _MenuItem(
        icon: Icons.style_outlined,
        label: 'Decks',
        onTap: () => open(const DeckBuilderScreen()),
      ),
      _MenuItem(
        icon: Icons.storefront_outlined,
        label: 'Shop',
        onTap: () => showShopDialog(context),
      ),
      _MenuItem(
        icon: Icons.history_outlined,
        label: 'History',
        onTap: () => open(const HistoryScreen()),
      ),
      _MenuItem(
        icon: Icons.collections_bookmark_outlined,
        label: 'Card catalog',
        onTap: () => open(const CatalogScreen()),
      ),
      _MenuItem(
        icon: Icons.slideshow,
        label: 'Demo mode',
        onTap: () => open(const DemoSetupScreen()),
      ),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFF1B2636),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(username),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                const Icon(Icons.monetization_on_outlined),
                const SizedBox(width: 4),
                Text(
                  '${coins ?? '…'}',
                  style: const TextStyle(fontSize: 16),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Shop',
            icon: const Icon(Icons.shopping_bag_outlined),
            onPressed: () => showShopDialog(context),
          ),
          IconButton(
            tooltip: 'Redeem code',
            icon: const Icon(Icons.card_giftcard, color: Colors.amber),
            onPressed: () => showRedeemDialog(context),
          ),
          TextButton(
            onPressed: () => ref.read(sessionProvider.notifier).signOut(),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: const Text('Sign out', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: SafeArea(
        child: starterDeckReady.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Text(
              'Could not set up your account: $error',
              style: const TextStyle(color: Colors.redAccent),
            ),
          ),
          data: (_) => Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 16,
                runSpacing: 16,
                children: [for (final item in items) _MenuCard(item: item)],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuItem {
  const _MenuItem({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.item});

  final _MenuItem item;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 140,
      height: 120,
      child: Card(
        color: const Color(0xFF26354B),
        child: InkWell(
          onTap: item.onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(item.icon, color: Colors.white, size: 36),
                const SizedBox(height: 8),
                Text(
                  item.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

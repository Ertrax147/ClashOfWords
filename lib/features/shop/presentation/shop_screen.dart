import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connectivity/connectivity_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../collection/collection_providers.dart';
import '../../profile/profile_providers.dart';
import '../data/local_shop_repository.dart';
import '../domain/shop_repository.dart';
import '../shop_providers.dart';
import 'pack_opening_screen.dart';
import 'shop_dialog_frame.dart';

/// Explica en inglés, para la pantalla, qué salió mal en la tienda.
///
/// [action] completa el aviso de falta de conexión, por ejemplo "Buying
/// packs".
String explainShopError(Object error, {String action = 'This'}) {
  final code = error is ShopException ? error.code : null;
  return switch (code) {
    insufficientCoinsCode => 'Not enough coins to buy a pack.',
    codeAlreadyRedeemedCode => 'You already redeemed this code.',
    codeLimitReachedCode => 'This code is not valid or has run out.',
    serviceUnavailableCode => '$action requires an internet connection.',
    _ => 'Something went wrong. Please try again.',
  };
}

final _keyRandom = Random();
int _keyCounter = 0;

/// Clave nueva para cada compra: el repositorio no cobra dos veces con la
/// misma.
///
/// No usa desplazamientos de bits: en web se truncan a 32 bits y
/// `Random.nextInt(1 << 32)` lanzaba un error que impedía comprar.
String newIdempotencyKey() =>
    '${DateTime.now().microsecondsSinceEpoch}-${_keyCounter++}-'
    '${_keyRandom.nextInt(1000000)}';

/// Actualiza el saldo y la colección en la interfaz.
void refreshAfterShop(WidgetRef ref) {
  ref.invalidate(profileProvider);
  ref.invalidate(collectionProvider);
}

/// Abre la tienda como ventana modal (CU-11).
Future<void> showShopDialog(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const ShopScreen());

/// Fila "Your Balance:" con el saldo en amarillo.
class BalanceRow extends ConsumerWidget {
  /// Crea la fila.
  const BalanceRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final coins = ref.watch(profileProvider).value?.coins;
    return Row(
      children: [
        const Expanded(
          child: Text('Your Balance:', style: TextStyle(fontSize: 16)),
        ),
        const Icon(Icons.monetization_on, color: AppColors.orange),
        const SizedBox(width: 4),
        Text(
          '${coins ?? '…'} Coins',
          style: const TextStyle(
            fontFamily: 'Fredoka',
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.orange,
          ),
        ),
      ],
    );
  }
}

/// Tienda "Vocabulary Card Shop": saldo, sobre, compra y, después de
/// comprar, la apertura del sobre (CU-11).
class ShopScreen extends ConsumerStatefulWidget {
  /// Crea la ventana.
  const ShopScreen({super.key});

  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  bool _busy = false;
  String? _error;

  /// Cartas del sobre que se está abriendo, o `null` si se ve la tienda.
  List<String>? _opening;

  /// Cambia en cada sobre, para que la vista de apertura empiece de cero.
  int _packNumber = 0;

  Future<void> _buy() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final shop = await ref.read(shopRepositoryProvider.future);
      final result = await shop.buyPack(idempotencyKey: newIdempotencyKey());
      refreshAfterShop(ref);
      if (mounted) {
        setState(() {
          _opening = result.cardIds;
          _packNumber++;
        });
      }
    } on Object catch (error, stackTrace) {
      debugPrint('Shop error: $error\n$stackTrace');
      if (mounted) {
        setState(
          () => _error = explainShopError(error, action: 'Buying packs'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final price =
        ref.watch(shopRepositoryProvider).value?.packPrice ?? defaultPackPrice;
    final opening = _opening;

    return ShopDialogFrame(
      icon: Icons.shopping_bag,
      iconColor: AppColors.orange,
      title: 'Vocabulary Card Shop',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const BalanceRow(),
          const SizedBox(height: 16),
          if (opening == null) ...[
            const _PackImage(),
            const SizedBox(height: 12),
            const Text(
              'Vocabulary Booster Pack',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'Expands your collection with 3 randomly selected words from '
              'the active catalog',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.lavender),
            ),
            const SizedBox(height: 16),
            GradientButton(
              onPressed: _busy ? null : _buy,
              child: Text('Buy Pack for $price Coins'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.error, fontSize: 16),
              ),
            ],
            if (showConnectivitySwitch)
              SwitchListTile(
                title: const Text('Simulate no connection (debug)'),
                value: ref.watch(simulatedOfflineProvider),
                onChanged: ref.read(simulatedOfflineProvider.notifier).set,
              ),
          ] else
            PackOpeningView(
              key: ValueKey('pack-$_packNumber'),
              cardIds: opening,
              error: _error,
              onBuyAnother: _busy ? null : _buy,
              onDone: () => Navigator.of(context).pop(),
            ),
        ],
      ),
    );
  }
}

/// Imagen provisional del sobre: el nombre del juego sobre morado y magenta.
class _PackImage extends StatelessWidget {
  const _PackImage();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 150,
        height: 190,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.accent, AppColors.magenta],
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.lavender, width: 2),
          boxShadow: [
            BoxShadow(
              blurRadius: 18,
              color: AppColors.accent.withValues(alpha: 0.6),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: const Text(
          'CLASH\nOF\nWORDS',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            height: 1.1,
          ),
        ),
      ),
    );
  }
}

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connectivity/connectivity_service.dart';
import '../../../core/layout/screen_size.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/widgets/card_back.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../collection/collection_providers.dart';
import '../../collection/domain/collection.dart';
import '../../history/domain/card_acquisition_record.dart';
import '../../history/history_providers.dart';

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
    showAppDialog<void>(context: context, builder: (_) => const ShopScreen());

/// Fila "Your Balance:" con el saldo en naranjo, sobre un fondo propio para
/// que se lea como el dato principal de la ventana.
class BalanceRow extends ConsumerWidget {
  /// Crea la fila.
  const BalanceRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final coins = ref.watch(profileProvider).value?.coins;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: AppColors.input,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: AppColors.panelBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text('Your Balance:', style: theme.textTheme.bodyMedium),
          ),
          const Icon(Icons.monetization_on, color: AppColors.orange),
          const SizedBox(width: AppSpacing.xs),
          Text(
            '${coins ?? '…'} Coins',
            style: theme.textTheme.labelLarge?.copyWith(
              color: AppColors.orange,
            ),
          ),
        ],
      ),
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
      if (result.cardIds.isNotEmpty) {
        final collection = await ref.read(collectionRepositoryProvider.future);
        await collection.addCards(result.cardIds, CardOrigin.pack);
      }
      final profiles = ref.read(profileRepositoryProvider);
      final current = await profiles.load();
      final delta = result.coinsLeft - current.coins;
      if (delta != 0) {
        await profiles.adjustCoins(delta);
      }
      final historyRepo = ref.read(cardAcquisitionRepositoryProvider);
      if (historyRepo != null) {
        await historyRepo.add(
          CardAcquisitionRecord(
            id: 'pack_${DateTime.now().microsecondsSinceEpoch}',
            source: AcquisitionSource.pack,
            cardIds: result.cardIds,
            obtainedAt: DateTime.now(),
            coinsSpent: delta < 0 ? -delta : 0,
          ),
        );
        ref.invalidate(cardAcquisitionHistoryProvider);
      }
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
    final theme = Theme.of(context);
    final phone = context.isPhone;
    final details = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Vocabulary Booster Pack',
          textAlign: TextAlign.center,
          style: phone
              ? theme.textTheme.titleMedium
              : theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Expands your collection with 3 randomly selected words from '
          'the active catalog',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: AppColors.lavender,
          ),
        ),
        SizedBox(height: phone ? AppSpacing.md : AppSpacing.xl),
        GradientButton(
          onPressed: _busy ? null : _buy,
          child: Text('Buy Pack for $price Coins'),
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.md),
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.error,
              ),
            ),
          ),
        ],
      ],
    );

    return PackTakeover(
      open: opening != null,
      takeover: opening == null
          ? const SizedBox.shrink()
          : PackOpeningView(
              key: ValueKey('pack-$_packNumber'),
              cardIds: opening,
              error: _error,
              onBuyAnother: _busy ? null : _buy,
              onDone: () => Navigator.of(context).pop(),
            ),
      child: ShopDialogFrame(
        icon: Icons.shopping_bag,
        iconColor: AppColors.orange,
        title: 'Vocabulary Card Shop',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const BalanceRow(),
            SizedBox(height: phone ? AppSpacing.md : AppSpacing.xl),
            if (opening == null) ...[
              // En un celular el sobre va al lado del texto y del botón, así
              // "Buy Pack" se ve sin hacer scroll.
              if (phone)
                Row(
                  children: [
                    const _PackImage(height: 110),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: details),
                  ],
                )
              else ...[
                const _PackImage(),
                const SizedBox(height: AppSpacing.lg),
                details,
              ],
              if (showConnectivitySwitch)
                SwitchListTile(
                  title: const Text('Simulate no connection (debug)'),
                  value: ref.watch(simulatedOfflineProvider),
                  onChanged: ref.read(simulatedOfflineProvider.notifier).set,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Imagen del sobre: tres reversos de carta abanicados, porque trae 3
/// cartas.
class _PackImage extends StatelessWidget {
  const _PackImage({this.height = 190});

  /// Alto de cada reverso.
  final double height;

  @override
  Widget build(BuildContext context) {
    return Center(child: CardBackStack(height: height));
  }
}

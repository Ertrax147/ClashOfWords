import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../profile/profile_providers.dart';
import '../../collection/collection_providers.dart';
import '../../collection/domain/collection.dart';
import '../../history/domain/card_acquisition_record.dart';
import '../../history/history_providers.dart';

import '../shop_providers.dart';
import 'pack_opening_screen.dart';
import 'shop_dialog_frame.dart';
import 'shop_screen.dart';

/// Abre el canje de códigos como ventana modal (CU-12).
Future<void> showRedeemDialog(BuildContext context) =>
    showAppDialog<void>(context: context, builder: (_) => const RedeemDialog());

/// Ventana "Redeem Reward Code": el estudiante ingresa el código que le dio
/// el profesor (CU-12).
class RedeemDialog extends ConsumerStatefulWidget {
  /// Crea la ventana.
  const RedeemDialog({super.key});

  @override
  ConsumerState<RedeemDialog> createState() => _RedeemDialogState();
}

class _RedeemDialogState extends ConsumerState<RedeemDialog> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _success;

  /// Cartas que otorgó el código, para mostrarlas dándolas vuelta.
  List<String>? _cards;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _claim() async {
    final code = _controller.text.trim();
    if (_busy || code.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final shop = await ref.read(shopRepositoryProvider.future);
      final result = await shop.redeemCode(code);
      debugPrint("REDEEM RESULT -> coins:${result.coins}, coinsLeft:${result.coinsLeft}, cardIds:${result.cardIds}");
      if (result.cardIds.isNotEmpty) {
        final collection = await ref.read(collectionRepositoryProvider.future);
        await collection.addCards(result.cardIds, CardOrigin.pack);
      }
      final historyRepo = ref.read(cardAcquisitionRepositoryProvider);
      if (historyRepo != null) {
        await historyRepo.add(
          CardAcquisitionRecord(
            id: 'code_${DateTime.now().microsecondsSinceEpoch}',
            source: AcquisitionSource.code,
            cardIds: result.cardIds,
            obtainedAt: DateTime.now(),
            coinsGained: result.coins,
            code: code,
          ),
        );
        ref.invalidate(cardAcquisitionHistoryProvider);
      }
      if (result.coinsLeft > 0) {
        final profiles = ref.read(profileRepositoryProvider);
        final current = await profiles.load();
        final delta = result.coinsLeft - current.coins;
        if (delta != 0) {
          await profiles.adjustCoins(delta);
        }
      }
      refreshAfterShop(ref);
      _controller.clear();
      if (!mounted) return;
      setState(() {
        _success = result.coins > 0
            ? 'Reward claimed: +${result.coins} coins!'
            : 'Reward claimed!';
        _cards = result.cardIds.isEmpty ? null : result.cardIds;
      });
    } on Object catch (error, stackTrace) {
      debugPrint('Shop error: $error\n$stackTrace');
      if (mounted) {
        setState(
          () => _error = explainShopError(error, action: 'Redeeming codes'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cards = _cards;
    final theme = Theme.of(context);
    return PackTakeover(
      open: cards != null,
      takeover: cards == null
          ? const SizedBox.shrink()
          : PackOpeningView(
              cardIds: cards,
              onDone: () => Navigator.of(context).pop(),
            ),
      child: ShopDialogFrame(
        icon: Icons.card_giftcard,
        iconColor: AppColors.gift,
        title: 'Redeem Reward Code',
        maxWidth: cards == null ? 440 : 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_success != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Semantics(
                  liveRegion: true,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.check_circle,
                        color: AppColors.success,
                        size: 20,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Flexible(
                        child: Text(
                          _success!,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: AppColors.success,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (cards == null) ...[
              Text(
                'Enter a code distributed by your teacher to claim extra coins '
                'or random cards packs.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.lavender,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: _controller,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Reward code',
                  hintText: 'e.g. CLASH2026',
                  prefixIcon: Icon(Icons.confirmation_number_outlined),
                ),
                onSubmitted: (_) => _claim(),
              ),
              const SizedBox(height: AppSpacing.lg),
              GradientButton(
                onPressed: _busy ? null : _claim,
                child: const Text('Claim Reward'),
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
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../shop_providers.dart';
import 'pack_opening_screen.dart';
import 'shop_dialog_frame.dart';
import 'shop_screen.dart';

/// Abre el canje de códigos como ventana modal (CU-12).
Future<void> showRedeemDialog(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const RedeemDialog());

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
    return ShopDialogFrame(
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
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _success!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.success, fontSize: 16),
              ),
            ),
          if (cards != null)
            PackOpeningView(
              cardIds: cards,
              onDone: () => Navigator.of(context).pop(),
            )
          else ...[
            const Text(
              'Enter a code distributed by your teacher to claim extra coins '
              'or random cards packs.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.lavender),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Reward code',
                hintText: 'E.G CLASH2026',
              ),
              onSubmitted: (_) => _claim(),
            ),
            const SizedBox(height: 16),
            GradientButton(
              onPressed: _busy ? null : _claim,
              child: const Text('Claim Reward'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.error, fontSize: 16),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

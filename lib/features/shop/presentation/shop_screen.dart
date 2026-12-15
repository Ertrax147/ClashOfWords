import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connectivity/connectivity_service.dart';
import '../../collection/collection_providers.dart';
import '../../profile/profile_providers.dart';
import '../domain/shop_repository.dart';
import '../shop_providers.dart';
import 'pack_opening_screen.dart';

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

/// Tienda: saldo, precio del sobre, compra y canje de códigos (CU-11,
/// CU-12).
class ShopScreen extends ConsumerStatefulWidget {
  /// Crea la pantalla.
  const ShopScreen({super.key});

  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  final _codeController = TextEditingController();
  bool _busy = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  /// Clave nueva para cada compra: el repositorio no cobra dos veces con la
  /// misma.
  String _newKey() =>
      '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 32)}';

  void _show(String message, {bool error = false}) => setState(() {
    _message = message;
    _messageIsError = error;
  });

  void _refresh() {
    ref.invalidate(profileProvider);
    ref.invalidate(collectionProvider);
  }

  /// Muestra la apertura del sobre, si trae cartas.
  Future<void> _openPack(List<String> cardIds) async {
    if (cardIds.isEmpty || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PackOpeningScreen(cardIds: cardIds),
      ),
    );
  }

  Future<void> _buy() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final shop = await ref.read(shopRepositoryProvider.future);
      final result = await shop.buyPack(idempotencyKey: _newKey());
      _refresh();
      _show('Pack bought: ${result.cardIds.length} cards added.');
      await _openPack(result.cardIds);
    } on Object catch (error) {
      _show(explainShopError(error, action: 'Buying packs'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _redeem() async {
    final code = _codeController.text.trim();
    if (_busy || code.isEmpty) return;
    setState(() => _busy = true);
    try {
      final shop = await ref.read(shopRepositoryProvider.future);
      final result = await shop.redeemCode(code);
      _refresh();
      _codeController.clear();
      final parts = [
        if (result.coins > 0) '+${result.coins} coins',
        if (result.cardIds.isNotEmpty) '${result.cardIds.length} cards added',
      ];
      _show('Code redeemed: ${parts.join(', ')}.');
      await _openPack(result.cardIds);
    } on Object catch (error) {
      _show(explainShopError(error, action: 'Redeeming codes'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final coins = ref.watch(profileProvider).value?.coins;
    final price = ref.watch(shopRepositoryProvider).value?.packPrice;

    return Scaffold(
      backgroundColor: const Color(0xFF1B2636),
      appBar: AppBar(title: const Text('Shop')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.monetization_on_outlined),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Balance: ${coins ?? '…'} coins',
                      style: const TextStyle(fontSize: 20),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Card(
                color: const Color(0xFF26354B),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const Text('Card pack', style: TextStyle(fontSize: 20)),
                      const SizedBox(height: 4),
                      const Text('3 random cards'),
                      Text('Price: ${price ?? '…'} coins'),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _busy ? null : _buy,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(160, 48),
                        ),
                        child: const Text('Buy pack'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                color: const Color(0xFF26354B),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      TextField(
                        controller: _codeController,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Redeem code',
                          border: OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => _redeem(),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _busy ? null : _redeem,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(160, 48),
                        ),
                        child: const Text('Redeem'),
                      ),
                    ],
                  ),
                ),
              ),
              if (showConnectivitySwitch) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  title: const Text('Simulate no connection (debug)'),
                  value: ref.watch(simulatedOfflineProvider),
                  onChanged: ref.read(simulatedOfflineProvider.notifier).set,
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 16),
                Text(
                  _message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: _messageIsError
                        ? Colors.redAccent
                        : Colors.lightGreenAccent,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

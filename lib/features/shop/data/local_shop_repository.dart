import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/connectivity/connectivity_service.dart';
import '../../collection/domain/collection.dart';
import '../../collection/domain/collection_repository.dart';
import '../../profile/domain/profile_repository.dart';
import '../domain/redeem_code.dart';
import '../domain/redemption_ledger.dart';
import '../domain/shop_repository.dart';
import 'local_pack_generator.dart';
import 'local_redemption_ledger.dart';

/// Precio de un sobre por defecto, en coins (RF-12).
const defaultPackPrice = 50;

/// Tienda que guarda todo en la tablet (CU-11, CU-12), separado por
/// [username] (RNF-05).
///
/// Descuenta las coins del perfil y agrega las cartas con
/// `CollectionRepository.addCards`. Los códigos de canje salen de [codes].
class LocalShopRepository implements ShopRepository {
  /// Crea la tienda del estudiante [username].
  LocalShopRepository({
    required this.username,
    required this.profiles,
    required this.collection,
    required this.generator,
    required this.connectivity,
    this.codes = const EmptyRedeemCodeSource(),
    this.ledger = const LocalRedemptionLedger(),
    this.packPrice = defaultPackPrice,
  });

  /// Nombre de usuario del estudiante.
  final String username;

  /// Perfil, de donde salen y adonde vuelven las coins.
  final ProfileRepository profiles;

  /// Colección a la que se agregan las cartas.
  final CollectionRepository collection;

  /// Arma los sobres.
  final LocalPackGenerator generator;

  /// Dice si hay conexión: comprar y canjear la necesitan (RF-08).
  final ConnectivityService connectivity;

  /// Códigos de canje conocidos.
  final RedeemCodeSource codes;

  /// Registro de los canjes hechos.
  final RedemptionLedger ledger;

  @override
  final int packPrice;

  /// Última operación, para que dos toques seguidos no se mezclen: cada
  /// operación espera a que termine la anterior.
  Future<void> _lastOperation = Future.value();

  String get _purchasesKey => 'shop_purchases_$username';

  /// Corre [action] cuando terminan las operaciones anteriores.
  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _lastOperation.then((_) => action());
    _lastOperation = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  Future<PackResult> buyPack({required String idempotencyKey}) =>
      _serialized(() async {
        await _requireConnection();
        final prefs = await SharedPreferences.getInstance();
        final purchases = _readMap(prefs.getString(_purchasesKey));

        final previous = purchases[idempotencyKey];
        if (previous != null) {
          final profile = await profiles.load();
          return PackResult(
            cardIds: List<String>.from(previous as List),
            coinsLeft: profile.coins,
          );
        }

        final profile = await profiles.load();
        if (profile.coins < packPrice) {
          throw const ShopException(insufficientCoinsCode);
        }
        final cardIds = generator.openPack();
        final updated = await profiles.adjustCoins(-packPrice);
        await collection.addCards(cardIds, CardOrigin.pack);
        purchases[idempotencyKey] = cardIds;
        await prefs.setString(_purchasesKey, jsonEncode(purchases));
        return PackResult(cardIds: cardIds, coinsLeft: updated.coins);
      });

  @override
  Future<RedeemResult> redeemCode(String code) => _serialized(() async {
    await _requireConnection();
    final normalized = normalizeRedeemCode(code);
    final redeemCode = normalized.isEmpty ? null : await codes.find(normalized);
    if (redeemCode == null) {
      throw const ShopException(codeLimitReachedCode);
    }

    if (await ledger.hasRedeemed(username: username, code: normalized)) {
      throw const ShopException(codeAlreadyRedeemedCode);
    }
    final limit = redeemCode.maxRedemptions;
    if (limit != null && await ledger.countOf(normalized) >= limit) {
      throw const ShopException(codeLimitReachedCode);
    }

    await ledger.record(username: username, code: normalized);

    final cardIds = [
      for (var i = 0; i < redeemCode.packs; i++) ...generator.openPack(),
    ];
    final updated = redeemCode.coins > 0
        ? await profiles.adjustCoins(redeemCode.coins)
        : await profiles.load();
    if (cardIds.isNotEmpty) {
      await collection.addCards(cardIds, CardOrigin.pack);
    }
    return RedeemResult(
      coins: redeemCode.coins,
      cardIds: cardIds,
      coinsLeft: updated.coins,
    );
  });

  Future<void> _requireConnection() async {
    if (!await connectivity.isOnline()) {
      throw const ShopException(serviceUnavailableCode);
    }
  }

  Map<String, dynamic> _readMap(String? raw) {
    if (raw == null) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } on Object {
      return {};
    }
  }
}

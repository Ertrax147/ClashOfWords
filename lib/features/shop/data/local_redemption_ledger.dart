import 'package:shared_preferences/shared_preferences.dart';

import '../domain/redemption_ledger.dart';

/// Guarda los canjes en la tablet con `shared_preferences`.
///
/// Las claves son las mismas que usaba la tienda antes de existir el
/// registro, para no perder los canjes ya hechos.
class LocalRedemptionLedger implements RedemptionLedger {
  /// Crea el registro.
  const LocalRedemptionLedger();

  String _redeemedKey(String username) => 'shop_redeemed_$username';
  String _countKey(String code) => 'shop_redemptions_$code';

  @override
  Future<int> countOf(String code) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_countKey(code)) ?? 0;
  }

  @override
  Future<bool> hasRedeemed({
    required String username,
    required String code,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final redeemed = prefs.getStringList(_redeemedKey(username)) ?? const [];
    return redeemed.contains(code);
  }

  @override
  Future<void> record({required String username, required String code}) async {
    final prefs = await SharedPreferences.getInstance();
    final redeemed = prefs.getStringList(_redeemedKey(username)) ?? const [];
    await prefs.setStringList(_redeemedKey(username), [...redeemed, code]);
    await prefs.setInt(
      _countKey(code),
      (prefs.getInt(_countKey(code)) ?? 0) + 1,
    );
  }
}

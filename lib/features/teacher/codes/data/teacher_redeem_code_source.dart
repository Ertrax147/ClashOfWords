import '../../../shop/domain/redeem_code.dart';
import '../../../shop/domain/redemption_ledger.dart';
import '../domain/reward_code_repository.dart';
import '../domain/reward_spec.dart';

/// Ofrece a la tienda los códigos que generó el profesor (RF-07, CU-12,
/// CU-15).
///
/// Traduce cada [RewardCode] al [RedeemCode] que entiende el canje: las
/// monedas o los sobres y cuántas cuentas pueden canjearlo.
class TeacherRedeemCodeSource implements RedeemCodeSource {
  /// Crea la fuente sobre los códigos de [rewards].
  const TeacherRedeemCodeSource(this.rewards);

  /// Códigos generados en el panel del profesor.
  final RewardCodeRepository rewards;

  @override
  Future<RedeemCode?> find(String code) async {
    final wanted = normalizeRedeemCode(code);
    for (final reward in await rewards.list()) {
      if (normalizeRedeemCode(reward.code) != wanted) continue;
      final spec = reward.spec;
      return RedeemCode(
        code: wanted,
        coins: spec.kind == RewardKind.coins ? spec.amount : 0,
        packs: spec.kind == RewardKind.envelope ? spec.amount : 0,
        maxRedemptions: spec.maxRedemptions,
      );
    }
    return null;
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shop/domain/redemption_ledger.dart';
import '../../shop/shop_providers.dart';
import 'codes_providers.dart';

/// Cuántas veces se ha canjeado cada código del profesor, por texto del
/// código (RF-07, CU-15). Se vuelve a leer al abrir el panel.
final rewardRedemptionCountsProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) async {
      final codes = await ref.watch(rewardCodesProvider.future);
      final ledger = ref.watch(redemptionLedgerProvider);
      return {
        for (final code in codes)
          code.code: await ledger.countOf(normalizeRedeemCode(code.code)),
      };
    });

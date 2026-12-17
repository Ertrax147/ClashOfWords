import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_config.dart';
import '../../shop/domain/redemption_ledger.dart';
import '../../shop/shop_providers.dart';
import 'codes_providers.dart';

/// Cuántas veces se ha canjeado cada código del profesor, por texto del
/// código (RF-07, CU-15). Se vuelve a leer al abrir el panel.
final rewardRedemptionCountsProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) async {
      final codes = await ref.watch(rewardCodesProvider.future);
      if (SupabaseConfig.isConfigured && codes.isNotEmpty) {
        try {
          final res = await Supabase.instance.client
              .from('canje')
              .select('codigo')
              .inFilter('codigo', [for (final c in codes) c.code]);
          final counts = <String, int>{};
          for (final row in (res as List)) {
            final codigo = row['codigo'] as String?;
            if (codigo != null) {
              counts[codigo] = (counts[codigo] ?? 0) + 1;
            }
          }
          return {for (final c in codes) c.code: counts[c.code] ?? 0};
        } on Object {
          // Si falla la lectura remota, cae al registro local.
        }
      }
      final ledger = ref.watch(redemptionLedgerProvider);
      return {
        for (final code in codes)
          code.code: await ledger.countOf(normalizeRedeemCode(code.code)),
      };
    });

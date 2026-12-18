import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/connectivity/connectivity_service.dart';
import '../../core/supabase/supabase_config.dart';
import '../auth/auth_providers.dart';
import '../auth/domain/app_user.dart';
import '../catalog/catalog_providers.dart';
import '../collection/collection_providers.dart';
import '../profile/profile_providers.dart';
import '../teacher/codes/codes_providers.dart';
import '../teacher/codes/data/teacher_redeem_code_source.dart';
import 'data/local_pack_generator.dart';
import 'data/local_redemption_ledger.dart';
import 'data/local_shop_repository.dart';
import 'data/supabase_shop_repository.dart';
import 'domain/redeem_code.dart';
import 'domain/redemption_ledger.dart';
import 'domain/shop_repository.dart';

/// Fuente de los códigos de canje que la tablet conoce: los que generó el
/// profesor en su panel y, solo en debug, unos de prueba (`COINS50`,
/// `PACK1`, `ONCE`). Los tests pueden reemplazarla.
final redeemCodeSourceProvider = Provider<RedeemCodeSource>(
  (ref) => CompositeRedeemCodeSource([
    TeacherRedeemCodeSource(ref.watch(rewardCodeRepositoryProvider)),
    if (kDebugMode) const DebugRedeemCodeSource(),
  ]),
);

/// Registro de los canjes hechos, para la tienda y para el panel del
/// profesor. Los tests pueden reemplazarlo.
final redemptionLedgerProvider = Provider<RedemptionLedger>(
  (ref) => const LocalRedemptionLedger(),
);

/// Generador al azar de los sobres. Los tests lo reemplazan por uno con
/// semilla.
final packRandomProvider = Provider<Random>((ref) => Random());

/// Tienda del estudiante con la sesión activa. Los tests pueden
/// reemplazarla.
final shopRepositoryProvider = FutureProvider<ShopRepository>((ref) async {
  final catalog = await ref.watch(catalogProvider.future);
  final collection = await ref.watch(collectionRepositoryProvider.future);
  final user = ref.watch(sessionProvider).value;
  final username = switch (user) {
    Student(:final username) => username,
    _ => '',
  };
  final local = LocalShopRepository(
    username: username,
    profiles: ref.watch(profileRepositoryProvider),
    collection: collection,
    generator: LocalPackGenerator(
      activeCards: catalog.activeCards,
      random: ref.watch(packRandomProvider),
    ),
    connectivity: ref.watch(connectivityServiceProvider),
    codes: ref.watch(redeemCodeSourceProvider),
    ledger: ref.watch(redemptionLedgerProvider),
  );
  if (SupabaseConfig.isConfigured) {
    return SupabaseShopRepository(localFallback: local);
  }
  return local;
});

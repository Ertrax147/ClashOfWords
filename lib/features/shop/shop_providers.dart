import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/connectivity/connectivity_service.dart';
import '../auth/auth_providers.dart';
import '../auth/domain/app_user.dart';
import '../catalog/catalog_providers.dart';
import '../collection/collection_providers.dart';
import '../profile/profile_providers.dart';
import 'data/local_pack_generator.dart';
import 'data/local_shop_repository.dart';
import 'domain/redeem_code.dart';
import 'domain/shop_repository.dart';

/// Fuente de los códigos de canje que la tablet conoce. En debug trae unos
/// códigos de prueba (`COINS50`, `PACK1`, `ONCE`); la etapa 7b los creará
/// desde el panel del profesor. Los tests pueden reemplazarla.
final redeemCodeSourceProvider = Provider<RedeemCodeSource>(
  (ref) => kDebugMode
      ? const DebugRedeemCodeSource()
      : const EmptyRedeemCodeSource(),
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
  return LocalShopRepository(
    username: username,
    profiles: ref.watch(profileRepositoryProvider),
    collection: collection,
    generator: LocalPackGenerator(
      activeCards: catalog.activeCards,
      random: ref.watch(packRandomProvider),
    ),
    connectivity: ref.watch(connectivityServiceProvider),
    codes: ref.watch(redeemCodeSourceProvider),
  );
});

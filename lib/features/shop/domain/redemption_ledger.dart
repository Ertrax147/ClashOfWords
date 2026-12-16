/// Registro de los canjes de códigos (CU-12, CU-15).
///
/// Hoy vive en la tablet; cuando exista Supabase lo reemplaza el servidor,
/// que será quien lleve la cuenta. La tienda lo usa para respetar los
/// límites y el panel del profesor para mostrar cuántas veces se canjeó
/// cada código.
abstract interface class RedemptionLedger {
  /// Cuántas veces se canjeó [code] (normalizado), sumando todas las cuentas.
  Future<int> countOf(String code);

  /// Si la cuenta [username] ya canjeó [code] (normalizado).
  Future<bool> hasRedeemed({required String username, required String code});

  /// Anota que [username] canjeó [code] (normalizado).
  Future<void> record({required String username, required String code});
}

/// Deja un código como lo escribe el estudiante: sin espacios y en
/// mayúsculas, para que "cow-abcd-ef23 " valga igual que "COW-ABCD-EF23".
String normalizeRedeemCode(String raw) =>
    raw.replaceAll(RegExp(r'\s+'), '').toUpperCase();

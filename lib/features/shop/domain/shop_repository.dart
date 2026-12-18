/// Código de [ShopException] cuando el saldo no alcanza para el sobre.
const insufficientCoinsCode = 'INSUFFICIENT_COINS';

/// Código de [ShopException] cuando la cuenta ya canjeó ese código.
const codeAlreadyRedeemedCode = 'CODE_ALREADY_REDEEMED';

/// Código de [ShopException] cuando el código llegó a su límite de canjes,
/// o cuando no existe (el contrato no distingue los dos casos).
const codeLimitReachedCode = 'CODE_LIMIT_REACHED';

/// Código de [ShopException] cuando la operación necesita conexión y no la
/// hay (RF-08).
const serviceUnavailableCode = 'SERVICE_UNAVAILABLE';

/// Error de la tienda, con un código estable para traducirlo en la
/// interfaz (ver el futuro contrato de la API en `CLAUDE.md`).
class ShopException implements Exception {
  /// Crea el error con su [code].
  const ShopException(this.code);

  /// Código del error, por ejemplo [insufficientCoinsCode].
  final String code;

  @override
  String toString() => 'ShopException($code)';
}

/// Cartas de un sobre comprado (CU-11).
class PackResult {
  /// Crea el resultado con los ids de las [cardIds] y el saldo restante.
  const PackResult({required this.cardIds, required this.coinsLeft});

  /// Ids de las cartas del sobre, en el orden en que salieron.
  final List<String> cardIds;

  /// Saldo de coins después de la compra.
  final int coinsLeft;
}

/// Recompensa de un código canjeado (CU-12).
class RedeemResult {
  /// Crea el resultado del canje.
  const RedeemResult({
    required this.coins,
    required this.cardIds,
    required this.coinsLeft,
  });

  /// Coins que otorgó el código.
  final int coins;

  /// Ids de las cartas de los sobres que otorgó el código, si dio alguno.
  final List<String> cardIds;

  /// Saldo de coins después del canje.
  final int coinsLeft;
}

/// Compra de sobres y canje de códigos (CU-11, CU-12).
abstract interface class ShopRepository {
  /// Precio de un sobre en coins.
  int get packPrice;

  /// Compra un sobre: descuenta [packPrice] y agrega sus cartas a la
  /// colección.
  ///
  /// Repetir la misma [idempotencyKey] no cobra otra vez: devuelve el mismo
  /// sobre. Lanza [ShopException] con [insufficientCoinsCode] si el saldo no
  /// alcanza, o con [serviceUnavailableCode] si no hay conexión.
  Future<PackResult> buyPack({required String idempotencyKey});

  /// Canjea [code] para la cuenta activa y entrega su recompensa.
  ///
  /// Lanza [ShopException] con [codeAlreadyRedeemedCode] si la cuenta ya lo
  /// canjeó, con [codeLimitReachedCode] si no existe o ya no tiene canjes
  /// disponibles, o con [serviceUnavailableCode] si no hay conexión.
  Future<RedeemResult> redeemCode(String code);
}

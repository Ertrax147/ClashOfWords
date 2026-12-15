import 'package:clash_of_words/features/shop/presentation/shop_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Falló en web: `1 << 32` se trunca a 32 bits en JavaScript y
  // `Random().nextInt(0)` lanza un RangeError, así que ninguna compra ni
  // canje llegaba al repositorio.
  test('the idempotency key can be made and is unique', () {
    final keys = {for (var i = 0; i < 1000; i++) newIdempotencyKey()};

    expect(keys, hasLength(1000));
  });
}

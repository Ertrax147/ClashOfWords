import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/generar_seed_catalogo.dart';

void main() {
  test('genera el seed SQL con las 422 cartas de assets/catalog/cards.json', () {
    final jsonSource = File('assets/catalog/cards.json').readAsStringSync();
    final sql = generarSeedSql(jsonSource);

    expect(sql, contains('-- Total de cartas: 422'));
    expect(sql, contains('INSERT INTO public.clase (nombre) VALUES'));
    expect(sql, contains('INSERT INTO public.carta ('));
    expect(sql, contains('INSERT INTO public.carta_clase (carta_id, clase_id)'));
    expect(sql, contains("'elder-angel'"));
  });
}

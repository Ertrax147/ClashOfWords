import 'dart:convert';
import 'dart:io';

/// Lee `assets/catalog/cards.json` y genera `supabase/seed.sql` con las 422
/// cartas, sus clases y la tabla intermedia `carta_clase`.
void main(List<String> args) {
  final inputPath = args.isNotEmpty ? args[0] : 'assets/catalog/cards.json';
  final outputPath = args.length > 1 ? args[1] : 'supabase/seed.sql';

  final raw = File(inputPath).readAsStringSync();
  final sql = generarSeedSql(raw);

  File(outputPath).writeAsStringSync(sql);
  stdout.writeln('Seed generado correctamente en $outputPath');
}

String generarSeedSql(String jsonSource) {
  final decoded = jsonDecode(jsonSource) as Map;
  final rawCards = decoded['cards'] as List;
  final cards = [for (final item in rawCards) Map<String, Object?>.from(item as Map)];

  final clasesUnicas = <String>{};
  for (final c in cards) {
    final singleClass = c['class'] as String?;
    if (singleClass != null && singleClass.trim().isNotEmpty) {
      clasesUnicas.add(singleClass.trim());
    }
    final multiClasses = (c['classes'] as List?) ?? const [];
    for (final cl in multiClasses) {
      final nombreClase = cl.toString().trim();
      if (nombreClase.isNotEmpty) clasesUnicas.add(nombreClase);
    }
  }

  final clasesOrdenadas = clasesUnicas.toList()..sort();
  final buf = StringBuffer()
    ..writeln('-- Archivo generado automaticamente por tool/generar_seed_catalogo.dart')
    ..writeln('-- Total de cartas: ${cards.length}')
    ..writeln('BEGIN;')
    ..writeln();

  if (clasesOrdenadas.isNotEmpty) {
    buf.writeln('INSERT INTO public.clase (nombre) VALUES');
    for (var i = 0; i < clasesOrdenadas.length; i++) {
      final sep = i == clasesOrdenadas.length - 1 ? '' : ',';
      buf.writeln('  (${_sqlText(clasesOrdenadas[i])})$sep');
    }
    buf
      ..writeln('ON CONFLICT (nombre) DO NOTHING;')
      ..writeln();
  }

  buf.writeln(
    'INSERT INTO public.carta ('
    'id, tipo, nombre, rareza, power, power_bonus, '
    'duracion, duracion_infinita, rareza_otorgada, '
    'duracion_otorgada, duracion_otorgada_infinita, '
    'habilidades, descripcion, traduccion_habilidad, '
    'imagen_url, audio_url, activa'
    ') VALUES',
  );

  final relacionesClase = <List<String>>[];

  for (var i = 0; i < cards.length; i++) {
    final c = cards[i];
    final id = c['id'] as String;
    final rawType = c['type'] as String;
    final tipo = rawType == 'initialEffect' ? 'initial_effect' : rawType;
    final nombre = c['name'] as String;
    final rareza =
        (c['rarity'] as String?) ?? (tipo == 'initial_effect' ? 'value' : 'common');
    final power = c['power'] as int?;
    final powerBonus = c['powerBonus'] as int?;

    final dur = _parseDuration(c['duration']);
    final rarezaOtorgada = c['grantedRarity'] as String?;
    final durOtorgada = _parseDuration(c['grantedDuration']);

    final abilities = (c['abilities'] as List?) ?? const [];
    final forbiddenRarities = (c['forbiddenRarities'] as List?) ?? const [];
    final habilidadesPayload = forbiddenRarities.isEmpty
        ? abilities
        : [
            ...abilities,
            {'type': 'forbiddenRarities', 'rarities': forbiddenRarities},
          ];

    final descripcion = c['description'] as String?;
    final traduccion = c['translation'] as String?;
    final imagenUrl = (c['imageUrl'] as String?) ?? 'assets/cards/$id.jpg';
    final audioUrl = c['audioUrl'] as String?;
    final activa = (c['active'] as bool?) ?? true;

    final sep = i == cards.length - 1 ? '' : ',';
    buf.writeln(
      '  ('
      '${_sqlText(id)}, '
      '${_sqlText(tipo)}::public.tipo_carta, '
      '${_sqlText(nombre)}, '
      '${_sqlText(rareza)}::public.rareza_carta, '
      '${_sqlInt(power)}, '
      '${_sqlInt(powerBonus)}, '
      '${_sqlInt(dur.$1)}, '
      '${dur.$2}, '
      '${rarezaOtorgada == null ? 'NULL' : '${_sqlText(rarezaOtorgada)}::public.rareza_carta'}, '
      '${_sqlInt(durOtorgada.$1)}, '
      '${durOtorgada.$2}, '
      '${_sqlText(jsonEncode(habilidadesPayload))}::jsonb, '
      '${_sqlText(descripcion)}, '
      '${_sqlText(traduccion)}, '
      '${_sqlText(imagenUrl)}, '
      '${_sqlText(audioUrl)}, '
      '$activa'
      ')$sep',
    );

    final singleClass = c['class'] as String?;
    if (singleClass != null && singleClass.trim().isNotEmpty) {
      relacionesClase.add([id, singleClass.trim()]);
    }
    final multiClasses = (c['classes'] as List?) ?? const [];
    for (final cl in multiClasses) {
      final nombreClase = cl.toString().trim();
      if (nombreClase.isNotEmpty) {
        relacionesClase.add([id, nombreClase]);
      }
    }
  }

  buf
    ..writeln('ON CONFLICT (id) DO NOTHING;')
    ..writeln();

  if (relacionesClase.isNotEmpty) {
    buf.writeln('INSERT INTO public.carta_clase (carta_id, clase_id)');
    buf.writeln('SELECT v.carta_id, cl.id');
    buf.writeln('FROM (VALUES');
    for (var i = 0; i < relacionesClase.length; i++) {
      final par = relacionesClase[i];
      final sep = i == relacionesClase.length - 1 ? '' : ',';
      buf.writeln('  (${_sqlText(par[0])}, ${_sqlText(par[1])})$sep');
    }
    buf
      ..writeln(') AS v(carta_id, clase_nombre)')
      ..writeln('JOIN public.clase cl ON cl.nombre = v.clase_nombre')
      ..writeln('ON CONFLICT (carta_id, clase_id) DO NOTHING;')
      ..writeln();
  }

  buf.writeln('COMMIT;');
  return buf.toString();
}

(int?, bool) _parseDuration(Object? raw) {
  if (raw == null) return (null, false);
  if (raw == 'infinite') return (null, true);
  if (raw is int) return (raw, false);
  throw FormatException('Duracion invalida: $raw');
}

String _sqlText(String? value) {
  if (value == null) return 'NULL';
  final escaped = value.replaceAll("'", "''");
  return "'$escaped'";
}

String _sqlInt(int? value) => value?.toString() ?? 'NULL';

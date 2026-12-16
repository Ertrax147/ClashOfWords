import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/reward_code.dart';
import '../domain/reward_code_repository.dart';
import '../domain/reward_spec.dart';

/// Guarda los códigos de recompensa en la tablet (RF-07, CU-15, RNF-05).
///
/// Sustituye a la API de recompensas mientras no exista el backend. Cada
/// código se genera con caracteres legibles y se comprueba contra los ya
/// guardados para que sea único. La tienda del estudiante (CU-12) leerá estos
/// mismos registros para canjearlos.
class LocalRewardCodeRepository implements RewardCodeRepository {
  /// Crea el repositorio.
  ///
  /// [write] reemplaza la escritura en `SharedPreferences` y [random] la
  /// fuente de aleatoriedad; ambos existen para que los tests simulen fallos
  /// y repitan secuencias. En producción se omiten.
  LocalRewardCodeRepository({
    Future<bool> Function(String key, String value)? write,
    Random? random,
  }) : _write = write ?? _writeToPrefs,
       _random = random ?? Random.secure();

  final Future<bool> Function(String key, String value) _write;
  final Random _random;

  static const _codesKey = 'reward_codes';

  // Sin caracteres ambiguos (0/O, 1/I) para que el código se pueda dictar.
  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  // El reloj de la tablet puede tener menos resolución que un microsegundo:
  // el contador evita repetir el id de dos códigos creados seguidos.
  static int _idSequence = 0;

  static Future<bool> _writeToPrefs(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.setString(key, value);
  }

  @override
  Future<RewardCode> create(RewardSpec spec) async {
    if (spec.amount <= 0 || spec.maxRedemptions <= 0) {
      throw const RewardCodeException(validationErrorCode);
    }
    final prefs = await SharedPreferences.getInstance();
    final codes = _loadCodes(prefs);
    final created = RewardCode(
      id: _newId(),
      code: _newCode({for (final code in codes) code.code}),
      spec: spec,
      createdAt: DateTime.now(),
    );
    if (!await _saveCodes([...codes, created])) {
      throw const RewardCodeException(storageErrorCode);
    }
    return created;
  }

  @override
  Future<List<RewardCode>> list() async {
    final prefs = await SharedPreferences.getInstance();
    return _loadCodes(prefs);
  }

  /// Genera `COW-XXXX-XXXX` sin repetir ninguno de [taken].
  String _newCode(Set<String> taken) {
    while (true) {
      final buffer = StringBuffer('COW-');
      for (var index = 0; index < 8; index++) {
        if (index == 4) buffer.write('-');
        buffer.write(_alphabet[_random.nextInt(_alphabet.length)]);
      }
      final code = buffer.toString();
      if (!taken.contains(code)) return code;
    }
  }

  List<RewardCode> _loadCodes(SharedPreferences prefs) {
    final raw = prefs.getString(_codesKey);
    if (raw == null) return [];
    try {
      final json = jsonDecode(raw) as List<dynamic>;
      return [
        for (final value in json) _codeFromJson(value as Map<String, dynamic>),
      ];
    } on Object {
      // Datos dañados: se empieza sin códigos en vez de romper el panel.
      return [];
    }
  }

  Future<bool> _saveCodes(List<RewardCode> codes) => _write(
    _codesKey,
    jsonEncode([for (final code in codes) _codeToJson(code)]),
  );

  Map<String, dynamic> _codeToJson(RewardCode code) => {
    'id': code.id,
    'code': code.code,
    'kind': code.spec.kind.name,
    'amount': code.spec.amount,
    'maxRedemptions': code.spec.maxRedemptions,
    'createdAt': code.createdAt.toIso8601String(),
  };

  RewardCode _codeFromJson(Map<String, dynamic> json) => RewardCode(
    id: json['id'] as String,
    code: json['code'] as String,
    spec: RewardSpec(
      kind: RewardKind.values.byName(json['kind'] as String),
      amount: json['amount'] as int,
      maxRedemptions: json['maxRedemptions'] as int,
    ),
    createdAt: DateTime.parse(json['createdAt'] as String),
  );

  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_idSequence++}';
}

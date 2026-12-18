import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/supabase/api_error.dart';
import '../domain/reward_code.dart';
import '../domain/reward_code_repository.dart';
import '../domain/reward_spec.dart';

/// Función que invoca una Edge Function de Supabase para códigos de recompensa.
typedef CodesFunctionInvoker = Future<Map<String, dynamic>> Function(
  String functionName,
  Map<String, dynamic> body,
);

/// Función que lista los códigos del profesor desde Supabase.
typedef CodesListFetcher = Future<List<Map<String, dynamic>>> Function();

/// Códigos de recompensa del profesor conectados a `generar-codigo` y `public.codigo_canje`.
class SupabaseRewardCodeRepository implements RewardCodeRepository {
  /// Crea el repositorio remoto de códigos.
  SupabaseRewardCodeRepository({
    required RewardCodeRepository localFallback,
    CodesFunctionInvoker? invokeFunction,
    CodesListFetcher? fetchList,
    SupabaseClient? client,
  }) : _localFallback = localFallback,
       _invokeFunction = invokeFunction,
       _fetchList = fetchList,
       _client = client;

  final RewardCodeRepository _localFallback;
  final CodesFunctionInvoker? _invokeFunction;
  final CodesListFetcher? _fetchList;
  final SupabaseClient? _client;

  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  RewardCode _fromRow(Map<String, dynamic> row) {
    final codigo = row['codigo'] as String;
    final tipo = row['tipo'] as String;
    final isCoins = tipo == 'coins';
    return RewardCode(
      id: codigo,
      code: codigo,
      spec: RewardSpec(
        kind: isCoins ? RewardKind.coins : RewardKind.envelope,
        amount: isCoins ? ((row['cantidad_coins'] as num?)?.toInt() ?? 0) : 1,
        maxRedemptions: (row['max_canjes'] as num?)?.toInt() ?? 1,
      ),
      createdAt: DateTime.tryParse(row['creado_en'] as String? ?? '') ?? DateTime.now(),
    );
  }

  @override
  Future<RewardCode> create(RewardSpec spec) async {
    if (spec.amount <= 0 || spec.maxRedemptions <= 0) {
      throw const RewardCodeException(validationErrorCode);
    }

    final body = <String, dynamic>{
      'tipo': spec.kind == RewardKind.coins ? 'coins' : 'sobre',
      'max_canjes': spec.maxRedemptions,
      if (spec.kind == RewardKind.coins) 'cantidad_coins': spec.amount,
    };

    try {
      final custom = _invokeFunction;
      final Map<String, dynamic> data;
      if (custom != null) {
        data = await custom('generar-codigo', body);
      } else {
        final response = await _supabase.functions.invoke('generar-codigo', body: body);
        final raw = response.data;
        data = raw is Map<String, dynamic>
            ? raw
            : (raw is Map ? Map<String, dynamic>.from(raw) : const {});
      }

      final row = data['codigo'];
      if (row is Map<String, dynamic>) {
        return _fromRow(row);
      }
      if (row is Map) {
        return _fromRow(Map<String, dynamic>.from(row));
      }
      throw const RewardCodeException(storageErrorCode);
    } on FunctionException catch (e) {
      final apiError = ApiError.fromBody(e.details, statusCode: e.status);
      if (apiError.codigo == validationErrorCode) {
        throw const RewardCodeException(validationErrorCode);
      }
      throw const RewardCodeException(storageErrorCode);
    } on RewardCodeException {
      rethrow;
    } on Object {
      return _localFallback.create(spec);
    }
  }

  @override
  Future<List<RewardCode>> list() async {
    try {
      final custom = _fetchList;
      final List<Map<String, dynamic>> rows;
      if (custom != null) {
        rows = await custom();
      } else {
        final res = await _supabase
            .from('codigo_canje')
            .select('codigo, tipo, cantidad_coins, max_canjes, creado_en')
            .order('creado_en', ascending: true);
        rows = List<Map<String, dynamic>>.from(res as List);
      }
      return rows.map(_fromRow).toList();
    } on Object {
      return _localFallback.list();
    }
  }
}

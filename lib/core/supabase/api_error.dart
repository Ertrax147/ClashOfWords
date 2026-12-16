import 'dart:convert';

/// Error estructurado devuelto por las Edge Functions y la API de Clash of Words.
class ApiError implements Exception {
  const ApiError({
    required this.codigo,
    required this.mensaje,
    this.statusCode,
    this.detalles = const {},
  });

  final String codigo;
  final String mensaje;
  final int? statusCode;
  final Map<String, dynamic> detalles;

  /// Construye un [ApiError] desde un payload JSON o texto crudo.
  factory ApiError.fromBody(Object? body, {int? statusCode}) {
    final map = _asMap(body);
    final errorObj = map?['error'];
    if (errorObj is Map<String, dynamic>) {
      return ApiError(
        codigo: (errorObj['codigo'] as String?) ?? _defaultCode(statusCode),
        mensaje:
            (errorObj['mensaje'] as String?) ?? 'Error inesperado del servidor.',
        statusCode: statusCode,
        detalles: errorObj['detalles'] is Map<String, dynamic>
            ? Map<String, dynamic>.from(errorObj['detalles'] as Map)
            : const {},
      );
    }
    return ApiError(
      codigo: _defaultCode(statusCode),
      mensaje: body?.toString().isNotEmpty == true
          ? body.toString()
          : 'Error inesperado del servidor.',
      statusCode: statusCode,
    );
  }

  static Map<String, dynamic>? _asMap(Object? body) {
    if (body is Map<String, dynamic>) return body;
    if (body is Map) return Map<String, dynamic>.from(body);
    if (body is String && body.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  static String _defaultCode(int? statusCode) => switch (statusCode) {
    400 => 'VALIDATION_ERROR',
    401 => 'UNAUTHENTICATED',
    403 => 'FORBIDDEN',
    404 => 'NOT_FOUND',
    409 => 'CONFLICT',
    413 => 'PAYLOAD_TOO_LARGE',
    422 => 'UNPROCESSABLE_ENTITY',
    429 => 'TOO_MANY_ATTEMPTS',
    503 => 'SERVICE_UNAVAILABLE',
    _ => 'INTERNAL_ERROR',
  };

  @override
  String toString() => 'ApiError($codigo: $mensaje)';
}

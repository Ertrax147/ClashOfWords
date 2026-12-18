/// De dónde salieron las cartas registradas en el historial.
enum AcquisitionSource {
  /// Compradas en un sobre de la tienda.
  pack,

  /// Obtenidas al canjear un código del profesor.
  code,
}

/// Registro de una compra de sobre o un canje de código realizado por el
/// estudiante. Sirve tanto para History -> Cards obtained como para el
/// detalle del alumno en el panel del profesor.
class CardAcquisitionRecord {
  const CardAcquisitionRecord({
    required this.id,
    required this.source,
    required this.cardIds,
    required this.obtainedAt,
    this.coinsSpent = 0,
    this.coinsGained = 0,
    this.code,
  });

  final String id;
  final AcquisitionSource source;
  final List<String> cardIds;
  final DateTime obtainedAt;
  final int coinsSpent;
  final int coinsGained;
  final String? code;

  Map<String, dynamic> toJson() => {
    'id': id,
    'source': source.name,
    'cardIds': cardIds,
    'obtainedAt': obtainedAt.toIso8601String(),
    'coinsSpent': coinsSpent,
    'coinsGained': coinsGained,
    if (code != null) 'code': code,
  };

  factory CardAcquisitionRecord.fromJson(Map<String, dynamic> json) {
    return CardAcquisitionRecord(
      id: json['id'] as String? ?? '',
      source: AcquisitionSource.values.firstWhere(
        (s) => s.name == json['source'],
        orElse: () => AcquisitionSource.pack,
      ),
      cardIds: (json['cardIds'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      obtainedAt: DateTime.tryParse(json['obtainedAt'] as String? ?? '') ??
          DateTime.now(),
      coinsSpent: json['coinsSpent'] as int? ?? 0,
      coinsGained: json['coinsGained'] as int? ?? 0,
      code: json['code'] as String?,
    );
  }
}

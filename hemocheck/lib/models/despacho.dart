/// Representa un despacho confirmado de una o más unidades de sangre hacia un
/// hospital en atención a una solicitud registrada (RF-26, RNF-07).
///
/// Cada unidad incluida en [codigosBolsas] se despacha como máximo una vez y
/// queda registrada en la bitácora junto con el gestor y la fecha/hora exacta.
class Despacho {
  /// Crea una instancia inmutable de [Despacho].
  const Despacho({
    required this.id,
    required this.solicitudId,
    required this.gestorId,
    required this.fechaHora,
    required this.codigosBolsas,
  });

  /// Identificador único del despacho confirmado.
  final String id;

  /// Identificador de la [SolicitudHospital] que atiende este despacho.
  final String solicitudId;

  /// Identificador del Gestor de Inventario que confirmó el despacho (RNF-07).
  final String gestorId;

  /// Fecha y hora exacta en que se confirmó el despacho.
  final DateTime fechaHora;

  /// Listado de códigos de bolsa de las unidades despachadas.
  final List<String> codigosBolsas;

  /// Crea una instancia de [Despacho] a partir de un mapa decodificado desde JSON.
  ///
  /// Espera [fechaHora] en formato ISO-8601 y `codigosBolsas` como lista de cadenas.
  factory Despacho.fromJson(Map<String, dynamic> json) {
    return Despacho(
      id: json['id'] as String,
      solicitudId: json['solicitudId'] as String,
      gestorId: json['gestorId'] as String,
      fechaHora: DateTime.parse(json['fechaHora'] as String),
      codigosBolsas: List<String>.from(json['codigosBolsas'] as List),
    );
  }

  /// Convierte esta instancia de [Despacho] en un mapa compatible con JSON.
  ///
  /// Serializa [fechaHora] en formato estándar ISO-8601.
  Map<String, dynamic> toJson() => {
    'id': id,
    'solicitudId': solicitudId,
    'gestorId': gestorId,
    'fechaHora': fechaHora.toIso8601String(),
    'codigosBolsas': codigosBolsas,
  };
}
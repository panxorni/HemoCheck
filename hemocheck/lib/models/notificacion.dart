/// Tipos de notificación del sistema (RF-05, RF-10, RF-27).
enum TipoNotificacion {
  /// Confirmación de una reserva de cita (RF-10).
  confirmacion,

  /// Recordatorio 24 horas antes de la cita (RF-05).
  recordatorio,

  /// Alerta de unidades de sangre próximas a vencer (RF-27).
  alertaVencimiento,
}

/// Notificación dirigida a un usuario (donante o gestor de inventario).
class Notificacion {
  /// Crea una notificación inmutable.
  const Notificacion({
    required this.id,
    required this.usuarioId,
    required this.tipo,
    required this.fechaEnvio,
    required this.mensaje,
    this.citaId,
    this.codigosUnidades = const [],
  });

  /// Identificador único de la notificación.
  final String id;

  /// Usuario destinatario (uid del donante o del gestor).
  final String usuarioId;

  /// Tipo de notificación.
  final TipoNotificacion tipo;

  /// Fecha y hora en que se generó o envió.
  final DateTime fechaEnvio;

  /// Texto que se muestra al usuario.
  final String mensaje;

  /// Cita asociada (confirmación y recordatorio); nula en las alertas.
  final String? citaId;

  /// Códigos de bolsa involucrados (alertas de vencimiento); vacía en el resto.
  final List<String> codigosUnidades;

  /// Crea una [Notificacion] a partir de un mapa decodificado desde JSON.
  factory Notificacion.fromJson(Map<String, dynamic> json) {
    return Notificacion(
      id: json['id'] as String,
      usuarioId: json['usuarioId'] as String,
      tipo: TipoNotificacion.values.byName(json['tipo'] as String),
      fechaEnvio: DateTime.parse(json['fechaEnvio'] as String),
      mensaje: json['mensaje'] as String,
      citaId: json['citaId'] as String?,
      codigosUnidades: (json['codigosUnidades'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }

  /// Convierte la notificación a un mapa compatible con JSON y Firestore.
  Map<String, dynamic> toJson() => {
        'id': id,
        'usuarioId': usuarioId,
        'tipo': tipo.name,
        'fechaEnvio': fechaEnvio.toIso8601String(),
        'mensaje': mensaje,
        'citaId': citaId,
        'codigosUnidades': codigosUnidades,
      };
}
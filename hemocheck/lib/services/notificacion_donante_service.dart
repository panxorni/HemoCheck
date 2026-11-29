import 'package:hemocheck/models/notificacion.dart';

/// Genera las notificaciones del donante: confirmación de reserva (RF-10) y
/// recordatorio 24 horas antes de la cita (RF-05, RNF-09).
///
/// Es lógica pura, sin Firestore, para poder probarla fácilmente. Quien la
/// use es responsable de guardar o mostrar la [Notificacion] que devuelve.
class NotificacionDonanteService {
  /// Minutos que hay en 24 horas.
  static const int minutos24h = 24 * 60;

  /// Tolerancia del recordatorio: ±15 minutos (RNF-09).
  static const int toleranciaMinutos = 15;

  /// Plazo máximo para enviar la confirmación tras reservar: 2 minutos (RF-10).
  static const int minutosMaximosConfirmacion = 2;

  /// Arma el [DateTime] de inicio de un bloque a partir de su `fecha`
  /// (AAAA-MM-DD) y su `horaInicio` (HH:mm). Devuelve null si no se puede leer.
  static DateTime? inicioDeBloque(String fecha, String horaInicio) {
    return DateTime.tryParse('${fecha}T$horaInicio:00');
  }

  /// Crea la confirmación de una reserva, indicando sede, fecha y hora (RF-10).
  Notificacion crearConfirmacionReserva({
    required String usuarioId,
    required String codigoReserva,
    required String nombreSede,
    required String fecha,
    required String horaInicio,
    required String horaFin,
    String? citaId,
    DateTime? ahora,
  }) {
    return Notificacion(
      id: 'NOT-CONF-$codigoReserva',
      usuarioId: usuarioId,
      citaId: citaId,
      tipo: TipoNotificacion.confirmacion,
      fechaEnvio: ahora ?? DateTime.now(),
      mensaje: 'Reserva confirmada ($codigoReserva): $nombreSede el $fecha '
          'de $horaInicio a $horaFin.',
    );
  }

  /// Indica si la confirmación se generó dentro de los 2 minutos siguientes
  /// a la reserva (RF-10).
  bool confirmacionEnPlazo(DateTime fechaReserva, DateTime fechaEnvio) {
    return fechaEnvio.difference(fechaReserva).inMinutes <=
        minutosMaximosConfirmacion;
  }

  /// Indica si corresponde enviar el recordatorio: faltan entre 23 h 45 min y
  /// 24 h 15 min para el inicio de la cita (RF-05, RNF-09).
  bool correspondeEnviarRecordatorio(DateTime inicioBloque, {DateTime? ahora}) {
    final diffMin = inicioBloque.difference(ahora ?? DateTime.now()).inMinutes;
    return diffMin >= (minutos24h - toleranciaMinutos) &&
        diffMin <= (minutos24h + toleranciaMinutos);
  }

  /// Crea el recordatorio con las tres recomendaciones previas obligatorias:
  /// dormir al menos 5 horas, comer en las últimas 5 horas y traer la cédula
  /// de identidad (RF-05).
  Notificacion crearRecordatorio24h({
    required String usuarioId,
    required String codigoReserva,
    required String nombreSede,
    required String horaInicio,
    String? citaId,
    DateTime? ahora,
  }) {
    return Notificacion(
      id: 'NOT-REC-$codigoReserva',
      usuarioId: usuarioId,
      citaId: citaId,
      tipo: TipoNotificacion.recordatorio,
      fechaEnvio: ahora ?? DateTime.now(),
      mensaje: 'Recordatorio: tienes cita mañana en $nombreSede ($horaInicio). '
          'Recuerda dormir al menos 5 horas, haber comido en las últimas '
          '5 horas y traer tu cédula de identidad.',
    );
  }
}
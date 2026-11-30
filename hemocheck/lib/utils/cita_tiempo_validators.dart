/// Regla de anticipación para cancelar o reagendar una cita (RF-06, RF-08).
class CitaTiempoValidators {
  /// Anticipación mínima: 4 horas.
  static const int minutosAnticipacionMinima = 240;

  /// Arma el [DateTime] de inicio de un bloque a partir de su `fecha`
  /// (AAAA-MM-DD) y su `horaInicio` (HH:mm). Devuelve null si no se puede leer.
  static DateTime? inicioDeBloque(String? fecha, String? horaInicio) {
    if (fecha == null || horaInicio == null) return null;
    return DateTime.tryParse('${fecha}T$horaInicio:00');
  }

  /// Indica si todavía se puede modificar la cita: faltan 4 horas o más
  /// para el inicio del bloque.
  static bool puedeModificar(DateTime inicioBloque, {DateTime? ahora}) {
    final ref = ahora ?? DateTime.now();
    return inicioBloque.difference(ref).inMinutes >= minutosAnticipacionMinima;
  }

  /// Devuelve el mensaje de error si ya pasó el plazo, o null si se puede.
  static String? validarVentanaModificacion(
    DateTime inicioBloque, {
    DateTime? ahora,
  }) {
    if (!puedeModificar(inicioBloque, ahora: ahora)) {
      return 'Solo puedes cancelar o reagendar hasta 4 horas antes de tu cita.';
    }
    return null;
  }
}
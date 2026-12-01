import 'package:hemocheck/models/despacho.dart';
import 'package:hemocheck/models/solicitud_hospital.dart';
import 'package:hemocheck/models/unidad_sangre.dart';
import 'package:hemocheck/services/inventario_service.dart';

/// Excepción de negocio lanzada cuando falla una validación o regla de despacho.
class DespachoException implements Exception {
  final String mensaje;
  DespachoException(this.mensaje);

  @override
  String toString() => mensaje;
}

/// Encapsula el resultado completo de un despacho confirmado .
class ResultadoDespacho {
  const ResultadoDespacho(
      this.despacho,
      this.solicitudActualizada,
      this.unidadesActualizadas,
      this.bitacora,
      );

  final Despacho despacho;
  final SolicitudHospital solicitudActualizada;
  final List<UnidadSangre> unidadesActualizadas;
  final Map<String, dynamic> bitacora;
}

class DespachoService {
  const DespachoService({
    InventarioService inventarioService = const InventarioService(),
  }) : _inventarioService = inventarioService;

  final InventarioService _inventarioService;

  /// Reutiliza la validación de rol de [InventarioService] y traduce
  /// la excepción a [DespachoException].
  void _validarRolGestor(String rolUsuario) {
    try {
      _inventarioService.validarRolGestor(rolUsuario);
    } on InventarioException catch (e) {
      throw DespachoException(e.mensaje);
    }
  }

  /// Propone unidades disponibles de todas las sedes ordenadas por criterio
  /// FEFO (First Expired, First Out) hasta cubrir [SolicitudHospital.cantidadPendiente].
  List<UnidadSangre> proponerUnidadesParaSolicitud({
    required String rolUsuario,
    required SolicitudHospital solicitud,
    required List<UnidadSangre> unidades,
    DateTime? hoy,
  }) {
    _validarRolGestor(rolUsuario);

    if (solicitud.cantidadPendiente <= 0) {
      return const [];
    }

    final candidatas = unidades
        .where(
          (u) =>
      u.tipoSangre == solicitud.tipoSangre &&
          u.estaDisponible(hoy: hoy),
    )
        .toList()
      ..sort(
            (a, b) => a.fechaVencimiento.compareTo(b.fechaVencimiento),
      );

    return candidatas.take(solicitud.cantidadPendiente).toList();
  }

  /// Confirma el despacho de las [unidades] seleccionadas, actualizando su estado
  /// a [EstadoUnidad.despachada], avanzando el estado de [solicitud] y generando
  /// el registro de trazabilidad en bitácora .
  ResultadoDespacho confirmarDespacho({
    required String rolUsuario,
    required String usuarioId,
    required SolicitudHospital solicitud,
    required List<UnidadSangre> unidades,
    DateTime? fechaHora,
  }) {
    _validarRolGestor(rolUsuario);

    if (unidades.isEmpty) {
      throw DespachoException(
        'Debe seleccionar al menos una unidad para confirmar el despacho.',
      );
    }

    final momentoDespacho = fechaHora ?? DateTime.now();

    for (final unidad in unidades) {
      if (!unidad.estaDisponible(hoy: momentoDespacho)) {
        throw DespachoException(
          'La unidad ${unidad.codigoBolsa} no está disponible o se encuentra vencida.',
        );
      }
      if (unidad.tipoSangre != solicitud.tipoSangre) {
        throw DespachoException(
          'La unidad ${unidad.codigoBolsa} no coincide con el tipo de sangre solicitado.',
        );
      }
    }

    final unidadesActualizadas = unidades
        .map((u) => u.copiarConEstado(EstadoUnidad.despachada))
        .toList();

    final solicitudActualizada =
    solicitud.copiarConAvance(unidadesActualizadas.length);

    final codigosBolsas =
    unidadesActualizadas.map((u) => u.codigoBolsa).toList();

    final despacho = Despacho(
      id: 'DESP-${momentoDespacho.millisecondsSinceEpoch}',
      solicitudId: solicitud.id,
      gestorId: usuarioId,
      fechaHora: momentoDespacho,
      codigosBolsas: codigosBolsas,
    );

    final bitacora = <String, dynamic>{
      'usuarioId': usuarioId,
      'accion': 'DESPACHAR_UNIDADES',
      'fechaHora': momentoDespacho.toIso8601String(),
      'codigosBolsas': codigosBolsas,
    };

    return ResultadoDespacho(
      despacho,
      solicitudActualizada,
      unidadesActualizadas,
      bitacora,
    );
  }
}
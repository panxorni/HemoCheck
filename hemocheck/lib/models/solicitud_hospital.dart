import 'package:hemocheck/models/evaluacion.dart';

/// Estados posibles del ciclo de atención de una solicitud hospitalaria.
///
/// Toda solicitud se registra inicialmente como [pendiente] y evoluciona a
/// [atendidaParcial] o [atendida] conforme se confirman despachos asociados

enum EstadoSolicitud {
  /// Solicitud registrada sin unidades despachadas aún.
  pendiente,

  /// Solicitud cubierta parcialmente mediante uno o más despachos.
  atendidaParcial,

  /// Solicitud cuya cantidad requerida ha sido cubierta en su totalidad.
  atendida,
}

/// Representa un centro hospitalario externo que solicita unidades de sangre
/// al banco (RF-24).
///
/// El hospital actúa como actor externo al sistema; sus solicitudes son
/// registradas por un Gestor de Inventario.
class Hospital {
  /// Crea una instancia inmutable de [Hospital].
  const Hospital({
    required this.id,
    required this.nombre,
    required this.direccion,
    required this.telefono,
  });

  /// Identificador único del hospital en el sistema.
  final String id;

  /// Nombre oficial del centro hospitalario.
  final String nombre;

  /// Dirección física donde se ubica el hospital.
  final String direccion;

  /// Teléfono de contacto institucional del hospital.
  final String telefono;

  /// Crea una instancia de [Hospital] a partir de un mapa decodificado desde JSON.
  factory Hospital.fromJson(Map<String, dynamic> json) {
    return Hospital(
      id: json['id'] as String,
      nombre: json['nombre'] as String,
      direccion: json['direccion'] as String,
      telefono: json['telefono'] as String,
    );
  }

  /// Convierte esta instancia de [Hospital] en un mapa compatible con JSON.
  Map<String, dynamic> toJson() => {
    'id': id,
    'nombre': nombre,
    'direccion': direccion,
    'telefono': telefono,
  };
}

/// Representa una solicitud de unidades de sangre emitida por un [Hospital]
/// y registrada por un Gestor de Inventario (RF-24, RF-25, CU-22).
class SolicitudHospital {
  /// Crea una instancia inmutable de [SolicitudHospital].
  ///
  /// Por defecto, [cantidadDespachada] inicia en `0` y [estado] en
  /// [EstadoSolicitud.pendiente].
  const SolicitudHospital({
    required this.id,
    required this.hospitalId,
    required this.gestorId,
    required this.fecha,
    required this.tipoSangre,
    required this.cantidadRequerida,
    this.cantidadDespachada = 0,
    this.estado = EstadoSolicitud.pendiente,
  });

  /// Identificador único de la solicitud hospitalaria.
  final String id;

  /// Identificador del [Hospital] solicitante.
  final String hospitalId;

  /// Identificador del Gestor de Inventario que registró la solicitud.
  final String gestorId;

  /// Fecha y hora de registro de la solicitud.
  final DateTime fecha;

  /// Grupo sanguíneo y factor Rh requerido por el hospital.
  final TipoSangre tipoSangre;

  /// Cantidad total de unidades de sangre solicitadas (entero mayor a 0).
  final int cantidadRequerida;

  /// Cantidad acumulada de unidades ya despachadas para esta solicitud.
  final int cantidadDespachada;

  /// Estado actual de cobertura de la solicitud.
  final EstadoSolicitud estado;

  /// Cantidad de unidades que aún faltan por despachar para completar la solicitud.
  int get cantidadPendiente {
    final restante = cantidadRequerida - cantidadDespachada;
    return restante > 0 ? restante : 0;
  }

  /// Retorna una nueva instancia de [SolicitudHospital] sumando [nuevasUnidades]
  /// a [cantidadDespachada] y recalculando automáticamente [estado] (RF-26).
  ///
  /// - Si el total acumulado alcanza o supera [cantidadRequerida], asigna
  ///   [EstadoSolicitud.atendida].
  /// - Si el total es mayor a `0` pero menor a [cantidadRequerida], asigna
  ///   [EstadoSolicitud.atendidaParcial].
  /// - En caso contrario, mantiene [EstadoSolicitud.pendiente].
  SolicitudHospital copiarConAvance(int nuevasUnidades) {
    final total = cantidadDespachada + nuevasUnidades;
    final nuevoEstado = total >= cantidadRequerida
        ? EstadoSolicitud.atendida
        : (total > 0
              ? EstadoSolicitud.atendidaParcial
              : EstadoSolicitud.pendiente);

    return SolicitudHospital(
      id: id,
      hospitalId: hospitalId,
      gestorId: gestorId,
      fecha: fecha,
      tipoSangre: tipoSangre,
      cantidadRequerida: cantidadRequerida,
      cantidadDespachada: total,
      estado: nuevoEstado,
    );
  }

  /// Crea una instancia de [SolicitudHospital] a partir de un mapa JSON.
  ///
  /// Espera [fecha] en formato ISO-8601 y los nombres literales de [TipoSangre]
  /// y [EstadoSolicitud].
  factory SolicitudHospital.fromJson(Map<String, dynamic> json) {
    return SolicitudHospital(
      id: json['id'] as String,
      hospitalId: json['hospitalId'] as String,
      gestorId: json['gestorId'] as String,
      fecha: DateTime.parse(json['fecha'] as String),
      tipoSangre: TipoSangre.values.byName(json['tipoSangre'] as String),
      cantidadRequerida: json['cantidadRequerida'] as int,
      cantidadDespachada: json['cantidadDespachada'] as int? ?? 0,
      estado: EstadoSolicitud.values.byName(json['estado'] as String),
    );
  }

  /// Convierte esta instancia de [SolicitudHospital] en un mapa compatible con JSON.
  ///
  /// Serializa [fecha] en formato ISO-8601 y las enumeraciones mediante `.name`.
  Map<String, dynamic> toJson() => {
    'id': id,
    'hospitalId': hospitalId,
    'gestorId': gestorId,
    'fecha': fecha.toIso8601String(),
    'tipoSangre': tipoSangre.name,
    'cantidadRequerida': cantidadRequerida,
    'cantidadDespachada': cantidadDespachada,
    'estado': estado.name,
  };
}
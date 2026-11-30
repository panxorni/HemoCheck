import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hemocheck/models/cita.dart';
import 'package:hemocheck/utils/cita_tiempo_validators.dart';

class CitaException implements Exception {
  final String mensaje;
  CitaException(this.mensaje);
  @override
  String toString() => mensaje;
}

/// Datos de una reserva confirmada, para mostrarlos al donante.
class ReservaConfirmada {
  const ReservaConfirmada({
    required this.codigoReserva,
    required this.sedeId,
    required this.bloqueId,
    required this.fecha,
    required this.horaInicio,
    required this.horaFin,
  });

  final String codigoReserva;
  final String sedeId;
  final String bloqueId;
  final String fecha;
  final String horaInicio;
  final String horaFin;
}

/// Citas de un donante separadas en la cita activa y su historial (RF-11).
class CitasSeparadas {
  const CitasSeparadas({required this.citaActiva, required this.historial});

  /// Cita en estado activa más reciente, o null si no tiene.
  final Cita? citaActiva;

  /// Resto de las citas, de la más reciente a la más antigua.
  final List<Cita> historial;
}

/// Reserva, cancelación y reagendamiento de citas de donantes sobre los
/// bloques horarios guardados en Cloud Firestore (HU3, HU9).
///
/// Estructura en Firestore:
/// - sedes/{sedeId}/horarios/{bloqueId}: fecha, horaInicio, horaFin,
///   capacidadMaxima, reservasActuales, inscritos (lista), cerrado
/// - citas/{citaId}: uid, donante, sedeId, bloqueId, fecha, horaInicio,
///   horaFin, codigoReserva, estado, fechaReserva
/// - usuarios/{uid}: citaActivaId (id de la cita activa o null)
class CitasService {
  static const String estadoActiva = 'activa';
  static const String estadoCancelada = 'cancelada';

  final FirebaseFirestore _db;

  // Sin argumentos usa Firebase real; los tests pasan una versión simulada.
  CitasService({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _bloqueRef(
      String sedeId, String bloqueId) {
    return _db
        .collection('sedes')
        .doc(sedeId)
        .collection('horarios')
        .doc(bloqueId);
  }

  /// Separa las citas en la cita activa y el historial (RF-11).
  ///
  /// El historial queda ordenado de la más reciente a la más antigua según
  /// [Cita.fechaReserva] (texto con formato AAAA-MM-DD HH:mm). No usa Firestore.
  static CitasSeparadas separarCitas(List<Cita> citas) {
    final ordenadas = List<Cita>.from(citas)
      ..sort((a, b) => b.fechaReserva.compareTo(a.fechaReserva));

    Cita? activa;
    final historial = <Cita>[];
    for (final cita in ordenadas) {
      if (activa == null && cita.estaActiva) {
        activa = cita;
      } else {
        historial.add(cita);
      }
    }
    return CitasSeparadas(citaActiva: activa, historial: historial);
  }

  /// Reserva un cupo del bloque para el donante.
  ///
  /// [donanteId] es el uid de Firebase Auth e [identificador] el texto con el
  /// que el donante aparece en la lista de inscritos del bloque.
  /// Valida en una sola transacción: que el bloque exista y esté abierto,
  /// que haya cupo y que el donante no tenga otra cita activa; luego descuenta
  /// el cupo y crea la cita. Lanza [CitaException] si no se puede reservar.
  Future<ReservaConfirmada> reservar({
    required String donanteId,
    required String identificador,
    required String sedeId,
    required String bloqueId,
  }) async {
    final bloqueRef = _bloqueRef(sedeId, bloqueId);
    final usuarioRef = _db.collection('usuarios').doc(donanteId);
    final citaRef = _db.collection('citas').doc();
    final codigoReserva = 'HC-${citaRef.id.substring(0, 8).toUpperCase()}';

    String? error;
    Map<String, dynamic>? datosBloque;
    try {
      // La transacción devuelve el mensaje de error, o null si se reservó.
      // Si otro donante modifica el bloque al mismo tiempo, Firestore
      // reintenta la transacción, así nunca se supera la capacidad.
      error = await _db.runTransaction<String?>((tx) async {
        // 1. Lecturas (todas antes de escribir)
        final bloqueSnap = await tx.get(bloqueRef);
        final usuarioSnap = await tx.get(usuarioRef);

        final citaPrevId = usuarioSnap.data()?['citaActivaId'] as String?;
        Map<String, dynamic>? citaPrev;
        Map<String, dynamic>? bloquePrev;
        if (citaPrevId != null) {
          final citaPrevSnap =
              await tx.get(_db.collection('citas').doc(citaPrevId));
          citaPrev = citaPrevSnap.data();
          if (citaPrev != null) {
            final bloquePrevSnap = await tx.get(_bloqueRef(
              citaPrev['sedeId'] as String,
              citaPrev['bloqueId'] as String,
            ));
            bloquePrev = bloquePrevSnap.data();
          }
        }

        // 2. Validaciones
        final bloque = bloqueSnap.data();
        if (bloque == null) {
          return 'El bloque horario seleccionado no existe.';
        }
        if (bloque['cerrado'] == true) {
          return 'Este bloque horario fue cerrado por la sede.';
        }
        final inscritos = List<String>.from(bloque['inscritos'] ?? []);
        if (inscritos.contains(identificador)) {
          return 'Ya tienes una reserva en este bloque.';
        }
        if (_citaVigente(citaPrev, bloquePrev, identificador)) {
          return 'Ya tienes una cita activa. No puedes reservar otra.';
        }
        final capacidad = (bloque['capacidadMaxima'] as num).toInt();
        final reservas = ((bloque['reservasActuales'] ?? 0) as num).toInt();
        if (reservas >= capacidad) {
          return 'El bloque seleccionado no tiene cupos disponibles.';
        }

        // 3. Escrituras
        tx.set(citaRef, {
          'uid': donanteId,
          'donante': identificador,
          'sedeId': sedeId,
          'bloqueId': bloqueId,
          'fecha': bloque['fecha'],
          'horaInicio': bloque['horaInicio'],
          'horaFin': bloque['horaFin'],
          'codigoReserva': codigoReserva,
          'estado': estadoActiva,
          'fechaReserva': FieldValue.serverTimestamp(),
        });
        tx.update(bloqueRef, {
          'reservasActuales': reservas + 1,
          'inscritos': [...inscritos, identificador],
        });
        tx.set(
          usuarioRef,
          {'citaActivaId': citaRef.id},
          SetOptions(merge: true),
        );

        datosBloque = bloque;
        return null;
      });
    } catch (_) {
      throw CitaException(
          'No se pudo completar la reserva. Intenta nuevamente.');
    }

    if (error != null) throw CitaException(error);

    return ReservaConfirmada(
      codigoReserva: codigoReserva,
      sedeId: sedeId,
      bloqueId: bloqueId,
      fecha: datosBloque!['fecha'] as String,
      horaInicio: datosBloque!['horaInicio'] as String,
      horaFin: datosBloque!['horaFin'] as String,
    );
  }

  /// Cancela la reserva del donante en el bloque y libera el cupo.
  ///
  /// Solo se puede cancelar hasta 4 horas antes del inicio del bloque (RF-06).
  /// [ahora] permite fijar la hora de referencia en las pruebas.
  /// Lanza [CitaException] si no se puede cancelar.
  Future<void> cancelar({
    required String donanteId,
    required String identificador,
    required String sedeId,
    required String bloqueId,
    DateTime? ahora,
  }) async {
    final bloqueRef = _bloqueRef(sedeId, bloqueId);
    final usuarioRef = _db.collection('usuarios').doc(donanteId);

    String? error;
    try {
      error = await _db.runTransaction<String?>((tx) async {
        final bloqueSnap = await tx.get(bloqueRef);
        final usuarioSnap = await tx.get(usuarioRef);

        final citaId = usuarioSnap.data()?['citaActivaId'] as String?;
        DocumentReference<Map<String, dynamic>>? citaRef;
        Map<String, dynamic>? cita;
        if (citaId != null) {
          citaRef = _db.collection('citas').doc(citaId);
          cita = (await tx.get(citaRef)).data();
        }

        final bloque = bloqueSnap.data();
        if (bloque == null) return 'El bloque ya no existe.';
        if (bloque['cerrado'] == true) {
          return 'Este bloque horario fue cerrado por la sede.';
        }
        final inscritos = List<String>.from(bloque['inscritos'] ?? []);
        if (!inscritos.contains(identificador)) {
          return 'No tienes una reserva activa en este bloque.';
        }

        // Regla de las 4 horas (RF-06)
        final inicio = CitaTiempoValidators.inicioDeBloque(
          bloque['fecha'] as String?,
          bloque['horaInicio'] as String?,
        );
        if (inicio != null) {
          final errVentana = CitaTiempoValidators.validarVentanaModificacion(
            inicio,
            ahora: ahora,
          );
          if (errVentana != null) return errVentana;
        }

        final reservas = ((bloque['reservasActuales'] ?? 0) as num).toInt();

        tx.update(bloqueRef, {
          'reservasActuales': reservas > 0 ? reservas - 1 : 0,
          'inscritos': inscritos.where((i) => i != identificador).toList(),
        });
        if (citaRef != null &&
            cita != null &&
            cita['bloqueId'] == bloqueId &&
            cita['estado'] == estadoActiva) {
          tx.update(citaRef, {
            'estado': estadoCancelada,
            'fechaCancelacion': FieldValue.serverTimestamp(),
          });
          tx.set(
            usuarioRef,
            {'citaActivaId': null},
            SetOptions(merge: true),
          );
        }
        return null;
      });
    } catch (_) {
      throw CitaException('No se pudo cancelar la reserva. Intenta nuevamente.');
    }

    if (error != null) throw CitaException(error);
  }

  /// Mueve la cita activa del donante a otro bloque (RF-07, RF-08).
  ///
  /// En una sola transacción: valida que tenga una cita activa, que falten al
  /// menos 4 horas para su bloque actual, que el destino sea otro bloque,
  /// abierto, que no haya comenzado y con cupo. Luego libera 1 cupo del
  /// bloque original, descuenta 1 del nuevo y actualiza la cita (conserva su
  /// código de reserva). Lanza [CitaException] si no se puede reagendar.
  Future<ReservaConfirmada> reagendar({
    required String donanteId,
    required String identificador,
    required String sedeDestinoId,
    required String bloqueDestinoId,
    DateTime? ahora,
  }) async {
    final usuarioRef = _db.collection('usuarios').doc(donanteId);
    final destinoRef = _bloqueRef(sedeDestinoId, bloqueDestinoId);
    final referencia = ahora ?? DateTime.now();

    String? error;
    String? codigoReserva;
    Map<String, dynamic>? datosDestino;
    try {
      error = await _db.runTransaction<String?>((tx) async {
        // 1. Lecturas (todas antes de escribir)
        final usuarioSnap = await tx.get(usuarioRef);
        final citaId = usuarioSnap.data()?['citaActivaId'] as String?;
        if (citaId == null) {
          return 'No tienes una cita activa para reagendar.';
        }

        final citaRef = _db.collection('citas').doc(citaId);
        final cita = (await tx.get(citaRef)).data();
        if (cita == null || cita['estado'] != estadoActiva) {
          return 'No tienes una cita activa para reagendar.';
        }

        final sedeOrigenId = cita['sedeId'] as String;
        final bloqueOrigenId = cita['bloqueId'] as String;
        final origenRef = _bloqueRef(sedeOrigenId, bloqueOrigenId);
        final origen = (await tx.get(origenRef)).data();
        final destino = (await tx.get(destinoRef)).data();

        // 2. Validaciones
        if (origen == null) {
          return 'El bloque de tu cita actual ya no existe.';
        }
        final inscritosOrigen = List<String>.from(origen['inscritos'] ?? []);
        if (!inscritosOrigen.contains(identificador)) {
          return 'No tienes una reserva activa en tu bloque actual.';
        }

        // Regla de las 4 horas sobre el bloque actual (RF-08)
        final inicioOrigen = CitaTiempoValidators.inicioDeBloque(
          origen['fecha'] as String?,
          origen['horaInicio'] as String?,
        );
        if (inicioOrigen != null) {
          final errVentana = CitaTiempoValidators.validarVentanaModificacion(
            inicioOrigen,
            ahora: referencia,
          );
          if (errVentana != null) return errVentana;
        }

        if (sedeOrigenId == sedeDestinoId && bloqueOrigenId == bloqueDestinoId) {
          return 'Debes elegir un bloque distinto al de tu cita actual.';
        }
        if (destino == null) {
          return 'El bloque horario seleccionado no existe.';
        }
        if (destino['cerrado'] == true) {
          return 'Este bloque horario fue cerrado por la sede.';
        }
        final inicioDestino = CitaTiempoValidators.inicioDeBloque(
          destino['fecha'] as String?,
          destino['horaInicio'] as String?,
        );
        if (inicioDestino != null && !inicioDestino.isAfter(referencia)) {
          return 'El bloque seleccionado ya comenzó.';
        }
        final inscritosDestino =
            List<String>.from(destino['inscritos'] ?? []);
        if (inscritosDestino.contains(identificador)) {
          return 'Ya tienes una reserva en este bloque.';
        }
        final capacidad = (destino['capacidadMaxima'] as num).toInt();
        final reservasDestino =
            ((destino['reservasActuales'] ?? 0) as num).toInt();
        if (reservasDestino >= capacidad) {
          return 'El bloque seleccionado no tiene cupos disponibles.';
        }
        final reservasOrigen =
            ((origen['reservasActuales'] ?? 0) as num).toInt();

        // 3. Escrituras
        tx.update(origenRef, {
          'reservasActuales': reservasOrigen > 0 ? reservasOrigen - 1 : 0,
          'inscritos': inscritosOrigen.where((i) => i != identificador).toList(),
        });
        tx.update(destinoRef, {
          'reservasActuales': reservasDestino + 1,
          'inscritos': [...inscritosDestino, identificador],
        });
        tx.update(citaRef, {
          'sedeId': sedeDestinoId,
          'bloqueId': bloqueDestinoId,
          'fecha': destino['fecha'],
          'horaInicio': destino['horaInicio'],
          'horaFin': destino['horaFin'],
          'fechaReagendamiento': FieldValue.serverTimestamp(),
        });

        codigoReserva = cita['codigoReserva'] as String? ?? '';
        datosDestino = destino;
        return null;
      });
    } catch (_) {
      throw CitaException(
          'No se pudo reagendar la cita. Intenta nuevamente.');
    }

    if (error != null) throw CitaException(error);

    return ReservaConfirmada(
      codigoReserva: codigoReserva!,
      sedeId: sedeDestinoId,
      bloqueId: bloqueDestinoId,
      fecha: datosDestino!['fecha'] as String,
      horaInicio: datosDestino!['horaInicio'] as String,
      horaFin: datosDestino!['horaFin'] as String,
    );
  }

  /// Una cita previa sigue vigente solo si está activa, el donante sigue
  /// inscrito en su bloque (la sede pudo sacarlo) y el bloque no terminó.
  static bool _citaVigente(
    Map<String, dynamic>? cita,
    Map<String, dynamic>? bloque,
    String identificador,
  ) {
    if (cita == null || cita['estado'] != estadoActiva) return false;
    if (bloque == null) return false;
    final inscritos = List<String>.from(bloque['inscritos'] ?? []);
    if (!inscritos.contains(identificador)) return false;
    return !_yaTermino(bloque['fecha'] as String?, bloque['horaFin'] as String?);
  }

  static bool _yaTermino(String? fecha, String? horaFin) {
    if (fecha == null || horaFin == null) return false;
    final fin = DateTime.tryParse('${fecha}T$horaFin:00');
    if (fin == null) return false;
    return DateTime.now().isAfter(fin);
  }
}
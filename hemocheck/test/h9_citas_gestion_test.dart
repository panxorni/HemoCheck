import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hemocheck/models/cita.dart';
import 'package:hemocheck/services/citas_service.dart';
import 'package:hemocheck/utils/cita_tiempo_validators.dart';

const _donante = 'donante1@correo.cl';
const _mensajeVentana =
    'Solo puedes cancelar o reagendar hasta 4 horas antes de tu cita.';

// El bloque A empieza el 10-11-2026 a las 14:00.
final _inicioA = DateTime(2026, 11, 10, 14, 0);
final _cincoHorasAntes = DateTime(2026, 11, 10, 9, 0);
final _tresHorasAntes = DateTime(2026, 11, 10, 11, 0);

Future<void> _crearBloque(
  FakeFirebaseFirestore db,
  String id, {
  required String horaInicio,
  required String horaFin,
  int capacidad = 5,
  int reservas = 0,
}) async {
  await db.collection('sedes').doc('123').collection('horarios').doc(id).set({
    'sedeId': '123',
    'fecha': '2026-11-10',
    'horaInicio': horaInicio,
    'horaFin': horaFin,
    'capacidadMaxima': capacidad,
    'reservasActuales': reservas,
    'inscritos': [for (var i = 0; i < reservas; i++) 'otro$i@correo.cl'],
    'cerrado': false,
  });
}

/// Bloque A (14:00) y bloque B (16:00) en la sede 123, y un donante registrado.
Future<FakeFirebaseFirestore> _base({
  int reservasA = 2,
  int reservasB = 1,
  int capacidadB = 5,
}) async {
  final db = FakeFirebaseFirestore();
  await _crearBloque(db, 'bloque-A',
      horaInicio: '14:00', horaFin: '15:00', reservas: reservasA);
  await _crearBloque(db, 'bloque-B',
      horaInicio: '16:00',
      horaFin: '17:00',
      capacidad: capacidadB,
      reservas: reservasB);
  await db
      .collection('usuarios')
      .doc('uid-1')
      .set({'rut': '12345678-5', 'rol': 'donante'});
  return db;
}

Future<ReservaConfirmada> _reservarEnA(CitasService service) {
  return service.reservar(
    donanteId: 'uid-1',
    identificador: _donante,
    sedeId: '123',
    bloqueId: 'bloque-A',
  );
}

Future<Map<String, dynamic>> _bloque(
    FakeFirebaseFirestore db, String id) async {
  final doc =
      await db.collection('sedes').doc('123').collection('horarios').doc(id).get();
  return doc.data()!;
}

Matcher _errorCon(String mensaje) => throwsA(
      isA<CitaException>().having((e) => e.mensaje, 'mensaje', mensaje),
    );

Cita _cita(String id, String fecha, String estado) => Cita(
      id: id,
      donanteId: '12345678-5',
      sedeId: '123',
      bloqueId: 'bloque-$id',
      fechaReserva: fecha,
      estado: estado,
    );

void main() {
  group('Ventana de 4 horas (RF-06, RF-08)', () {
    test('Límite exacto: 240 minutos sí, 239 minutos no', () {
      final inicio = DateTime(2026, 11, 10, 14, 0);

      expect(
        CitaTiempoValidators.puedeModificar(inicio,
            ahora: DateTime(2026, 11, 10, 10, 0)),
        isTrue,
      );
      expect(
        CitaTiempoValidators.puedeModificar(inicio,
            ahora: DateTime(2026, 11, 10, 10, 1)),
        isFalse,
      );
    });

    test('El mensaje de plazo vencido solo aparece fuera de la ventana', () {
      expect(
        CitaTiempoValidators.validarVentanaModificacion(_inicioA,
            ahora: _cincoHorasAntes),
        isNull,
      );
      expect(
        CitaTiempoValidators.validarVentanaModificacion(_inicioA,
            ahora: _tresHorasAntes),
        _mensajeVentana,
      );
    });

    test('inicioDeBloque arma el DateTime desde fecha y hora en texto', () {
      expect(CitaTiempoValidators.inicioDeBloque('2026-11-10', '14:00'),
          DateTime(2026, 11, 10, 14, 0));
      expect(CitaTiempoValidators.inicioDeBloque(null, '14:00'), isNull);
      expect(CitaTiempoValidators.inicioDeBloque('sin-fecha', '14:00'), isNull);
    });
  });

  group('Cancelación (RF-06)', () {
    test('Con 5 horas de anticipación cancela y libera el cupo', () async {
      final db = await _base(reservasA: 2); // tras reservar queda en 3
      final service = CitasService(db: db);
      await _reservarEnA(service);
      expect((await _bloque(db, 'bloque-A'))['reservasActuales'], 3);

      await service.cancelar(
        donanteId: 'uid-1',
        identificador: _donante,
        sedeId: '123',
        bloqueId: 'bloque-A',
        ahora: _cincoHorasAntes,
      );

      final bloque = await _bloque(db, 'bloque-A');
      expect(bloque['reservasActuales'], 2);
      expect(bloque['inscritos'], isNot(contains(_donante)));

      final citas = await db.collection('citas').get();
      expect(citas.docs.first.data()['estado'], 'cancelada');
    });

    test('Justo a 4 horas todavía se puede cancelar', () async {
      final db = await _base();
      final service = CitasService(db: db);
      await _reservarEnA(service);

      await service.cancelar(
        donanteId: 'uid-1',
        identificador: _donante,
        sedeId: '123',
        bloqueId: 'bloque-A',
        ahora: DateTime(2026, 11, 10, 10, 0),
      );

      final citas = await db.collection('citas').get();
      expect(citas.docs.first.data()['estado'], 'cancelada');
    });

    test('Con 3 horas de anticipación bloquea y no cambia nada', () async {
      final db = await _base(reservasA: 2);
      final service = CitasService(db: db);
      await _reservarEnA(service);

      await expectLater(
        service.cancelar(
          donanteId: 'uid-1',
          identificador: _donante,
          sedeId: '123',
          bloqueId: 'bloque-A',
          ahora: _tresHorasAntes,
        ),
        _errorCon(_mensajeVentana),
      );

      final bloque = await _bloque(db, 'bloque-A');
      expect(bloque['reservasActuales'], 3);
      expect(bloque['inscritos'], contains(_donante));

      final citas = await db.collection('citas').get();
      expect(citas.docs.first.data()['estado'], 'activa');
    });
  });

  group('Reagendamiento (RF-07, RF-08)', () {
    test('Mueve la cita: A queda en 3, B en 2 y la cita apunta a B', () async {
      final db = await _base(reservasA: 3, reservasB: 1); // A llega a 4
      final service = CitasService(db: db);
      final original = await _reservarEnA(service);
      expect((await _bloque(db, 'bloque-A'))['reservasActuales'], 4);

      final nueva = await service.reagendar(
        donanteId: 'uid-1',
        identificador: _donante,
        sedeDestinoId: '123',
        bloqueDestinoId: 'bloque-B',
        ahora: _cincoHorasAntes,
      );

      final a = await _bloque(db, 'bloque-A');
      final b = await _bloque(db, 'bloque-B');
      expect(a['reservasActuales'], 3);
      expect(a['inscritos'], isNot(contains(_donante)));
      expect(b['reservasActuales'], 2);
      expect(b['inscritos'], contains(_donante));

      expect(nueva.bloqueId, 'bloque-B');
      expect(nueva.horaInicio, '16:00');
      expect(nueva.codigoReserva, original.codigoReserva);

      final citas = await db.collection('citas').get();
      expect(citas.docs.length, 1);
      final cita = citas.docs.first.data();
      expect(cita['bloqueId'], 'bloque-B');
      expect(cita['estado'], 'activa');

      final usuario = await db.collection('usuarios').doc('uid-1').get();
      expect(usuario.data()!['citaActivaId'], citas.docs.first.id);
    });

    test('Bloque destino lleno: lanza CitaException y no altera el origen',
        () async {
      final db = await _base(reservasA: 3, reservasB: 5, capacidadB: 5);
      final service = CitasService(db: db);
      await _reservarEnA(service);

      await expectLater(
        service.reagendar(
          donanteId: 'uid-1',
          identificador: _donante,
          sedeDestinoId: '123',
          bloqueDestinoId: 'bloque-B',
          ahora: _cincoHorasAntes,
        ),
        _errorCon('El bloque seleccionado no tiene cupos disponibles.'),
      );

      final a = await _bloque(db, 'bloque-A');
      final b = await _bloque(db, 'bloque-B');
      expect(a['reservasActuales'], 4);
      expect(a['inscritos'], contains(_donante));
      expect(b['reservasActuales'], 5);
    });

    test('Con 3 horas de anticipación bloquea el reagendamiento', () async {
      final db = await _base();
      final service = CitasService(db: db);
      await _reservarEnA(service);

      await expectLater(
        service.reagendar(
          donanteId: 'uid-1',
          identificador: _donante,
          sedeDestinoId: '123',
          bloqueDestinoId: 'bloque-B',
          ahora: _tresHorasAntes,
        ),
        _errorCon(_mensajeVentana),
      );

      final citas = await db.collection('citas').get();
      expect(citas.docs.first.data()['bloqueId'], 'bloque-A');
    });

    test('No permite reagendar al mismo bloque', () async {
      final db = await _base();
      final service = CitasService(db: db);
      await _reservarEnA(service);

      await expectLater(
        service.reagendar(
          donanteId: 'uid-1',
          identificador: _donante,
          sedeDestinoId: '123',
          bloqueDestinoId: 'bloque-A',
          ahora: _cincoHorasAntes,
        ),
        _errorCon('Debes elegir un bloque distinto al de tu cita actual.'),
      );
    });

    test('No permite reagendar a un bloque que ya comenzó', () async {
      final db = await _base();
      await _crearBloque(db, 'bloque-C', horaInicio: '08:00', horaFin: '09:00');
      final service = CitasService(db: db);
      await _reservarEnA(service);

      await expectLater(
        service.reagendar(
          donanteId: 'uid-1',
          identificador: _donante,
          sedeDestinoId: '123',
          bloqueDestinoId: 'bloque-C',
          ahora: _cincoHorasAntes,
        ),
        _errorCon('El bloque seleccionado ya comenzó.'),
      );
    });

    test('Sin cita activa devuelve un error', () async {
      final db = await _base();
      final service = CitasService(db: db);

      await expectLater(
        service.reagendar(
          donanteId: 'uid-1',
          identificador: _donante,
          sedeDestinoId: '123',
          bloqueDestinoId: 'bloque-B',
          ahora: _cincoHorasAntes,
        ),
        _errorCon('No tienes una cita activa para reagendar.'),
      );
    });
  });

  group('Separar citas activa e historial (RF-11)', () {
    test('Devuelve la cita activa y el historial de más reciente a más antigua',
        () {
      final citas = [
        _cita('1', '2026-09-01 09:00', 'realizada'),
        _cita('2', '2026-11-20 14:00', 'activa'),
        _cita('3', '2026-10-05 10:00', 'cancelada'),
        _cita('4', '2026-08-15 11:00', 'noAsistio'),
      ];

      final r = CitasService.separarCitas(citas);

      expect(r.citaActiva?.id, '2');
      expect(r.historial.map((c) => c.id), ['3', '1', '4']);
    });

    test('Sin cita activa, citaActiva es null y todo va al historial', () {
      final r = CitasService.separarCitas([
        _cita('1', '2026-09-01 09:00', 'realizada'),
        _cita('2', '2026-10-05 10:00', 'cancelada'),
      ]);

      expect(r.citaActiva, isNull);
      expect(r.historial.length, 2);
    });

    test('Una lista vacía devuelve todo vacío', () {
      final r = CitasService.separarCitas([]);

      expect(r.citaActiva, isNull);
      expect(r.historial, isEmpty);
    });
  });
}
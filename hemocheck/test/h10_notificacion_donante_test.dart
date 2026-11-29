import 'package:flutter_test/flutter_test.dart';
import 'package:hemocheck/models/notificacion.dart';
import 'package:hemocheck/services/notificacion_donante_service.dart';

void main() {
  final service = NotificacionDonanteService();
  final inicio = DateTime(2026, 11, 20, 14, 0);

  group('Confirmación de reserva (RF-10)', () {
    test('El mensaje contiene sede, fecha y hora', () {
      final n = service.crearConfirmacionReserva(
        usuarioId: 'uid-1',
        codigoReserva: 'HC-ABC12345',
        nombreSede: 'Sede Centro',
        fecha: '2026-11-20',
        horaInicio: '14:00',
        horaFin: '14:30',
      );

      expect(n.tipo, TipoNotificacion.confirmacion);
      expect(n.usuarioId, 'uid-1');
      expect(n.mensaje, contains('Sede Centro'));
      expect(n.mensaje, contains('2026-11-20'));
      expect(n.mensaje, contains('14:00'));
      expect(n.mensaje, contains('HC-ABC12345'));
    });

    test('La confirmación se considera en plazo dentro de 2 minutos', () {
      final reserva = DateTime(2026, 11, 10, 10, 0, 0);

      expect(
        service.confirmacionEnPlazo(reserva, DateTime(2026, 11, 10, 10, 1)),
        isTrue,
      );
      expect(
        service.confirmacionEnPlazo(reserva, DateTime(2026, 11, 10, 10, 2)),
        isTrue,
      );
      expect(
        service.confirmacionEnPlazo(reserva, DateTime(2026, 11, 10, 10, 3)),
        isFalse,
      );
    });
  });

  group('Ventana de recordatorio 24 h ± 15 min (RNF-09)', () {
    test('Con 24 h 10 min de diferencia corresponde enviar', () {
      final ahora = inicio.subtract(const Duration(hours: 24, minutes: 10));
      expect(service.correspondeEnviarRecordatorio(inicio, ahora: ahora), isTrue);
    });

    test('Con 23 h 50 min de diferencia corresponde enviar', () {
      final ahora = inicio.subtract(const Duration(hours: 23, minutes: 50));
      expect(service.correspondeEnviarRecordatorio(inicio, ahora: ahora), isTrue);
    });

    test('Con 20 h de diferencia no corresponde enviar', () {
      final ahora = inicio.subtract(const Duration(hours: 20));
      expect(service.correspondeEnviarRecordatorio(inicio, ahora: ahora), isFalse);
    });

    test('Límites exactos: 1425 y 1455 minutos sí, 1424 y 1456 no', () {
      bool enVentana(int minutosAntes) => service.correspondeEnviarRecordatorio(
            inicio,
            ahora: inicio.subtract(Duration(minutes: minutosAntes)),
          );

      expect(enVentana(1425), isTrue);
      expect(enVentana(1455), isTrue);
      expect(enVentana(1424), isFalse);
      expect(enVentana(1456), isFalse);
    });
  });

  group('Recordatorio (RF-05)', () {
    test('Incluye las tres recomendaciones previas', () {
      final n = service.crearRecordatorio24h(
        usuarioId: 'uid-1',
        codigoReserva: 'HC-ABC12345',
        nombreSede: 'Sede Centro',
        horaInicio: '14:00',
      );

      expect(n.tipo, TipoNotificacion.recordatorio);
      expect(n.mensaje, contains('5 horas'));
      expect(n.mensaje, contains('cédula de identidad'));
      expect(n.mensaje, contains('Sede Centro'));
      expect(n.mensaje, contains('14:00'));
    });
  });

  group('Inicio de bloque y modelo', () {
    test('inicioDeBloque arma el DateTime desde fecha y hora en texto', () {
      expect(
        NotificacionDonanteService.inicioDeBloque('2026-11-20', '14:00'),
        DateTime(2026, 11, 20, 14, 0),
      );
      expect(NotificacionDonanteService.inicioDeBloque('sin-fecha', '14:00'),
          isNull);
    });

    test('Notificacion se serializa y se lee sin perder datos', () {
      final original = Notificacion(
        id: 'NOT-VENC-1',
        usuarioId: 'gestor-1',
        tipo: TipoNotificacion.alertaVencimiento,
        fechaEnvio: DateTime(2026, 11, 10, 9, 30),
        mensaje: 'Atención: 2 unidad(es) vencen en 7 días o menos.',
        codigosUnidades: const ['BOLSA-1', 'BOLSA-2'],
      );

      final copia = Notificacion.fromJson(original.toJson());

      expect(copia.id, original.id);
      expect(copia.tipo, TipoNotificacion.alertaVencimiento);
      expect(copia.fechaEnvio, original.fechaEnvio);
      expect(copia.codigosUnidades, ['BOLSA-1', 'BOLSA-2']);
      expect(copia.citaId, isNull);
    });
  });
}
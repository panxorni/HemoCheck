import 'package:flutter_test/flutter_test.dart';
import 'package:hemocheck/models/despacho.dart';
import 'package:hemocheck/models/evaluacion.dart';
import 'package:hemocheck/models/solicitud_hospital.dart';
import 'package:hemocheck/utils/despacho_validators.dart';

/// Suite de pruebas unitarias para la subtarea H7.1.
///
/// Verifica la validación de cantidad requerida en solicitudes hospitalarias
/// (RF-24), la transición automática de estados de [SolicitudHospital] (RF-26)
/// y la serialización básica de los modelos del módulo de despacho.
void main() {
  group('H7.1 - Validador de cantidad requerida', () {
    test('Retorna error con 0, negativos, decimales o valores vacíos', () {
      expect(DespachoValidators.validateCantidadRequerida('0'), isNotNull);
      expect(DespachoValidators.validateCantidadRequerida('-2'), isNotNull);
      expect(DespachoValidators.validateCantidadRequerida('2.5'), isNotNull);
      expect(DespachoValidators.validateCantidadRequerida('abc'), isNotNull);
      expect(DespachoValidators.validateCantidadRequerida(''), isNotNull);
      expect(DespachoValidators.validateCantidadRequerida(null), isNotNull);
    });

    test('Retorna null con cantidad entera positiva válida', () {
      expect(DespachoValidators.validateCantidadRequerida('3'), isNull);
      expect(DespachoValidators.validateCantidadRequerida('1'), isNull);
    });
  });

  group('H7.1 - Transición de estado en SolicitudHospital', () {
    test(
      'Avanza de pendiente a atendidaParcial y luego a atendida al completar cantidadRequerida',
      () {
        // Arrange: solicitud inicial por 4 unidades en estado pendiente.
        final solicitudInicial = SolicitudHospital(
          id: 'SOL-001',
          hospitalId: 'HOSP-01',
          gestorId: 'GEST-01',
          fecha: DateTime(2026, 11, 30, 10, 0),
          tipoSangre: TipoSangre.oNeg,
          cantidadRequerida: 4,
        );

        expect(solicitudInicial.estado, EstadoSolicitud.pendiente);
        expect(solicitudInicial.cantidadPendiente, 4);

        // Act 1: primer despacho parcial de 2 unidades.
        final solicitudParcial = solicitudInicial.copiarConAvance(2);

        // Assert 1: estado atendidaParcial y 2 unidades pendientes.
        expect(solicitudParcial.estado, EstadoSolicitud.atendidaParcial);
        expect(solicitudParcial.cantidadDespachada, 2);
        expect(solicitudParcial.cantidadPendiente, 2);

        // Act 2: segundo despacho por las 2 unidades restantes.
        final solicitudCompleta = solicitudParcial.copiarConAvance(2);

        // Assert 2: estado atendida y 0 unidades pendientes.
        expect(solicitudCompleta.estado, EstadoSolicitud.atendida);
        expect(solicitudCompleta.cantidadDespachada, 4);
        expect(solicitudCompleta.cantidadPendiente, 0);
      },
    );
  });

  group('H7.1 - Serialización de Hospital y Despacho', () {
    test('Hospital y Despacho preservan sus atributos al convertir a/desde JSON', () {
      const hospital = Hospital(
        id: 'HOSP-01',
        nombre: 'Hospital Regional de Concepción',
        direccion: 'San Martín 1436',
        telefono: '+56412722500',
      );
      final hospitalReconstruido = Hospital.fromJson(hospital.toJson());
      expect(hospitalReconstruido.id, hospital.id);
      expect(hospitalReconstruido.nombre, hospital.nombre);

      final despacho = Despacho(
        id: 'DESP-001',
        solicitudId: 'SOL-001',
        gestorId: 'GEST-01',
        fechaHora: DateTime(2026, 11, 30, 12, 15),
        codigosBolsas: const ['BOLSA-101', 'BOLSA-102'],
      );
      final despachoReconstruido = Despacho.fromJson(despacho.toJson());
      expect(despachoReconstruido.id, despacho.id);
      expect(despachoReconstruido.codigosBolsas, ['BOLSA-101', 'BOLSA-102']);
      expect(despachoReconstruido.fechaHora, despacho.fechaHora);
    });
  });
}
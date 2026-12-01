import 'package:flutter_test/flutter_test.dart';
import 'package:hemocheck/models/evaluacion.dart';
import 'package:hemocheck/models/solicitud_hospital.dart';
import 'package:hemocheck/models/unidad_sangre.dart';
import 'package:hemocheck/services/despacho_service.dart';

void main() {
  late DespachoService service;

  setUp(() {
    service = const DespachoService();
  });

  group('H7 - DespachoService Tests', () {
    final hoy = DateTime(2026, 12, 1, 10, 0);

    SolicitudHospital crearSolicitudOPlus({int cantidadRequerida = 2}) {
      return SolicitudHospital(
        id: 'SOL-001',
        hospitalId: 'HOSP-01',
        gestorId: 'gestor-1',
        fecha: hoy,
        tipoSangre: TipoSangre.oPos,
        cantidadRequerida: cantidadRequerida,
      );
    }

    test(
      '1. Ordenamiento FEFO multi-sede (RF-25): propone primero la bolsa que vence en 3 días y luego la de 10 días',
          () {
        final solicitud = crearSolicitudOPlus(cantidadRequerida: 2);

        final bolsa20Dias = UnidadSangre(
          codigoBolsa: 'BOLSA-20D',
          donacionId: 'don-1',
          sedeId: 'sede-1',
          tipoSangre: TipoSangre.oPos,
          fechaExtraccion: hoy.subtract(const Duration(days: 22)),
          fechaVencimiento: hoy.add(const Duration(days: 20)),
        );

        final bolsa3Dias = UnidadSangre(
          codigoBolsa: 'BOLSA-3D',
          donacionId: 'don-2',
          sedeId: 'sede-2',
          tipoSangre: TipoSangre.oPos,
          fechaExtraccion: hoy.subtract(const Duration(days: 39)),
          fechaVencimiento: hoy.add(const Duration(days: 3)),
        );

        final bolsa10Dias = UnidadSangre(
          codigoBolsa: 'BOLSA-10D',
          donacionId: 'don-3',
          sedeId: 'sede-3',
          tipoSangre: TipoSangre.oPos,
          fechaExtraccion: hoy.subtract(const Duration(days: 32)),
          fechaVencimiento: hoy.add(const Duration(days: 10)),
        );

        final propuesta = service.proponerUnidadesParaSolicitud(
          rolUsuario: 'gestor_inventario',
          solicitud: solicitud,
          unidades: [bolsa20Dias, bolsa3Dias, bolsa10Dias],
          hoy: hoy,
        );

        expect(propuesta.length, equals(2));
        expect(propuesta[0].codigoBolsa, equals('BOLSA-3D'));
        expect(propuesta[1].codigoBolsa, equals('BOLSA-10D'));
      },
    );

    test(
      '2. Exclusión de vencidas/despachadas: excluye una bolsa vencida aunque tenga fecha más cercana',
          () {
        final solicitud = crearSolicitudOPlus(cantidadRequerida: 2);

        final bolsaVencida = UnidadSangre(
          codigoBolsa: 'BOLSA-VENCIDA',
          donacionId: 'don-1',
          sedeId: 'sede-1',
          tipoSangre: TipoSangre.oPos,
          fechaExtraccion: hoy.subtract(const Duration(days: 45)),
          fechaVencimiento: hoy.subtract(const Duration(days: 3)),
          estado: EstadoUnidad.disponible,
        );

        final bolsaDespachada = UnidadSangre(
          codigoBolsa: 'BOLSA-DESPACHADA',
          donacionId: 'don-2',
          sedeId: 'sede-1',
          tipoSangre: TipoSangre.oPos,
          fechaExtraccion: hoy.subtract(const Duration(days: 40)),
          fechaVencimiento: hoy.add(const Duration(days: 2)),
          estado: EstadoUnidad.despachada,
        );

        final bolsaVigente = UnidadSangre(
          codigoBolsa: 'BOLSA-VIGENTE',
          donacionId: 'don-3',
          sedeId: 'sede-2',
          tipoSangre: TipoSangre.oPos,
          fechaExtraccion: hoy.subtract(const Duration(days: 10)),
          fechaVencimiento: hoy.add(const Duration(days: 32)),
          estado: EstadoUnidad.disponible,
        );

        final propuesta = service.proponerUnidadesParaSolicitud(
          rolUsuario: 'gestor_inventario',
          solicitud: solicitud,
          unidades: [bolsaVencida, bolsaDespachada, bolsaVigente],
          hoy: hoy,
        );

        expect(propuesta.length, equals(1));
        expect(propuesta.first.codigoBolsa, equals('BOLSA-VIGENTE'));
        expect(
          propuesta.any((u) => u.codigoBolsa == 'BOLSA-VENCIDA'),
          isFalse,
        );
        expect(
          propuesta.any((u) => u.codigoBolsa == 'BOLSA-DESPACHADA'),
          isFalse,
        );
      },
    );

    test(
      '3. Confirmación, estado y bitácora (RF-26, RNF-07): marca unidades despachadas, solicitud atendida y registra bitácora',
          () {
        final solicitud = crearSolicitudOPlus(cantidadRequerida: 2);

        final unidadesSeleccionadas = [
          UnidadSangre(
            codigoBolsa: 'BOLSA-1',
            donacionId: 'don-1',
            sedeId: 'sede-1',
            tipoSangre: TipoSangre.oPos,
            fechaExtraccion: hoy.subtract(const Duration(days: 15)),
            fechaVencimiento: hoy.add(const Duration(days: 27)),
          ),
          UnidadSangre(
            codigoBolsa: 'BOLSA-2',
            donacionId: 'don-2',
            sedeId: 'sede-2',
            tipoSangre: TipoSangre.oPos,
            fechaExtraccion: hoy.subtract(const Duration(days: 10)),
            fechaVencimiento: hoy.add(const Duration(days: 32)),
          ),
        ];

        final resultado = service.confirmarDespacho(
          rolUsuario: 'gestor_inventario',
          usuarioId: 'gestor-42',
          solicitud: solicitud,
          unidades: unidadesSeleccionadas,
          fechaHora: hoy,
        );

        expect(
          resultado.unidadesActualizadas
              .every((u) => u.estado == EstadoUnidad.despachada),
          isTrue,
        );
        expect(
          resultado.solicitudActualizada.estado,
          equals(EstadoSolicitud.atendida),
        );
        expect(resultado.solicitudActualizada.cantidadDespachada, equals(2));
        expect(resultado.bitacora['usuarioId'], equals('gestor-42'));
        expect(resultado.bitacora['accion'], equals('DESPACHAR_UNIDADES'));
        expect(
          resultado.bitacora['fechaHora'],
          equals(hoy.toIso8601String()),
        );
        expect(
          resultado.bitacora['codigosBolsas'],
          equals(['BOLSA-1', 'BOLSA-2']),
        );
      },
    );

    test(
      '4. Acceso denegado (RNF-05): lanza DespachoException si rolUsuario es donante',
          () {
        final solicitud = crearSolicitudOPlus(cantidadRequerida: 1);

        expect(
              () => service.proponerUnidadesParaSolicitud(
            rolUsuario: 'donante',
            solicitud: solicitud,
            unidades: const [],
            hoy: hoy,
          ),
          throwsA(isA<DespachoException>()),
        );

        expect(
              () => service.confirmarDespacho(
            rolUsuario: 'donante',
            usuarioId: 'donante-1',
            solicitud: solicitud,
            unidades: const [],
            fechaHora: hoy,
          ),
          throwsA(isA<DespachoException>()),
        );
      },
    );
  });
}
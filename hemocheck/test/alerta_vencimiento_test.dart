import 'package:flutter_test/flutter_test.dart';
import 'package:hemocheck/models/evaluacion.dart';
import 'package:hemocheck/models/notificacion.dart';
import 'package:hemocheck/models/unidad_sangre.dart';
import 'package:hemocheck/services/inventario_service.dart';

void main() {
  late InventarioService service;

  setUp(() {
    service = const InventarioService();
  });

  group('Alertas de Vencimiento', () {
    final hoy = DateTime(2026, 12, 2, 10, 0);

    UnidadSangre crearUnidad({
      required String codigo,
      required int diasParaVencer,
    }) {
      final vencimiento = hoy.add(Duration(days: diasParaVencer));
      return UnidadSangre(
        codigoBolsa: codigo,
        donacionId: 'don-$codigo',
        sedeId: 'sede-1',
        tipoSangre: TipoSangre.oPos,
        fechaExtraccion: vencimiento.subtract(const Duration(days: 42)),
        fechaVencimiento: vencimiento,
        estado: EstadoUnidad.disponible,
      );
    }

    test(
      '1. Detección exacta en umbral de 7 días: retorna solo bolsas de 3 y 7 días en orden ascendente',
          () {
        final stock = [
          crearUnidad(codigo: 'BOLSA-MENOS-1D', diasParaVencer: -1),
          crearUnidad(codigo: 'BOLSA-7D', diasParaVencer: 7),
          crearUnidad(codigo: 'BOLSA-8D', diasParaVencer: 8),
          crearUnidad(codigo: 'BOLSA-3D', diasParaVencer: 3),
        ];

        final detectadas = service.detectarUnidadesPorVencer(stock, hoy: hoy);

        expect(detectadas.length, equals(2));
        expect(detectadas[0].codigoBolsa, equals('BOLSA-3D'));
        expect(detectadas[1].codigoBolsa, equals('BOLSA-7D'));

        final alerta = service.generarAlertaGestor(
          gestorId: 'gestor-01',
          stock: stock,
          hoy: hoy,
        );

        expect(alerta, isNotNull);
        expect(alerta!.tipo, equals(TipoNotificacion.alertaVencimiento));
        expect(alerta.usuarioId, equals('gestor-01'));
        expect(alerta.codigosUnidades, equals(['BOLSA-3D', 'BOLSA-7D']));
      },
    );

    test(
      '2. Sin unidades en riesgo: generarAlertaGestor retorna null si todas vencen en 20 días',
          () {
        final stock = [
          crearUnidad(codigo: 'BOLSA-20D-A', diasParaVencer: 20),
          crearUnidad(codigo: 'BOLSA-20D-B', diasParaVencer: 20),
        ];

        final alerta = service.generarAlertaGestor(
          gestorId: 'gestor-01',
          stock: stock,
          hoy: hoy,
        );

        expect(alerta, isNull);
      },
    );
  });
}
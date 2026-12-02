import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hemocheck/models/evaluacion.dart';
import 'package:hemocheck/models/solicitud_hospital.dart';
import 'package:hemocheck/models/unidad_sangre.dart';
import 'package:hemocheck/screens/despacho_hospital_screen.dart';
import 'package:hemocheck/services/despacho_service.dart';

/// Suite de pruebas de widgets para la subtarea H7.3.
///
/// Verifica la validación de cantidad requerida en [DespachoHospitalScreen],
/// el bloqueo del botón "Confirmar Despacho" ante errores, la propuesta FEFO
/// con aviso de despacho parcial y la confirmación con diálogo resumen.
void main() {
  /// Construye una [UnidadSangre] de prueba para el tipo O+.
  UnidadSangre crearUnidad({
    required String codigo,
    required String sedeId,
    required DateTime vence,
  }) {
    return UnidadSangre(
      codigoBolsa: codigo,
      donacionId: 'DON-$codigo',
      sedeId: sedeId,
      tipoSangre: TipoSangre.oPos,
      fechaExtraccion: vence.subtract(const Duration(days: 42)),
      fechaVencimiento: vence,
      estado: EstadoUnidad.disponible,
    );
  }

  group('H7.3 - Pantalla DespachoHospitalScreen', () {
    testWidgets(
      'Cantidad "0" muestra error de validación y mantiene deshabilitado "Confirmar Despacho"',
      (tester) async {
        // Arrange: renderiza la pantalla sin requerir Firebase.
        await tester.pumpWidget(
          const MaterialApp(home: DespachoHospitalScreen()),
        );

        // Act: ingresa "0" en el campo cantidad y presiona buscar.
        await tester.enterText(find.byType(TextFormField), '0');
        await tester.tap(find.text('Buscar unidades sugeridas'));
        await tester.pump();

        // Assert: muestra el mensaje de DespachoValidators y el botón confirmar sigue inactivo.
        expect(find.text('La cantidad debe ser mayor a 0'), findsOneWidget);

        final botonConfirmarFinder = find.widgetWithText(
          ElevatedButton,
          'Confirmar Despacho',
        );
        final botonConfirmar = tester.widget<ElevatedButton>(botonConfirmarFinder);
        expect(botonConfirmar.onPressed, isNull);
      },
    );

    testWidgets(
      'Muestra propuesta FEFO resaltando la más próxima, aviso parcial y confirma con diálogo resumen',
      (tester) async {
        // Arrange: 2 bolsas disponibles para una solicitud de 3 unidades (despacho parcial).
        final hoy = DateTime(2026, 12, 1);
        final bolsaLejana = crearUnidad(
          codigo: 'BOLSA-LEJANA',
          sedeId: '123',
          vence: DateTime(2026, 12, 20),
        );
        final bolsaProxima = crearUnidad(
          codigo: 'BOLSA-PROXIMA',
          sedeId: '456',
          vence: DateTime(2026, 12, 4),
        );
        ResultadoDespacho? resultadoPersistido;

        await tester.pumpWidget(
          MaterialApp(
            home: DespachoHospitalScreen(
              usuarioId: 'GEST-01',
              fechaReferencia: hoy,
              obtenerUnidades: () async => [bolsaLejana, bolsaProxima],
              persistirDespacho: (resultado) async {
                resultadoPersistido = resultado;
              },
            ),
          ),
        );

        // Act 1: busca unidades para una cantidad de 3.
        await tester.enterText(find.byType(TextFormField), '3');
        await tester.tap(find.text('Buscar unidades sugeridas'));
        await tester.pumpAndSettle();

        // Assert 1: aviso de despacho parcial, bolsas listadas y etiqueta "Más próxima".
        expect(find.text('Aviso de despacho parcial'), findsOneWidget);
        expect(find.textContaining('BOLSA-PROXIMA'), findsOneWidget);
        expect(find.textContaining('BOLSA-LEJANA'), findsOneWidget);
        expect(find.text('Más próxima'), findsOneWidget);

        // Verifica orden FEFO: BOLSA-PROXIMA debe aparecer sobre BOLSA-LEJANA.
        final yProxima = tester.getTopLeft(find.textContaining('BOLSA-PROXIMA')).dy;
        final yLejana = tester.getTopLeft(find.textContaining('BOLSA-LEJANA')).dy;
        expect(yProxima, lessThan(yLejana));

        // Act 2: confirma el despacho.
        final botonConfirmarFinder = find.widgetWithText(
          ElevatedButton,
          'Confirmar Despacho',
        );
        await tester.ensureVisible(botonConfirmarFinder);
        await tester.pumpAndSettle();
        await tester.tap(botonConfirmarFinder);
        await tester.pumpAndSettle();

        // Assert 2: persistencia invocada con datos actualizados y AlertDialog resumen visible.
        expect(resultadoPersistido, isNotNull);
        expect(
          resultadoPersistido!.solicitudActualizada.estado,
          EstadoSolicitud.atendidaParcial,
        );
        expect(
          resultadoPersistido!.despacho.codigosBolsas,
          ['BOLSA-PROXIMA', 'BOLSA-LEJANA'],
        );
        expect(find.text('Despacho confirmado'), findsOneWidget);
        expect(find.text('• BOLSA-PROXIMA'), findsOneWidget);
        expect(find.text('• BOLSA-LEJANA'), findsOneWidget);
      },
    );
  });
}
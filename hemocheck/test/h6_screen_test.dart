import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hemocheck/models/evaluacion.dart';
import 'package:hemocheck/models/unidad_sangre.dart';
import 'package:hemocheck/screens/inventario_screen.dart';

/// Pruebas de widget de [InventarioScreen] (T03, HU6).
void main() {
  final hoy = DateTime(2026, 12, 1);

  UnidadSangre crearUnidad(String codigo, {required DateTime vence}) {
    return UnidadSangre(
      codigoBolsa: codigo,
      donacionId: 'DON-$codigo',
      sedeId: '123',
      tipoSangre: TipoSangre.oPos,
      fechaExtraccion: vence.subtract(const Duration(days: 42)),
      fechaVencimiento: vence,
    );
  }

  group('H6 - Pantalla InventarioScreen', () {
    testWidgets('Muestra "2 disponibles" y no cuenta la unidad vencida',
        (tester) async {
      final unidades = [
        crearUnidad('B1', vence: DateTime(2026, 12, 20)),
        crearUnidad('B2', vence: DateTime(2026, 12, 25)),
        crearUnidad('B3', vence: DateTime(2026, 11, 20)), // vencida
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: InventarioScreen(
            unidadesStream: Stream.value(unidades),
            fechaReferencia: hoy,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 disponibles'), findsOneWidget);
      expect(find.text('3 disponibles'), findsNothing);
      expect(find.text('O+: 2'), findsOneWidget);
      expect(find.text('Sede Central'), findsOneWidget);
    });

    testWidgets('Sin unidades disponibles muestra mensaje vacío',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: InventarioScreen(
            unidadesStream: Stream.value([
              crearUnidad('B3', vence: DateTime(2026, 11, 20)),
            ]),
            fechaReferencia: hoy,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('No hay unidades disponibles en inventario.'),
        findsOneWidget,
      );
    });
  });
}

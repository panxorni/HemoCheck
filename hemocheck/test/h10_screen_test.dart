import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hemocheck/models/evaluacion.dart';
import 'package:hemocheck/models/notificacion.dart';
import 'package:hemocheck/models/unidad_sangre.dart';
import 'package:hemocheck/screens/inventario_screen.dart';
import 'package:hemocheck/screens/notificaciones_screen.dart';

/// Pruebas de widget de H10.3: NotificacionesScreen y banner de vencimiento.
void main() {
  group('H10.3 - NotificacionesScreen', () {
    testWidgets('Muestra la confirmación y el recordatorio', (tester) async {
      final notificaciones = [
        Notificacion(
          id: 'NOT-CONF-HC-1',
          usuarioId: 'u1',
          tipo: TipoNotificacion.confirmacion,
          fechaEnvio: DateTime(2026, 12, 1, 9, 0),
          mensaje: 'Reserva confirmada (HC-1): Sede Central el 2026-12-10 de 10:00 a 11:00.',
        ),
        Notificacion(
          id: 'NOT-REC-HC-1',
          usuarioId: 'u1',
          tipo: TipoNotificacion.recordatorio,
          fechaEnvio: DateTime(2026, 12, 9, 10, 0),
          mensaje: 'Recordatorio: tienes cita mañana en Sede Central (10:00).',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: NotificacionesScreen(
            notificacionesStream: Stream.value(notificaciones),
            usuarioId: 'u1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Reserva confirmada (HC-1): Sede Central el 2026-12-10 de 10:00 a 11:00.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Recordatorio: tienes cita mañana en Sede Central (10:00).'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.alarm), findsOneWidget);
    });

    testWidgets('Sin notificaciones muestra mensaje vacío', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: NotificacionesScreen(
            notificacionesStream: Stream.value(const []),
            usuarioId: 'u1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No tienes notificaciones.'), findsOneWidget);
    });
  });

  group('H10.3 - Banner de vencimiento en InventarioScreen', () {
    final hoy = DateTime(2026, 12, 1);

    UnidadSangre unidad(String codigo, int diasParaVencer) {
      final vence = hoy.add(Duration(days: diasParaVencer));
      return UnidadSangre(
        codigoBolsa: codigo,
        donacionId: 'DON-$codigo',
        sedeId: '123',
        tipoSangre: TipoSangre.oPos,
        fechaExtraccion: vence.subtract(const Duration(days: 42)),
        fechaVencimiento: vence,
      );
    }

    testWidgets('Muestra el banner cuando hay bolsas que vencen en 7 días o menos',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: InventarioScreen(
            unidadesStream:
                Stream.value([unidad('B-PRONTO', 3), unidad('B-LEJOS', 30)]),
            fechaReferencia: hoy,
            usuarioId: 'gestor-01',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Alerta de vencimiento'), findsOneWidget);
      expect(find.text('Bolsas: B-PRONTO'), findsOneWidget);
    });

    testWidgets('No muestra el banner si ninguna bolsa vence pronto',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: InventarioScreen(
            unidadesStream: Stream.value([unidad('B-LEJOS', 30)]),
            fechaReferencia: hoy,
            usuarioId: 'gestor-01',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Alerta de vencimiento'), findsNothing);
    });
  });
}

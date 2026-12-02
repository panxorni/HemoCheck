import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hemocheck/screens/mis_citas_screen.dart';

/// Pruebas de widget de [MisCitasScreen] (H9.2).
void main() {
  // La cita activa empieza a las 14:00; "ahora" son las 12:00 (faltan 2 horas).
  final ahora = DateTime(2026, 12, 10, 12, 0);

  CitaVista crear(
    String id, {
    required String estado,
    required String fecha,
    required String fechaReserva,
    String horaInicio = '10:00',
    String horaFin = '11:00',
  }) {
    return CitaVista(
      id: id,
      codigoReserva: 'HC-$id',
      sedeId: '123',
      bloqueId: 'B-$id',
      fecha: fecha,
      horaInicio: horaInicio,
      horaFin: horaFin,
      fechaReserva: fechaReserva,
      estado: estado,
    );
  }

  group('H9.2 - Pantalla MisCitasScreen', () {
    testWidgets(
      'Con la cita a menos de 4 horas deshabilita Cancelar y Reagendar y lista el historial',
      (tester) async {
        final citas = [
          crear(
            'ACT1',
            estado: 'activa',
            fecha: '2026-12-10',
            horaInicio: '14:00',
            horaFin: '15:00',
            fechaReserva: '2026-12-01T09:00:00.000',
          ),
          crear(
            'HIS1',
            estado: 'realizada',
            fecha: '2026-11-05',
            fechaReserva: '2026-11-01T09:00:00.000',
          ),
          crear(
            'HIS2',
            estado: 'cancelada',
            fecha: '2026-10-05',
            fechaReserva: '2026-10-01T09:00:00.000',
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: MisCitasScreen(citasStream: Stream.value(citas), ahora: ahora),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Mi Cita Activa'), findsOneWidget);
        expect(find.text('Código: HC-ACT1'), findsOneWidget);

        final cancelar = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Cancelar'),
        );
        final reagendar = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Reagendar'),
        );
        expect(cancelar.onPressed, isNull);
        expect(reagendar.onPressed, isNull);
        expect(
          find.text(
            'Solo puedes cancelar o reagendar hasta 4 horas antes de tu cita.',
          ),
          findsOneWidget,
        );

        expect(find.text('Historial de Citas'), findsOneWidget);
        expect(find.textContaining('HC-HIS1'), findsOneWidget);
        expect(find.textContaining('HC-HIS2'), findsOneWidget);
        expect(find.text('Realizada'), findsOneWidget);
        expect(find.text('Cancelada'), findsOneWidget);
      },
    );

    testWidgets('Con la cita a más de 4 horas habilita los botones',
        (tester) async {
      final citas = [
        crear(
          'ACT2',
          estado: 'activa',
          fecha: '2026-12-10',
          horaInicio: '18:00',
          horaFin: '19:00',
          fechaReserva: '2026-12-01T09:00:00.000',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: MisCitasScreen(citasStream: Stream.value(citas), ahora: ahora),
        ),
      );
      await tester.pumpAndSettle();

      final cancelar = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Cancelar'),
      );
      final reagendar = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Reagendar'),
      );
      expect(cancelar.onPressed, isNotNull);
      expect(reagendar.onPressed, isNotNull);
    });
  });
}

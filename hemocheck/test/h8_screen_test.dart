import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hemocheck/screens/requisitos_screen.dart';

void main() {
  testWidgets('muestra banner, requisitos y motivos de diferimiento sin sesión',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: RequisitosScreen()));

    // Banner informativo y primer requisito
    expect(find.textContaining('solo informativa'), findsOneWidget);
    expect(find.text('Peso mínimo'), findsOneWidget);

    // Cambiar a la pestaña de motivos de diferimiento
    await tester.tap(find.text('Motivos de diferimiento'));
    await tester.pumpAndSettle();

    expect(find.text('Viajes recientes'), findsOneWidget);
  });
}
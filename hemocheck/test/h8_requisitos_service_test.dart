import 'package:flutter_test/flutter_test.dart';
import 'package:hemocheck/services/requisitos_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';

void main() {
  final service = RequisitosService();

  test('requisitos básicos: solo esMotivoDiferimiento == false y no vacía', () {
    final lista = service.obtenerRequisitosBasicos();
    expect(lista, isNotEmpty);
    expect(lista.every((r) => !r.esMotivoDiferimiento), isTrue);
  });

  test('motivos de diferimiento: solo esMotivoDiferimiento == true y no vacía',
      () {
    final lista = service.obtenerMotivosDiferimiento();
    expect(lista, isNotEmpty);
    expect(lista.every((r) => r.esMotivoDiferimiento), isTrue);
  });

  test('buscar filtra por texto y sin texto devuelve todo', () {
    expect(service.buscar('peso').map((r) => r.id), contains('REQ-2'));
    expect(service.buscar('').length, RequisitosService.catalogoBase.length);
  });

  test('cargarDesdeFirestore reemplaza el catálogo base', () async {
    final db = FakeFirebaseFirestore();
    await db.collection('requisitos').doc('REQ-X').set({
      'titulo': 'Requisito de prueba',
      'descripcion': 'Solo en Firestore',
      'esMotivoDiferimiento': false,
    });

    final service = RequisitosService(firestore: db);
    await service.cargarDesdeFirestore();

    expect(service.obtenerRequisitosBasicos().map((r) => r.id), ['REQ-X']);
  });

  test('con colección vacía se mantiene el catálogo base', () async {
    final service = RequisitosService(firestore: FakeFirebaseFirestore());
    await service.cargarDesdeFirestore();

    expect(service.buscar('').length, RequisitosService.catalogoBase.length);
  });
}
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hemocheck/models/requisito_elegibilidad.dart';

class RequisitosService {
  
  RequisitosService({
    List<RequisitoElegibilidad>? catalogo,
    FirebaseFirestore? firestore,
  })  : _catalogo = catalogo ?? catalogoBase,
        _firestore = firestore;

  List<RequisitoElegibilidad> _catalogo;
  final FirebaseFirestore? _firestore;

  static const List<RequisitoElegibilidad> catalogoBase = [
    RequisitoElegibilidad(
      id: 'REQ-1',
      titulo: 'Edad permitida',
      descripcion:
          'Tener entre 18 y 70 años, o 17 años con autorización presencial de uno de los padres.',
      esMotivoDiferimiento: false,
    ),
    RequisitoElegibilidad(
      id: 'REQ-2',
      titulo: 'Peso mínimo',
      descripcion: 'Pesar al menos 50 kg al momento de la evaluación.',
      esMotivoDiferimiento: false,
    ),
    RequisitoElegibilidad(
      id: 'REQ-3',
      titulo: 'Preparación previa',
      descripcion:
          'Dormir al menos 5 horas, haber comido en las últimas 5 horas y portar cédula de identidad.',
      esMotivoDiferimiento: false,
    ),
    RequisitoElegibilidad(
      id: 'DIF-1',
      titulo: 'Viajes recientes',
      descripcion:
          'Haber viajado fuera de Chile o a Isla de Pascua en los últimos 12 meses (requiere evaluación).',
      esMotivoDiferimiento: true,
    ),
    RequisitoElegibilidad(
      id: 'DIF-2',
      titulo: 'Infecciones transmisibles',
      descripcion:
          'Antecedente de sífilis, Hepatitis B o C, VIH, o pareja con VIH.',
      esMotivoDiferimiento: true,
    ),
  ];

  /// Si la colección 'requisitos' tiene documentos, reemplaza el catálogo base.
  /// Si está vacía o falla la lectura, se mantiene el catálogo actual.
  Future<void> cargarDesdeFirestore() async {
    final db = _firestore;
    if (db == null) return;
    try {
      final snap = await db.collection('requisitos').get();
      if (snap.docs.isEmpty) return;
      final lista = snap.docs.map((d) {
        final data = d.data();
        return RequisitoElegibilidad(
          id: d.id,
          titulo: data['titulo'] as String? ?? '',
          descripcion: data['descripcion'] as String? ?? '',
          esMotivoDiferimiento: data['esMotivoDiferimiento'] as bool? ?? false,
        );
      }).toList()
        ..sort((a, b) => a.id.compareTo(b.id));
      _catalogo = lista;
    } catch (_) {
      // Sin conexión o sin permisos se queda con el catálogo base
    }
  }

  List<RequisitoElegibilidad> obtenerRequisitosBasicos() => _catalogo.where((r) => !r.esMotivoDiferimiento).toList();

  List<RequisitoElegibilidad> obtenerMotivosDiferimiento() => _catalogo.where((r) => r.esMotivoDiferimiento).toList();

  /// Filtro simple por texto en título o descripción (sin distinguir mayúsculas).
  List<RequisitoElegibilidad> buscar(String consulta) {
    final q = consulta.trim().toLowerCase();

    if (q.isEmpty) return List.of(_catalogo);

    return _catalogo.where((r) => r.titulo.toLowerCase().contains(q) || r.descripcion.toLowerCase().contains(q)).toList();
  }
}
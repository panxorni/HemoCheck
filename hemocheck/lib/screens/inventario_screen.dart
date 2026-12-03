import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hemocheck/models/evaluacion.dart';
import 'package:hemocheck/models/resumen_inventario.dart';
import 'package:hemocheck/models/sede.dart';
import 'package:hemocheck/models/unidad_sangre.dart';
import 'package:hemocheck/services/inventario_service.dart';

import '../services/auth_service.dart';

/// Pantalla del Gestor de Inventario que muestra el stock disponible por sede
/// y tipo de sangre, actualizado en tiempo real desde Firestore (RNF-04).
///
/// Las unidades vencidas se descartan mediante [InventarioService] y no se
/// cuentan en el stock (RF-22).
class InventarioScreen extends StatefulWidget {
  /// Crea una instancia de [InventarioScreen].
  ///
  /// Todos los parámetros son opcionales: en producción se consulta la
  /// colección `unidades_sangre`; en pruebas se inyecta [unidadesStream].
  const InventarioScreen({
    super.key,
    this.inventarioService = const InventarioService(),
    this.rolUsuario = 'gestor_inventario',
    this.nombresSedes,
    this.unidadesStream,
    this.firestore,
    this.fechaReferencia,
    this.usuarioId,
  });

  /// Servicio de dominio que valida el rol y agrupa el stock disponible.
  final InventarioService inventarioService;

  /// Rol del usuario autenticado (validado por [InventarioService]).
  final String rolUsuario;

  /// Mapa opcional `sedeId -> nombre`; por defecto usa [Sede.sedesDisponibles].
  final Map<String, String>? nombresSedes;

  /// Flujo opcional de unidades de sangre, útil para pruebas sin Firebase.
  final Stream<List<UnidadSangre>>? unidadesStream;

  /// Instancia de Firestore inyectable; se obtiene de forma diferida.
  final FirebaseFirestore? firestore;

  /// Fecha de referencia opcional para evaluar vencimientos de forma determinista.
  final DateTime? fechaReferencia;

  /// Identificador del gestor al que se dirige la alerta de vencimiento.
  final String? usuarioId;

  @override
  State<InventarioScreen> createState() => _InventarioScreenState();
}

class _InventarioScreenState extends State<InventarioScreen> {
  late final Map<String, String> _nombresSedes;
  late final Stream<List<UnidadSangre>> _stream;

  /// `null` representa la opción "Todas las sedes".
  String? _sedeSeleccionada;

  @override
  void initState() {
    super.initState();
    _nombresSedes = widget.nombresSedes ??
        {for (final sede in Sede.sedesDisponibles) sede.id: sede.nombre};
    _stream = widget.unidadesStream ?? _streamDesdeFirestore();
  }

  /// Escucha en tiempo real la colección `unidades_sangre`.
  Stream<List<UnidadSangre>> _streamDesdeFirestore() {
    final db = widget.firestore ?? FirebaseFirestore.instance;
    return db.collection('unidades_sangre').snapshots().map(
          (snapshot) => snapshot.docs.map((doc) {
            final datos = Map<String, dynamic>.from(doc.data());
            datos['codigoBolsa'] ??= doc.id;
            return UnidadSangre.fromJson(datos);
          }).toList(),
        );
  }

  /// Identificador del gestor, sin fallar si Firebase Auth no está inicializado.
  String _resolverUsuarioId() {
    if (widget.usuarioId != null && widget.usuarioId!.trim().isNotEmpty) {
      return widget.usuarioId!;
    }
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? 'gestor_sin_sesion';
    } catch (_) {
      return 'gestor_sin_sesion';
    }
  }

  /// Devuelve la etiqueta clínica legible para un [TipoSangre].
  String _etiquetaTipoSangre(TipoSangre tipo) {
    switch (tipo) {
      case TipoSangre.aPos:
        return 'A+';
      case TipoSangre.aNeg:
        return 'A-';
      case TipoSangre.bPos:
        return 'B+';
      case TipoSangre.bNeg:
        return 'B-';
      case TipoSangre.abPos:
        return 'AB+';
      case TipoSangre.abNeg:
        return 'AB-';
      case TipoSangre.oPos:
        return 'O+';
      case TipoSangre.oNeg:
        return 'O-';
    }
  }

  /// Construye la tarjeta de resumen de una sede.
  Widget _buildTarjetaSede(ResumenStockSede resumen) {
    final tipos = TipoSangre.values
        .where((tipo) => (resumen.conteoPorTipo[tipo] ?? 0) > 0)
        .toList();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.location_on, color: Colors.red),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    resumen.nombreSede,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                Text(
                  '${resumen.totalDisponible} disponibles',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: tipos
                  .map(
                    (tipo) => Chip(
                      label: Text(
                        '${_etiquetaTipoSangre(tipo)}: ${resumen.conteoPorTipo[tipo]}',
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVacio() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('No hay unidades disponibles en inventario.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Inventario - HemoCheck'), actions: [
        IconButton(
          icon: const Icon(Icons.logout),
          tooltip: 'Cerrar sesión',
          onPressed: () async {
            await AuthService().cerrarSesion();
            if (!context.mounted) return;
            Navigator.pushNamedAndRemoveUntil(context, '/login', (r) => false);
          },
        ),
      ],),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButton<String?>(
              value: _sedeSeleccionada,
              isExpanded: true,
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Todas las sedes'),
                ),
                ..._nombresSedes.entries.map(
                  (e) => DropdownMenuItem<String?>(
                    value: e.key,
                    child: Text(e.value),
                  ),
                ),
              ],
              onChanged: (valor) => setState(() => _sedeSeleccionada = valor),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: StreamBuilder<List<UnidadSangre>>(
                stream: _stream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Center(
                      child: Text('No se pudo consultar el inventario.'),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  List<ResumenStockSede> resumenes;
                  try {
                    resumenes = widget.inventarioService.agruparStockDisponible(
                      rolUsuario: widget.rolUsuario,
                      unidades: snapshot.data!,
                      nombresSedes: _nombresSedes,
                      hoy: widget.fechaReferencia,
                    );
                  } on InventarioException catch (_) {
                    return const Center(
                      child: Text('No tienes permisos para ver el inventario.'),
                    );
                  }

                  if (_sedeSeleccionada != null) {
                    resumenes = resumenes
                        .where((r) => r.sedeId == _sedeSeleccionada)
                        .toList();
                  }
                  resumenes = resumenes
                      .where((r) => r.totalDisponible > 0)
                      .toList();

                  // Alerta de unidades que vencen en 7 días o menos (RF-27, CU-21)
                  final alerta = widget.inventarioService.generarAlertaGestor(
                    gestorId: _resolverUsuarioId(),
                    stock: snapshot.data!,
                    hoy: widget.fechaReferencia,
                  );

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (alerta != null)
                        Card(
                          color: Colors.amber.shade100,
                          margin: const EdgeInsets.only(bottom: 12),
                          child: ListTile(
                            leading: const Icon(
                              Icons.warning_amber_rounded,
                              color: Colors.deepOrange,
                            ),
                            title: Text(
                              alerta.mensaje,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              'Bolsas: ${alerta.codigosUnidades.join(", ")}',
                            ),
                          ),
                        ),
                      Expanded(
                        child: resumenes.isEmpty
                            ? _buildVacio()
                            : ListView(
                                children:
                                    resumenes.map(_buildTarjetaSede).toList(),
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

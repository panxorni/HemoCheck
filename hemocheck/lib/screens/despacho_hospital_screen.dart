import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hemocheck/models/evaluacion.dart';
import 'package:hemocheck/models/sede.dart';
import 'package:hemocheck/models/solicitud_hospital.dart';
import 'package:hemocheck/models/unidad_sangre.dart';
import 'package:hemocheck/services/despacho_service.dart';
import 'package:hemocheck/utils/despacho_validators.dart';

import '../services/auth_service.dart';

/// Función auxiliar para obtener el stock global de unidades de sangre.
///
/// En producción consulta la colección `unidades_sangre` en Firestore; en
/// pruebas de widgets permite inyectar una lista simulada en memoria.
typedef ObtenerUnidadesCallback = Future<List<UnidadSangre>> Function();

/// Función auxiliar para persistir de forma atómica el resultado de un despacho.
///
/// En producción ejecuta un [WriteBatch] de Firestore; en pruebas de widgets
/// permite interceptar la persistencia sin inicializar Firebase.
typedef PersistirDespachoCallback =
    Future<void> Function(ResultadoDespacho resultado);

/// Pantalla del Gestor de Inventario para registrar solicitudes hospitalarias,
/// revisar la propuesta priorizada por fecha de vencimiento (FEFO) y confirmar
/// el despacho atómico de unidades de sangre (RF-24, RF-25, RF-26, RNF-07).
class DespachoHospitalScreen extends StatefulWidget {
  /// Crea una instancia de [DespachoHospitalScreen].
  ///
  /// Todos los parámetros son opcionales para facilitar tanto el enrutamiento
  /// directo en producción como la inyección de dependencias en pruebas.
  const DespachoHospitalScreen({
    super.key,
    this.despachoService = const DespachoService(),
    this.hospitales,
    this.nombresSedes,
    this.rolUsuario = 'gestor_inventario',
    this.usuarioId,
    this.firestore,
    this.obtenerUnidades,
    this.persistirDespacho,
    this.fechaReferencia,
  });

  /// Catálogo base de hospitales solicitantes mientras no exista una colección
  /// administrable de hospitales en Firestore.
  static const List<Hospital> hospitalesPorDefecto = [
    Hospital(
      id: 'HOSP-01',
      nombre: 'Hospital Regional de Concepción',
      direccion: 'San Martín 1436, Concepción',
      telefono: '+56412722500',
    ),
    Hospital(
      id: 'HOSP-02',
      nombre: 'Hospital Las Higueras',
      direccion: 'Alto Horno 777, Talcahuano',
      telefono: '+56412687000',
    ),
    Hospital(
      id: 'HOSP-03',
      nombre: 'Hospital Clínico del Sur',
      direccion: 'Cardenio Avello 36, Concepción',
      telefono: '+56412127900',
    ),
  ];

  /// Servicio de dominio que aplica priorización FEFO y validación de despacho.
  final DespachoService despachoService;

  /// Listado de hospitales disponibles para seleccionar en la solicitud.
  final List<Hospital>? hospitales;

  /// Mapa opcional `sedeId -> nombre` para desplegar el origen de cada bolsa.
  final Map<String, String>? nombresSedes;

  /// Rol del usuario autenticado (validado por [DespachoService] según RNF-05).
  final String rolUsuario;

  /// Identificador del gestor que confirma el despacho (trazabilidad RNF-07).
  final String? usuarioId;

  /// Instancia de Firestore inyectable; en producción se obtiene de forma diferida.
  final FirebaseFirestore? firestore;

  /// Estrategia opcional para cargar las unidades del inventario global.
  final ObtenerUnidadesCallback? obtenerUnidades;

  /// Estrategia opcional para persistir atómicamente el despacho confirmado.
  final PersistirDespachoCallback? persistirDespacho;

  /// Fecha de referencia opcional para evaluaciones deterministas en pruebas.
  final DateTime? fechaReferencia;

  @override
  State<DespachoHospitalScreen> createState() => _DespachoHospitalScreenState();
}

class _DespachoHospitalScreenState extends State<DespachoHospitalScreen> {
  final _formKey = GlobalKey<FormState>();
  final _cantidadCtrl = TextEditingController();

  late final List<Hospital> _hospitales;
  late final Map<String, String> _nombresSedes;

  Hospital? _hospitalSeleccionado;
  TipoSangre? _tipoSangreSeleccionado;
  SolicitudHospital? _solicitudActual;
  List<UnidadSangre> _unidadesSugeridas = const [];

  bool _busquedaRealizada = false;
  bool _cargando = false;

  FirebaseFirestore get _firestore =>
      widget.firestore ?? FirebaseFirestore.instance;

  @override
  void initState() {
    super.initState();
    _hospitales = widget.hospitales ?? DespachoHospitalScreen.hospitalesPorDefecto;
    _nombresSedes = widget.nombresSedes ??
        {
          for (final sede in Sede.sedesDisponibles) sede.id: sede.nombre,
        };
    if (_hospitales.isNotEmpty) {
      _hospitalSeleccionado = _hospitales.first;
    }
    _tipoSangreSeleccionado = TipoSangre.oPos;
  }

  @override
  void dispose() {
    _cantidadCtrl.dispose();
    super.dispose();
  }

  /// Obtiene el identificador del gestor autenticado sin fallar si Firebase
  /// Auth no está inicializado en entorno de pruebas.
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

  /// Devuelve el texto descriptivo del estado de una [SolicitudHospital].
  String _etiquetaEstadoSolicitud(EstadoSolicitud estado) {
    switch (estado) {
      case EstadoSolicitud.pendiente:
        return 'Pendiente';
      case EstadoSolicitud.atendidaParcial:
        return 'Atendida parcial';
      case EstadoSolicitud.atendida:
        return 'Atendida';
    }
  }

  /// Formatea una fecha como `DD-MM-AAAA`.
  String _formatoFecha(DateTime fecha) {
    final d = fecha.day.toString().padLeft(2, '0');
    final m = fecha.month.toString().padLeft(2, '0');
    return '$d-$m-${fecha.year}';
  }

  /// Muestra un mensaje emergente en la parte inferior de la pantalla.
  void _mostrarSnack(String mensaje, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(mensaje),
          backgroundColor: error ? Theme.of(context).colorScheme.error : null,
        ),
      );
  }

  /// Limpia la propuesta vigente cuando el gestor modifica los parámetros
  /// de la solicitud para evitar confirmar un despacho desactualizado.
  void _limpiarPropuesta() {
    if (!_busquedaRealizada && _unidadesSugeridas.isEmpty) return;
    _solicitudActual = null;
    _unidadesSugeridas = const [];
    _busquedaRealizada = false;
  }

  /// Carga todas las unidades almacenadas en la colección `unidades_sangre`.
  Future<List<UnidadSangre>> _cargarUnidadesDesdeFirestore() async {
    final snapshot = await _firestore.collection('unidades_sangre').get();
    return snapshot.docs.map((doc) {
      final datos = Map<String, dynamic>.from(doc.data());
      datos['codigoBolsa'] ??= doc.id;
      return UnidadSangre.fromJson(datos);
    }).toList();
  }

  /// Persiste de manera atómica la solicitud actualizada, el despacho, el
  /// cambio de estado de cada bolsa a `despachada` y la entrada de bitácora
  /// mediante un [WriteBatch] de Firestore (RF-26, RNF-07).
  Future<void> _persistirEnFirestoreAtomicamente(
    ResultadoDespacho resultado,
  ) async {
    final batch = _firestore.batch();

    final solicitudRef = _firestore
        .collection('solicitudes_hospital')
        .doc(resultado.solicitudActualizada.id);
    final despachoRef =
        _firestore.collection('despachos').doc(resultado.despacho.id);
    final bitacoraRef = _firestore.collection('bitacora').doc();

    batch.set(solicitudRef, resultado.solicitudActualizada.toJson());
    batch.set(despachoRef, resultado.despacho.toJson());

    for (final unidad in resultado.unidadesActualizadas) {
      final unidadRef =
          _firestore.collection('unidades_sangre').doc(unidad.codigoBolsa);
      batch.update(unidadRef, {'estado': EstadoUnidad.despachada.name});
    }

    batch.set(bitacoraRef, resultado.bitacora);

    await batch.commit();
  }

  /// Valida el formulario de nueva solicitud y consulta las unidades sugeridas
  /// ordenadas por caducidad más próxima mediante [DespachoService] (RF-24, RF-25).
  Future<void> _buscarUnidadesSugeridas() async {
    if (!_formKey.currentState!.validate()) {
      setState(() {
        _limpiarPropuesta();
      });
      return;
    }

    final hospital = _hospitalSeleccionado!;
    final tipoSangre = _tipoSangreSeleccionado!;
    final cantidad = int.parse(_cantidadCtrl.text.trim());
    final ahora = widget.fechaReferencia ?? DateTime.now();

    final solicitud = SolicitudHospital(
      id: 'SOL-${ahora.millisecondsSinceEpoch}',
      hospitalId: hospital.id,
      gestorId: _resolverUsuarioId(),
      fecha: ahora,
      tipoSangre: tipoSangre,
      cantidadRequerida: cantidad,
    );

    setState(() => _cargando = true);
    try {
      final stockGlobal = widget.obtenerUnidades != null
          ? await widget.obtenerUnidades!()
          : await _cargarUnidadesDesdeFirestore();

      final sugeridas = widget.despachoService.proponerUnidadesParaSolicitud(
        rolUsuario: widget.rolUsuario,
        solicitud: solicitud,
        unidades: stockGlobal,
        hoy: ahora,
      );

      if (!mounted) return;
      setState(() {
        _solicitudActual = solicitud;
        _unidadesSugeridas = sugeridas;
        _busquedaRealizada = true;
      });
    } on DespachoException catch (e) {
      if (!mounted) return;
      setState(_limpiarPropuesta);
      _mostrarSnack(e.mensaje, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(_limpiarPropuesta);
      _mostrarSnack(
        'No se pudo consultar el inventario de unidades.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// Confirma el despacho de las unidades propuestas, ejecuta la escritura
  /// atómica en Firestore y despliega el diálogo resumen (RF-26, RNF-07).
  Future<void> _confirmarDespacho() async {
    final solicitud = _solicitudActual;
    if (solicitud == null || _unidadesSugeridas.isEmpty) return;

    setState(() => _cargando = true);
    try {
      final resultado = widget.despachoService.confirmarDespacho(
        rolUsuario: widget.rolUsuario,
        usuarioId: _resolverUsuarioId(),
        solicitud: solicitud,
        unidades: _unidadesSugeridas,
        fechaHora: widget.fechaReferencia,
      );

      if (widget.persistirDespacho != null) {
        await widget.persistirDespacho!(resultado);
      } else {
        await _persistirEnFirestoreAtomicamente(resultado);
      }

      if (!mounted) return;
      setState(() => _cargando = false);

      final nombreHospital = _hospitalSeleccionado?.nombre ?? solicitud.hospitalId;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Despacho confirmado'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ID Despacho: ${resultado.despacho.id}'),
                const SizedBox(height: 6),
                Text('Hospital: $nombreHospital'),
                Text(
                  'Tipo de sangre: ${_etiquetaTipoSangre(resultado.solicitudActualizada.tipoSangre)}',
                ),
                Text(
                  'Unidades despachadas: ${resultado.despacho.codigosBolsas.length} de ${resultado.solicitudActualizada.cantidadRequerida}',
                ),
                Text(
                  'Estado solicitud: ${_etiquetaEstadoSolicitud(resultado.solicitudActualizada.estado)}',
                ),
                const SizedBox(height: 10),
                const Text(
                  'Bolsas despachadas:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                ...resultado.despacho.codigosBolsas.map(
                  (codigo) => Text('• $codigo'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Aceptar'),
            ),
          ],
        ),
      );

      if (!mounted) return;
      setState(() {
        _limpiarPropuesta();
        _cantidadCtrl.clear();
      });
    } on DespachoException catch (e) {
      if (!mounted) return;
      _mostrarSnack(e.mensaje, error: true);
    } catch (_) {
      if (!mounted) return;
      _mostrarSnack(
        'No se pudo confirmar el despacho. Se revirtieron los cambios.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// Construye la tarjeta visual de una unidad sugerida en la propuesta FEFO.
  ///
  /// Cuando [esMasProxima] es `true`, destaca la bolsa visualmente como la
  /// unidad de mayor prioridad por proximidad de caducidad.
  Widget _buildUnidadPropuestaTile(UnidadSangre unidad, {required bool esMasProxima}) {
    final nombreSede = _nombresSedes[unidad.sedeId] ?? unidad.sedeId;
    final fechaVence = _formatoFecha(unidad.fechaVencimiento);

    return Card(
      color: esMasProxima ? Colors.red.shade50 : null,
      shape: esMasProxima
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Colors.red, width: 1.5),
            )
          : null,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          Icons.local_shipping,
          color: esMasProxima ? Colors.red.shade700 : Colors.red,
        ),
        title: Text(
          '${unidad.codigoBolsa} (${_etiquetaTipoSangre(unidad.tipoSangre)})',
          style: TextStyle(
            fontWeight: esMasProxima ? FontWeight.bold : FontWeight.w500,
          ),
        ),
        subtitle: Text('Sede: $nombreSede · Vence: $fechaVence'),
        trailing: esMasProxima
            ? const Chip(
                label: Text(
                  'Más próxima',
                  style: TextStyle(fontSize: 12, color: Colors.white),
                ),
                backgroundColor: Colors.red,
                visualDensity: VisualDensity.compact,
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final solicitud = _solicitudActual;
    final esDespachoParcial = solicitud != null &&
        _unidadesSugeridas.isNotEmpty &&
        _unidadesSugeridas.length < solicitud.cantidadRequerida;
    final puedeConfirmar =
        !_cargando && solicitud != null && _unidadesSugeridas.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Despacho a Hospitales - HemoCheck'),
        actions: [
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
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Sección 1: Nueva Solicitud (RF-24)
            Text(
              '1. Nueva Solicitud',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<Hospital>(
                    initialValue: _hospitalSeleccionado,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Hospital solicitante',
                      border: OutlineInputBorder(),
                    ),
                    items: _hospitales
                        .map(
                          (hospital) => DropdownMenuItem<Hospital>(
                            value: hospital,
                            child: Text(
                              hospital.nombre,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    validator: (value) =>
                        value == null ? 'Selecciona un hospital' : null,
                    onChanged: _cargando
                        ? null
                        : (hospital) {
                            setState(() {
                              _hospitalSeleccionado = hospital;
                              _limpiarPropuesta();
                            });
                          },
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<TipoSangre>(
                    initialValue: _tipoSangreSeleccionado,
                    decoration: const InputDecoration(
                      labelText: 'Tipo de sangre',
                      border: OutlineInputBorder(),
                    ),
                    items: TipoSangre.values
                        .map(
                          (tipo) => DropdownMenuItem<TipoSangre>(
                            value: tipo,
                            child: Text(_etiquetaTipoSangre(tipo)),
                          ),
                        )
                        .toList(),
                    validator: (value) =>
                        value == null ? 'Selecciona el tipo de sangre' : null,
                    onChanged: _cargando
                        ? null
                        : (tipo) {
                            setState(() {
                              _tipoSangreSeleccionado = tipo;
                              _limpiarPropuesta();
                            });
                          },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _cantidadCtrl,
                    enabled: !_cargando,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Cantidad requerida',
                      hintText: 'Ej: 3',
                      border: OutlineInputBorder(),
                    ),
                    validator: DespachoValidators.validateCantidadRequerida,
                    onChanged: (_) => setState(_limpiarPropuesta),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _cargando ? null : _buscarUnidadesSugeridas,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    icon: const Icon(Icons.search),
                    label: const Text('Buscar unidades sugeridas'),
                  ),
                ],
              ),
            ),

            const Divider(height: 32),

            // Sección 2: Propuesta Priorizada FEFO (RF-25)
            Text(
              '2. Propuesta Priorizada (FEFO)',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            if (esDespachoParcial) ...[
              Card(
                color: Colors.amber.shade100,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.deepOrange,
                  ),
                  title: const Text(
                    'Aviso de despacho parcial',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    'Solo hay ${_unidadesSugeridas.length} de ${solicitud.cantidadRequerida} unidades disponibles. La solicitud quedará en estado Atendida parcial.',
                  ),
                ),
              ),
            ],
            if (!_busquedaRealizada)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Completa la solicitud y presiona "Buscar unidades sugeridas" para ver la propuesta ordenada por fecha de vencimiento.',
                  ),
                ),
              )
            else if (_unidadesSugeridas.isEmpty)
              Card(
                color: Colors.red.shade50,
                child: const ListTile(
                  leading: Icon(Icons.inventory_2_outlined, color: Colors.red),
                  title: Text('Sin stock disponible'),
                  subtitle: Text(
                    'No hay unidades vigentes del tipo de sangre solicitado en ninguna sede.',
                  ),
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _unidadesSugeridas.length,
                itemBuilder: (context, index) => _buildUnidadPropuestaTile(
                  _unidadesSugeridas[index],
                  esMasProxima: index == 0,
                ),
              ),

            const Divider(height: 32),

            // Sección 3: Confirmación de Despacho (RF-26, RNF-07)
            Text(
              '3. Confirmación',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: puedeConfirmar ? _confirmarDespacho : null,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 50),
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              icon: _cargando
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline),
              label: const Text('Confirmar Despacho'),
            ),
          ],
        ),
      ),
    );
  }
}
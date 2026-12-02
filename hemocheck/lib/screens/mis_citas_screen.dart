import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hemocheck/models/bloque_horario.dart';
import 'package:hemocheck/models/cita.dart';
import 'package:hemocheck/models/sede.dart';
import 'package:hemocheck/services/citas_service.dart';
import 'package:hemocheck/utils/cita_tiempo_validators.dart';

/// Datos de una cita del donante tal como se muestran en [MisCitasScreen].
///
/// En Firestore la cita (colección `citas`) guarda además el código de reserva,
/// la fecha y el horario del bloque, que el modelo [Cita] no incluye.
class CitaVista {
  const CitaVista({
    required this.id,
    required this.codigoReserva,
    required this.sedeId,
    required this.bloqueId,
    required this.fecha,
    required this.horaInicio,
    required this.horaFin,
    required this.fechaReserva,
    this.estado = Cita.estadoActiva,
  });

  final String id;
  final String codigoReserva;
  final String sedeId;
  final String bloqueId;

  /// Fecha del bloque (AAAA-MM-DD).
  final String fecha;

  /// Hora de inicio y término del bloque (HH:mm).
  final String horaInicio;
  final String horaFin;

  /// Fecha de creación de la cita en formato texto ordenable.
  final String fechaReserva;

  /// `activa`, `cancelada`, `realizada` o `no_asistio`.
  final String estado;

  /// Convierte un documento de la colección `citas` en una [CitaVista].
  factory CitaVista.desdeFirestore(String id, Map<String, dynamic> datos) {
    final reserva = datos['fechaReserva'];
    final fechaReserva = reserva is Timestamp
        ? reserva.toDate().toIso8601String()
        : (reserva?.toString() ?? '');
    return CitaVista(
      id: id,
      codigoReserva: datos['codigoReserva'] as String? ?? id,
      sedeId: datos['sedeId'] as String? ?? '',
      bloqueId: datos['bloqueId'] as String? ?? '',
      fecha: datos['fecha'] as String? ?? '',
      horaInicio: datos['horaInicio'] as String? ?? '',
      horaFin: datos['horaFin'] as String? ?? '',
      fechaReserva: fechaReserva,
      estado: datos['estado'] as String? ?? Cita.estadoActiva,
    );
  }

  /// Versión simplificada usada por [CitasService.separarCitas].
  Cita aCita(String donanteId) => Cita(
        id: id,
        donanteId: donanteId,
        sedeId: sedeId,
        bloqueId: bloqueId,
        fechaReserva: fechaReserva,
        estado: estado,
      );
}

/// Cancela la cita activa del donante.
typedef CancelarCitaCallback = Future<void> Function(CitaVista cita);

/// Mueve la cita activa a [destino].
typedef ReagendarCitaCallback = Future<void> Function(
  CitaVista cita,
  BloqueHorario destino,
);

/// Obtiene los bloques horarios entre los que se puede reagendar.
typedef ObtenerBloquesCallback = Future<List<BloqueHorario>> Function();

/// Pantalla del donante para ver su cita activa, cancelarla o reagendarla
/// (respetando la regla de 4 horas) y revisar su historial (HU9).
class MisCitasScreen extends StatefulWidget {
  /// Todos los parámetros son opcionales: en producción se usa Firebase y
  /// en pruebas de widgets se inyectan [citasStream] y los callbacks.
  const MisCitasScreen({
    super.key,
    this.citasStream,
    this.cancelarCita,
    this.reagendarCita,
    this.obtenerBloques,
    this.ahora,
  });

  /// Flujo de citas del donante (por defecto, colección `citas` en Firestore).
  final Stream<List<CitaVista>>? citasStream;

  /// Estrategia para cancelar (por defecto, [CitasService.cancelar]).
  final CancelarCitaCallback? cancelarCita;

  /// Estrategia para reagendar (por defecto, [CitasService.reagendar]).
  final ReagendarCitaCallback? reagendarCita;

  /// Estrategia para listar bloques destino (por defecto, Firestore).
  final ObtenerBloquesCallback? obtenerBloques;

  /// Hora de referencia para la regla de 4 horas (pruebas deterministas).
  final DateTime? ahora;

  @override
  State<MisCitasScreen> createState() => _MisCitasScreenState();
}

class _MisCitasScreenState extends State<MisCitasScreen> {
  late final Stream<List<CitaVista>> _stream;
  CitasService? _citasService;

  @override
  void initState() {
    super.initState();
    _stream = widget.citasStream ?? _streamDesdeFirestore();
  }

  CitasService get _servicio => _citasService ??= CitasService();

  // Seguro en pruebas: si Firebase no está inicializado devuelve ''.
  String get _donanteId {
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? '';
    } catch (_) {
      return '';
    }
  }

  String get _identificador {
    final usuario = FirebaseAuth.instance.currentUser;
    return usuario?.displayName ?? usuario?.email ?? 'Donante Anónimo';
  }

  Stream<List<CitaVista>> _streamDesdeFirestore() {
    return FirebaseFirestore.instance
        .collection('citas')
        .where('uid', isEqualTo: _donanteId)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => CitaVista.desdeFirestore(doc.id, doc.data()))
              .toList(),
        );
  }

  String _nombreSede(String sedeId) {
    for (final sede in Sede.sedesDisponibles) {
      if (sede.id == sedeId) return sede.nombre;
    }
    return sedeId;
  }

  bool _puedeModificar(CitaVista cita) {
    final inicio = CitaTiempoValidators.inicioDeBloque(
      cita.fecha,
      cita.horaInicio,
    );
    if (inicio == null) return true;
    return CitaTiempoValidators.puedeModificar(inicio, ahora: widget.ahora);
  }

  void _mostrarSnack(String mensaje, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(mensaje),
          backgroundColor: error ? Colors.red : null,
        ),
      );
  }

  Future<void> _confirmarCancelacion(CitaVista cita) async {
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancelar cita'),
        content: const Text(
          '¿Seguro que quieres cancelar tu cita? El cupo quedará libre para otros donantes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Volver'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;

    try {
      if (widget.cancelarCita != null) {
        await widget.cancelarCita!(cita);
      } else {
        await _servicio.cancelar(
          donanteId: _donanteId,
          identificador: _identificador,
          sedeId: cita.sedeId,
          bloqueId: cita.bloqueId,
          ahora: widget.ahora,
        );
      }
      _mostrarSnack('Cita cancelada. El cupo ha sido liberado.');
    } on CitaException catch (e) {
      _mostrarSnack(e.mensaje, error: true);
    }
  }

  Future<List<BloqueHorario>> _bloquesDesdeFirestore() async {
    final bloques = <BloqueHorario>[];
    for (final sede in Sede.sedesDisponibles) {
      final snap = await FirebaseFirestore.instance
          .collection('sedes')
          .doc(sede.id)
          .collection('horarios')
          .get();
      for (final doc in snap.docs) {
        final datos = doc.data();
        datos['id'] = doc.id;
        datos['sedeId'] = sede.id;
        bloques.add(BloqueHorario.fromJson(datos));
      }
    }
    return bloques;
  }

  Future<void> _abrirSelectorReagendar(CitaVista cita) async {
    final obtener = widget.obtenerBloques ?? _bloquesDesdeFirestore;
    final destino = await showModalBottomSheet<BloqueHorario>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: FutureBuilder<List<BloqueHorario>>(
          future: obtener(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const SizedBox(
                height: 160,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return const SizedBox(
                height: 160,
                child: Center(child: Text('No se pudieron cargar los horarios.')),
              );
            }
            final opciones = (snapshot.data ?? [])
                .where(
                  (b) =>
                      !b.cerrado &&
                      b.tieneCapacidad &&
                      !(b.sedeId == cita.sedeId && b.id == cita.bloqueId),
                )
                .toList();
            if (opciones.isEmpty) {
              return const SizedBox(
                height: 160,
                child: Center(
                  child: Text('No hay otros horarios con cupo disponible.'),
                ),
              );
            }
            return ListView(
              shrinkWrap: true,
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Elige tu nuevo horario',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                ...opciones.map(
                  (b) => ListTile(
                    leading: const Icon(Icons.event_available),
                    title: Text('${b.fecha} | ${b.horaInicio} - ${b.horaFin}'),
                    subtitle: Text(
                      '${_nombreSede(b.sedeId)} · '
                      '${b.capacidadMaxima - b.reservasActuales} cupos',
                    ),
                    onTap: () => Navigator.pop(sheetContext, b),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
    if (destino == null || !mounted) return;

    try {
      if (widget.reagendarCita != null) {
        await widget.reagendarCita!(cita, destino);
      } else {
        await _servicio.reagendar(
          donanteId: _donanteId,
          identificador: _identificador,
          sedeDestinoId: destino.sedeId,
          bloqueDestinoId: destino.id,
          ahora: widget.ahora,
        );
      }
      _mostrarSnack('Cita reagendada para el ${destino.fecha}.');
    } on CitaException catch (e) {
      _mostrarSnack(e.mensaje, error: true);
    }
  }

  Widget _buildCitaActivaCard(CitaVista cita) {
    final puedeModificar = _puedeModificar(cita);
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Mi Cita Activa',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const SizedBox(height: 12),
            Text(
              'Código: ${cita.codigoReserva}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text('Sede: ${_nombreSede(cita.sedeId)}'),
            Text('Fecha: ${cita.fecha}'),
            Text('Horario: ${cita.horaInicio} - ${cita.horaFin}'),
            const SizedBox(height: 12),
            if (!puedeModificar) ...[
              Text(
                CitaTiempoValidators.validarVentanaModificacion(
                      CitaTiempoValidators.inicioDeBloque(
                        cita.fecha,
                        cita.horaInicio,
                      )!,
                      ahora: widget.ahora,
                    ) ??
                    '',
                style: TextStyle(color: Colors.orange.shade800),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed:
                        puedeModificar ? () => _confirmarCancelacion(cita) : null,
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: puedeModificar
                        ? () => _abrirSelectorReagendar(cita)
                        : null,
                    child: const Text('Reagendar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _etiquetaEstado(String estado) {
    switch (estado) {
      case 'realizada':
        return 'Realizada';
      case 'cancelada':
        return 'Cancelada';
      case 'no_asistio':
        return 'No asistió';
      default:
        return 'Activa';
    }
  }

  Color _colorEstado(String estado) {
    switch (estado) {
      case 'realizada':
        return Colors.green.shade100;
      case 'cancelada':
        return Colors.red.shade100;
      case 'no_asistio':
        return Colors.orange.shade100;
      default:
        return Colors.blue.shade100;
    }
  }

  Widget _buildHistorialTile(CitaVista cita) {
    return Card(
      child: ListTile(
        title: Text('${cita.fecha} | ${cita.horaInicio} - ${cita.horaFin}'),
        subtitle: Text(
          '${_nombreSede(cita.sedeId)} · Código: ${cita.codigoReserva}',
        ),
        trailing: Chip(
          label: Text(_etiquetaEstado(cita.estado)),
          backgroundColor: _colorEstado(cita.estado),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mis Citas - HemoCheck')),
      body: StreamBuilder<List<CitaVista>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('No se pudieron cargar tus citas.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final vistas = {for (final c in snapshot.data!) c.id: c};
          final separadas = CitasService.separarCitas(
            snapshot.data!.map((c) => c.aCita(_donanteId)).toList(),
          );
          final activa = separadas.citaActiva == null
              ? null
              : vistas[separadas.citaActiva!.id];
          final historial =
              separadas.historial.map((c) => vistas[c.id]!).toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (activa != null)
                _buildCitaActivaCard(activa)
              else
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No tienes una cita activa.'),
                  ),
                ),
              const SizedBox(height: 20),
              Text(
                'Historial de Citas',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              if (historial.isEmpty)
                const Text('Aún no tienes citas anteriores.')
              else
                ...historial.map(_buildHistorialTile),
            ],
          );
        },
      ),
    );
  }
}

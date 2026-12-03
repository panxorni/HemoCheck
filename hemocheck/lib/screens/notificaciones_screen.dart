import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hemocheck/models/notificacion.dart';

/// Pantalla que lista las notificaciones del usuario autenticado:
/// confirmaciones de reserva, recordatorios y alertas (RF-05, RF-10, RF-27).
class NotificacionesScreen extends StatefulWidget {
  /// Todos los parámetros son opcionales: en producción se leen las
  /// notificaciones desde Firestore; en pruebas se inyecta [notificacionesStream].
  const NotificacionesScreen({
    super.key,
    this.notificacionesStream,
    this.usuarioId,
  });

  /// Flujo opcional de notificaciones, útil para pruebas sin Firebase.
  final Stream<List<Notificacion>>? notificacionesStream;

  /// Usuario del que se muestran las notificaciones (por defecto, el autenticado).
  final String? usuarioId;

  @override
  State<NotificacionesScreen> createState() => _NotificacionesScreenState();
}

class _NotificacionesScreenState extends State<NotificacionesScreen> {
  late final Stream<List<Notificacion>> _stream;

  @override
  void initState() {
    super.initState();
    _stream = widget.notificacionesStream ?? _streamDesdeFirestore();
  }

  String _resolverUsuarioId() {
    if (widget.usuarioId != null && widget.usuarioId!.trim().isNotEmpty) {
      return widget.usuarioId!;
    }
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? '';
    } catch (_) {
      return '';
    }
  }

  Stream<List<Notificacion>> _streamDesdeFirestore() {
    return FirebaseFirestore.instance
        .collection('notificaciones')
        .where('usuarioId', isEqualTo: _resolverUsuarioId())
        .snapshots()
        .map(
          (snap) => snap.docs.map((doc) {
            final datos = Map<String, dynamic>.from(doc.data());
            datos['id'] ??= doc.id;
            return Notificacion.fromJson(datos);
          }).toList(),
        );
  }

  IconData _icono(TipoNotificacion tipo) {
    switch (tipo) {
      case TipoNotificacion.confirmacion:
        return Icons.check_circle;
      case TipoNotificacion.recordatorio:
        return Icons.alarm;
      case TipoNotificacion.alertaVencimiento:
        return Icons.warning_amber_rounded;
    }
  }

  Color _color(TipoNotificacion tipo) {
    switch (tipo) {
      case TipoNotificacion.confirmacion:
        return Colors.green;
      case TipoNotificacion.recordatorio:
        return Colors.blue;
      case TipoNotificacion.alertaVencimiento:
        return Colors.deepOrange;
    }
  }

  String _titulo(TipoNotificacion tipo) {
    switch (tipo) {
      case TipoNotificacion.confirmacion:
        return 'Reserva confirmada';
      case TipoNotificacion.recordatorio:
        return 'Recordatorio de cita';
      case TipoNotificacion.alertaVencimiento:
        return 'Alerta de vencimiento';
    }
  }

  String _formatoFecha(DateTime f) {
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(f.day)}-${dos(f.month)}-${f.year} ${dos(f.hour)}:${dos(f.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notificaciones - HemoCheck')),
      body: StreamBuilder<List<Notificacion>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('No se pudieron cargar las notificaciones.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final notificaciones = List<Notificacion>.from(snapshot.data!)
            ..sort((a, b) => b.fechaEnvio.compareTo(a.fechaEnvio));

          if (notificaciones.isEmpty) {
            return const Center(child: Text('No tienes notificaciones.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: notificaciones.length,
            itemBuilder: (context, index) {
              final n = notificaciones[index];
              return Card(
                child: ListTile(
                  leading: Icon(_icono(n.tipo), color: _color(n.tipo)),
                  title: Text(
                    _titulo(n.tipo),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(n.mensaje),
                  trailing: Text(
                    _formatoFecha(n.fechaEnvio),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

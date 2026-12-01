import 'package:flutter/material.dart';
import 'package:hemocheck/models/requisito_elegibilidad.dart';
import 'package:hemocheck/services/requisitos_service.dart';

/// Vista publica de requisitos de elegibilidad y motivos de diferimiento.
class RequisitosScreen extends StatefulWidget {
  RequisitosScreen({super.key, RequisitosService? service})
      : service = service ?? RequisitosService();

  final RequisitosService service;

  @override
  State<RequisitosScreen> createState() => _RequisitosScreenState();
}

class _RequisitosScreenState extends State<RequisitosScreen> {
  @override
  void initState() {
    super.initState();
    // Si el servicio tiene Firestore, reemplaza la lista base al terminar de cargar
    widget.service.cargarDesdeFirestore().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Requisitos para donar'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Requisitos básicos'),
              Tab(text: 'Motivos de diferimiento'),
            ],
          ),
        ),
        body: Column(
          children: [
            const Card(
              color: Color(0xFFFFF3E0),
              margin: EdgeInsets.all(12),
              child: ListTile(
                leading: Icon(Icons.info_outline, color: Colors.deepOrange),
                title: Text(
                  'Esta guía es solo informativa. La elegibilidad definitiva la determina el profesional de salud en la sede.',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _lista(
                    widget.service.obtenerRequisitosBasicos(),
                    Icons.check_circle_outline,
                    Colors.green,
                  ),
                  _lista(
                    widget.service.obtenerMotivosDiferimiento(),
                    Icons.warning_amber_rounded,
                    Colors.deepOrange,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lista(
    List<RequisitoElegibilidad> items,
    IconData icono,
    Color color,
  ) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final r = items[i];
        return Card(
          child: ListTile(
            leading: Icon(icono, color: color),
            title: Text(
              r.titulo,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(r.descripcion),
          ),
        );
      },
    );
  }
}
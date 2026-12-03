import 'package:flutter/material.dart';
import 'package:hemocheck/screens/bloque_horario_screen.dart';
import 'package:hemocheck/screens/conectar_donacion.dart';
import 'package:hemocheck/screens/evaluacion_clinica_screen.dart';

class DashboardAdminScreen extends StatefulWidget {
  const DashboardAdminScreen({super.key});

  @override
  State<DashboardAdminScreen> createState() => _DashboardAdminScreenState();
}

class _DashboardAdminScreenState extends State<DashboardAdminScreen> {
  int _indiceActual = 0;

  final List<Widget> _pantallas = const [
    BloqueHorarioScreen(),
    EvaluacionClinicaScreen(),
    BuscarDonacionScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _indiceActual,
        children: _pantallas,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _indiceActual,
        selectedItemColor: Colors.red,
        onTap: (index) => setState(() => _indiceActual = index),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_month),
            label: 'Horarios',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.medical_services),
            label: 'Evaluación',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.bloodtype),
            label: 'Donación',
          ),
        ],
      ),
    );
  }
}
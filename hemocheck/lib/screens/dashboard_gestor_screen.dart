import 'package:flutter/material.dart';
import 'package:hemocheck/screens/despacho_hospital_screen.dart';
import 'package:hemocheck/screens/inventario_screen.dart';

class DashboardGestorScreen extends StatefulWidget {
  const DashboardGestorScreen({super.key});

  @override
  State<DashboardGestorScreen> createState() => _DashboardGestorScreenState();
}

class _DashboardGestorScreenState extends State<DashboardGestorScreen> {
  int _indiceActual = 0;

  final List<Widget> _pantallas = const [
    InventarioScreen(),
    DespachoHospitalScreen(),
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
            icon: Icon(Icons.inventory_2),
            label: 'Inventario',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.local_shipping),
            label: 'Despacho',
          ),
        ],
      ),
    );
  }
}
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hemocheck/models/evaluacion.dart';
import 'package:hemocheck/screens/registrar_donacion_screen.dart';
import 'package:hemocheck/services/auth_service.dart';
import 'package:hemocheck/utils/validators.dart';

class BuscarDonacionScreen extends StatefulWidget {
  const BuscarDonacionScreen({super.key});

  @override
  State<BuscarDonacionScreen> createState() => _BuscarDonacionScreenState();
}

class _BuscarDonacionScreenState extends State<BuscarDonacionScreen> {
  final _rutCtrl = TextEditingController();
  bool _buscando = false;

  @override
  void dispose() {
    _rutCtrl.dispose();
    super.dispose();
  }

  void _mostrarMensaje(String texto, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(texto),
          backgroundColor: error ? Colors.red : null,
        ),
      );
  }

  Future<void> _buscarYContinuar() async {
    final errRut = Validators.validateRut(_rutCtrl.text);
    if (errRut != null) {
      _mostrarMensaje(errRut, error: true);
      return;
    }

    final rutNormalizado = AuthService().normalizarRut(_rutCtrl.text);
    setState(() => _buscando = true);

    try {
      final db = FirebaseFirestore.instance;

      // 1. Obtener datos del donante (para leer su tipoSangre)
      final donanteDoc =
      await db.collection('donantes').doc(rutNormalizado).get();
      if (!donanteDoc.exists) {
        _mostrarMensaje(
          'No existe un donante registrado con el RUT $rutNormalizado.',
          error: true,
        );
        return;
      }

      final tipoSangreStr = donanteDoc.data()?['tipoSangre'] as String?;
      final tipoSangre = tipoSangreStr != null
          ? TipoSangre.values.byName(tipoSangreStr)
          : null;

      // 2. Buscar su última evaluación registrada
      final evalQuery = await db
          .collection('evaluaciones')
          .where('donanteRut', isEqualTo: rutNormalizado)
          .get();

      Evaluacion? ultimaEvaluacion;
      if (evalQuery.docs.isNotEmpty) {
        final evaluaciones = evalQuery.docs
            .map((doc) => Evaluacion.fromJson(doc.data()))
            .toList()
          ..sort((a, b) => b.fecha.compareTo(a.fecha));
        ultimaEvaluacion = evaluaciones.first;
      }

      // 3. Obtener sedeId desde la cita asociada (o usar '123' por defecto)
      String sedeId = '123';
      if (ultimaEvaluacion != null && ultimaEvaluacion.citaId.isNotEmpty) {
        final citaDoc =
        await db.collection('citas').doc(ultimaEvaluacion.citaId).get();
        sedeId = citaDoc.data()?['sedeId'] as String? ?? '123';
      }

      final profesionalId =
          FirebaseAuth.instance.currentUser?.uid ?? 'admin_sin_sesion';

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RegistrarDonacionScreen(
            evaluacion: ultimaEvaluacion,
            donanteRut: rutNormalizado,
            tipoSangre: tipoSangre,
            sedeId: sedeId,
            profesionalId: profesionalId,
          ),
        ),
      );
    } catch (e) {
      _mostrarMensaje('Error al consultar datos del donante: $e', error: true);
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Donaciones - HemoCheck'),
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
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Registrar extracción de sangre',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Ingresa el RUT del donante evaluado para verificar su aptitud y registrar el volumen extraído.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _rutCtrl,
              decoration: const InputDecoration(
                labelText: 'RUT del donante',
                hintText: '12.345.678-5',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.badge_outlined),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _buscando ? null : _buscarYContinuar,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 50),
              ),
              icon: _buscando
                  ? const SizedBox(
                height: 18,
                width: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
                  : const Icon(Icons.bloodtype),
              label: const Text('Continuar a registro de donación'),
            ),
          ],
        ),
      ),
    );
  }
}
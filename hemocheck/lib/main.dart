import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:hemocheck/screens/bloque_horario_screen.dart';
import 'package:hemocheck/services/requisitos_service.dart';
import 'firebase_options.dart';
import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
import 'screens/dashboard_donante_screen.dart';
import 'screens/despacho_hospital_screen.dart';
import 'screens/evaluacion_clinica_screen.dart';
import 'screens/registrar_donacion_screen.dart';
import 'screens/requisitos_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'screens/inventario_screen.dart';
import 'screens/mis_citas_screen.dart';
import 'screens/notificaciones_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'HemoCheck',
      theme: ThemeData(colorSchemeSeed: Colors.red, useMaterial3: true),
      //Cambie el initial route provisionalmente para ver las otras pantallas
      initialRoute: "/login",
      routes: {
        '/login': (_) => LoginScreen(),
        '/registro': (_) => RegisterScreen(),
        '/dashboard-donante': (_) => const DashboardDonanteScreen(),
        "/bloque-horario": (_) => BloqueHorarioScreen(),
        '/evaluacion-clinica': (_) => const EvaluacionClinicaScreen(),
        '/despacho-hospital': (_) => const DespachoHospitalScreen(),
        '/inventario': (_) => const InventarioScreen(),
        '/requisitos': (_) => RequisitosScreen(
          service: RequisitosService(firestore: FirebaseFirestore.instance),
        ),
        '/registrar-donacion': (context) {
          final args = ModalRoute.of(context)!.settings.arguments
          as RegistrarDonacionArgs;
          return RegistrarDonacionScreen(
            evaluacion: args.evaluacion,
            donanteRut: args.donanteRut,
            tipoSangre: args.tipoSangre,
            sedeId: args.sedeId,
            profesionalId: args.profesionalId,
          );
        },
        '/mis-citas': (_) => const MisCitasScreen(),
        '/notificaciones': (_) => const NotificacionesScreen(),
      },
    );
  }
}
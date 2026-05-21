import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'theme/app_theme.dart';
import 'screens/namaste_screen.dart';
import 'screens/login_screen.dart';
import 'screens/signup_screen.dart';
import 'screens/home_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/health_locker_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/medicine_screen.dart';
import 'screens/lab_analysis_screen.dart';
import 'services/notification_service.dart';
import 'services/supabase_service.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'lib2/connectivity_service.dart';
import 'lib2/tflite_service.dart';
import 'lib2/network_overrides_io.dart' if (dart.library.html) 'lib2/network_overrides_web.dart';

// Global key for showing connectivity notifications from lib2
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Supabase
  await SupabaseService.initialize();
  
  // Initialize Firebase
  await Firebase.initializeApp();
  
  // Initialize timezone for notifications
  tz.initializeTimeZones();
  await NotificationService().init();
  
  // Initialize lib2 services for chatbot
  NetworkOverrides.enableBadCert();
  ConnectivityService().initialize();
  await TFLiteService().loadModel();
  
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      title: 'Sehat Sarthi',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      initialRoute: '/login',
      routes: {
        '/login': (context) => const LoginScreen(),
        '/signup': (context) => const SignupScreen(),
        '/home': (context) => const HomeScreen(),
        '/chat': (context) => const ChatScreen(),
        '/locker': (context) => const HealthLockerScreen(),
        '/profile': (context) => const ProfileScreen(),
        '/medicine': (context) => const MedicineScreen(),
        '/lab-analysis': (context) => const LabAnalysisScreen(),
      },
    );
  }
}

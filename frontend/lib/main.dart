import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/login_screen.dart';
import 'screens/admin_dashboard.dart';
import 'screens/user_dashboard.dart';
import 'screens/nfc_write_screen.dart';
import 'services/api_service.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => ApiService())],
      child: MaterialApp(
        title: 'Smart Locker',
        theme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true),
        home: const LoginScreen(),
        routes: {
          '/admin': (context) => const AdminDashboard(),
          '/user': (context) => const UserDashboard(),
          // '/nfc_write': (context) => const NfcWriteScreen(), // Passed dynamically
        },
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'core/app_theme.dart';
import 'features/auth/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CityMallApp());
}

class CityMallApp extends StatelessWidget {
  const CityMallApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'City Mall',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const SplashScreen(),
    );
  }
}

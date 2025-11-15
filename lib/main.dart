import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:camera/camera.dart';
import 'providers/settings_provider.dart';
import 'services/localization_service.dart';
import 'services/tts_service.dart';
import 'screens/splash_screen.dart';
import 'screens/home_screen.dart';
import 'screens/settings_screen.dart';

List<CameraDescription> cameras = [];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    cameras = await availableCameras();
  } catch (e) {
    debugPrint("Error fetching cameras: $e");
  }
  final localizationService = LocalizationService();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => SettingsProvider(),
        ),
        ProxyProvider<SettingsProvider, TtsService>(
          update: (_, settings, __) => TtsService(settings, localizationService),
        ),
        Provider.value(value: localizationService),
      ],
      child: const NavAIApp(),
    ),
  );
}

class NavAIApp extends StatelessWidget {
  const NavAIApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NavAI',
      theme: ThemeData(
        brightness: Brightness.dark,
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      debugShowCheckedModeBanner: false,
      initialRoute: '/',
      routes: {
        '/': (context) => const SplashScreen(),
        '/home': (context) => HomeScreen(cameras: cameras),
        '/settings': (context) => const SettingsScreen(),
      },
    );
  }
}
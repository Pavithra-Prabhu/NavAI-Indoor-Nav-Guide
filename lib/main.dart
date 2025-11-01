// lib/main.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:camera/camera.dart';

// Import your new files
import 'providers/settings_provider.dart';
import 'services/localization_service.dart';
import 'services/tts_service.dart';

// Import your screen
import 'screens/home_screen.dart'; // We start with home screen now

List<CameraDescription> cameras = [];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    cameras = await availableCameras();
  } catch (e) {
    debugPrint("Error fetching cameras: $e");
  }

  // The localization service is a simple singleton
  final localizationService = LocalizationService();

  runApp(
    MultiProvider(
      providers: [
        // 1. Provides language and caregiver number
        ChangeNotifierProvider(
          create: (_) => SettingsProvider(),
        ),
        // 2. Provides the TTS service, giving it access to Settings
        ProxyProvider<SettingsProvider, TtsService>(
          update: (_, settings, __) => TtsService(settings, localizationService),
        ),
        // 3. Provide the localization service directly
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
      // We no longer use named routes from your old main.dart for this setup.
      // The SettingsProvider will load, and HomeScreen will be shown.
      home: HomeScreen(cameras: cameras),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'screens/home_screen.dart';
import 'screens/splash_screen.dart'; // ✅ Import SplashScreen

List<CameraDescription> cameras = []; // Keep camera list global or pass differently

Future<void> main() async {
  // Ensure Flutter bindings are initialized
  WidgetsFlutterBinding.ensureInitialized();

  // Fetch available cameras before running the app
  try {
    cameras = await availableCameras();
  } on CameraException catch (e) {
    debugPrint('Error initializing cameras: ${e.code}\nError Message: ${e.description}');
    // Consider how to handle the app if cameras aren't available
  }

  runApp(const NavAIApp()); // Renamed app for clarity
}

class NavAIApp extends StatelessWidget {
  const NavAIApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NavAI', // App title
      theme: ThemeData(
        brightness: Brightness.dark, // Keep your dark theme
        primarySwatch: Colors.blue, // Or your preferred color scheme
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      debugShowCheckedModeBanner: false, // Hide debug banner

      // ✅ Define named routes for navigation
      initialRoute: '/', // Start with the splash screen route
      routes: {
        '/': (context) => const SplashScreen(), // Splash screen is the root route
        '/home': (context) => HomeScreen(cameras: cameras), // Home screen route
        // Add other routes here later (e.g., '/settings')
        // '/settings': (context) => const SettingsScreen(),
      },
      // You could optionally remove the 'home:' property when using initialRoute
      // home: const SplashScreen(), // This also works if you prefer not using initialRoute
    );
  }
}

// ❌ Removed the LoadingScreen logic as the SplashScreen now handles initial display
// class LoadingScreen extends StatefulWidget { ... }
// class _LoadingScreenState extends State<LoadingScreen> { ... }
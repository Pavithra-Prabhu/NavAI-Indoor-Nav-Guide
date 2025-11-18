// lib/screens/home_screen.dart
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'camera_screen.dart';
import 'settings_screen.dart';
import '../shake_detector.dart';
import 'dart:async';
import '../services/tts_service.dart';
import '../services/localization_service.dart';
import '../providers/settings_provider.dart';

class HomeScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  const HomeScreen({super.key, required this.cameras});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with ShakeDetectorMixin<HomeScreen> {
  // Service variables
  late TtsService _ttsService;
  late LocalizationService _localization;
  late SettingsProvider _settings;

  @override
  void initState() {
    super.initState();
    initShakeDetector();
    _checkPermissions();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ttsService = Provider.of<TtsService>(context);
    _localization = Provider.of<LocalizationService>(context);
    _settings = Provider.of<SettingsProvider>(context);

    // Update Shake Detector Language
    setShakeDetectorLanguage(_settings.shortLanguageCode, _settings.languageCode);
  }

  Future<void> _checkPermissions() async {
    // We only need Camera permission now (Microphone is removed)
    await Permission.camera.request();

    // Announce instructions once
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _speakInstructions();
    });
  }

  Future<void> _speakInstructions() async {
    // Simple instruction: "Tap screen to start. Settings button at top right."
    String text;
    if (_settings.shortLanguageCode == 'kn') {
      text = "ನಮಸ್ಕಾರ. ಪ್ರಾರಂಭಿಸಲು ಪರದೆಯನ್ನು ಟ್ಯಾಪ್ ಮಾಡಿ. ಸೆಟ್ಟಿಂಗ್‌ಗಳು ಮೇಲ್ಭಾಗದಲ್ಲಿವೆ.";
    } else {
      text = "Welcome. Tap the screen to start navigation. Settings are at the top right.";
    }
    await _ttsService.speakRaw(text);
  }

  void _openCamera() {
    _ttsService.stop(); // Stop speaking instructions
    if (widget.cameras.isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CameraScreen(camera: widget.cameras.first),
        ),
      );
    } else {
      _ttsService.speak('noCameraFound');
    }
  }

  @override
  void dispose() {
    cancelShakeDetector();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Localized strings for UI
    String tapText = _settings.shortLanguageCode == 'kn'
        ? 'ಪ್ರಾರಂಭಿಸಲು ಟ್ಯಾಪ್ ಮಾಡಿ'
        : 'Tap to Start';

    return Scaffold(
      backgroundColor: Colors.black,
      // 1. Settings are kept safely in the AppBar
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text("NavAI", style: TextStyle(color: Colors.white)),
        actions: [
          // Huge touch target for accessibility
          Semantics(
            label: "Settings",
            hint: "Double tap to open settings",
            child: IconButton(
              iconSize: 32,
              padding: const EdgeInsets.all(16), // Easier to hit
              icon: const Icon(Icons.settings, color: Colors.white),
              onPressed: () {
                _ttsService.stop();
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const SettingsScreen()),
                );
              },
            ),
          ),
        ],
      ),
      // 2. The body is one giant button
      body: Semantics(
        label: tapText,
        hint: "Double tap to open camera",
        button: true,
        child: InkWell(
          onTap: _openCamera,
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // big icon
                const Icon(Icons.camera_alt, size: 100, color: Colors.greenAccent),
                const SizedBox(height: 30),
                // big text
                Text(
                  tapText,
                  style: const TextStyle(
                      fontSize: 32,
                      color: Colors.white,
                      fontWeight: FontWeight.bold
                  ),
                ),
                const SizedBox(height: 50),
                // Shake reminder
                Opacity(
                  opacity: 0.7,
                  child: Text(
                    _settings.shortLanguageCode == 'kn'
                        ? "ತುರ್ತು ಪರಿಸ್ಥಿತಿಗಾಗಿ ಫೋನ್ ಶೇಕ್ ಮಾಡಿ"
                        : "Shake for Emergency",
                    style: const TextStyle(fontSize: 18, color: Colors.grey),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
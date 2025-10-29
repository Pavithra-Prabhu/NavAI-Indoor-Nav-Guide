// lib/screens/home_screen.dart
import 'package:flutter/material.dart';
import 'package:camera/camera.dart'; // Keep if passing cameras to CameraScreen
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'camera_screen.dart';
import 'settings_screen.dart';
import '../shake_detector.dart'; // Import the mixin
import 'dart:async'; // Import for StreamSubscription
import 'dart:math'; // Import for sqrt/pow (needed by mixin via sensors_plus)
import 'package:sensors_plus/sensors_plus.dart'; // Import for accelerometerEventStream (needed by mixin)
import 'package:url_launcher/url_launcher.dart'; // Import for launching SMS (needed by mixin)
import 'package:shared_preferences/shared_preferences.dart'; // Import for caregiver number (needed by mixin)

// --- StatefulWidget Definition ---
class HomeScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  const HomeScreen({super.key, required this.cameras});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

// --- State Class ---
class _HomeScreenState extends State<HomeScreen> with ShakeDetectorMixin<HomeScreen> {
  final FlutterTts tts = FlutterTts(); // Local TTS for non-emergency speech
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isListening = false;
  String _recognizedWords = "";
  bool _speechAvailable = false;

  // Shake detection logic and state are handled by ShakeDetectorMixin

  @override
  void initState() {
    super.initState();
    _initialize();
    initShakeDetector(); // Initialize the mixin's shake detector
  }

  // Initialize permissions, speech recognition
  Future<void> _initialize() async {
    await [Permission.microphone, Permission.camera].request();

    _speechAvailable = await _speech.initialize(
      onError: (error) => debugPrint('Speech Error: $error'),
      onStatus: (status) {
        if (status == stt.SpeechToText.notListeningStatus) {
          if (mounted) setState(() => _isListening = false);
        }
      },
    );

    if (_speechAvailable) {
      await speak("Say open camera, tap the screen, or shake vigorously for emergency."); // Clearer instruction
      _startListening();
    } else {
      await speak("Speech recognition not available.");
      if (mounted) setState(() {});
    }
  }

  // Speak using the local TTS instance
  Future<void> speak(String text) async {
    await tts.setSpeechRate(0.5);
    await tts.setVolume(1.0);
    await tts.speak(text);
  }

  // Start listening for voice commands
  void _startListening() {
    if (!_speechAvailable || _isListening || !mounted) return;
    setState(() => _isListening = true);
    _speech.listen(
      onResult: (result) {
        if (mounted) setState(() => _recognizedWords = result.recognizedWords);
        if (result.finalResult) {
          if (result.recognizedWords.toLowerCase().contains("open camera")) {
            _speech.stop();
            if (mounted) setState(() => _isListening = false);
            _openCamera();
          } else {
            if (mounted) setState(() => _isListening = false);
          }
        }
      },
      listenFor: const Duration(seconds: 10),
      pauseFor: const Duration(seconds: 3),
      partialResults: true,
    );
  }

  // Navigate to the CameraScreen
  void _openCamera() {
    if (_isListening) {
      _speech.stop();
      _isListening = false;
    }
    if (widget.cameras.isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CameraScreen(camera: widget.cameras.first),
        ),
      ).then((_) {
        if (mounted) _initialize(); // Re-initialize when returning
      });
    } else {
      speak("No camera found on this device.");
    }
  }

  // Dispose method: Cancel listeners and stop services
  @override
  void dispose() {
    cancelShakeDetector(); // Cancel the mixin's accelerometer listener
    tts.stop();
    _speech.stop();
    _speech.cancel();
    super.dispose();
  }

  // Build the UI
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _startListening, // Allow tapping screen to restart listening
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
          actions: [
            IconButton( // Settings Button
              icon: const Icon(Icons.settings, color: Colors.white),
              tooltip: 'Settings',
              onPressed: () {
                if (_isListening) {
                  _speech.stop();
                  setState(() => _isListening = false);
                }
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const SettingsScreen()),
                ).then((_) {
                  if (mounted) _initialize();
                });
              },
            ),
          ],
        ),
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Listening status
              Text(
                _isListening ? "🎙 Listening..." : "🛑 Tap or Speak",
                style: const TextStyle(fontSize: 24, color: Colors.white),
              ),
              const SizedBox(height: 20),
              // Command prompt
              const Text(
                "Say 'open camera'",
                style: TextStyle(
                    fontSize: 28,
                    color: Colors.greenAccent,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 30),
              // Recognized words display
              if (_recognizedWords.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: Text(
                    'Heard: "$_recognizedWords"',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, color: Colors.amberAccent),
                  ),
                ),
              const SizedBox(height: 40),
              // Shake instruction
              const Text(
                "Shake phone vigorously\n(3-4 times quickly)\nfor emergency", // More specific instruction
                style: TextStyle(fontSize: 16, color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
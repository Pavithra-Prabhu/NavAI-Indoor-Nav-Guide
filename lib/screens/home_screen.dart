// lib/screens/home_screen.dart
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:provider/provider.dart'; // Import Provider
import 'camera_screen.dart';
import 'settings_screen.dart';
import '../shake_detector.dart';
import 'dart:async';
import 'dart:math';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Import services and provider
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
  // STT setup
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isListening = false;
  String _recognizedWords = "";
  bool _speechAvailable = false;

  // Service variables (will be late-initialized)
  late TtsService _ttsService;
  late LocalizationService _localization;
  late SettingsProvider _settings;

  @override
  void initState() {
    super.initState();
    initShakeDetector();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Initialize services here, as context is available
    _ttsService = Provider.of<TtsService>(context);
    _localization = Provider.of<LocalizationService>(context);
    _settings = Provider.of<SettingsProvider>(context);

    // Pass both short and full language codes to the mixin
    setShakeDetectorLanguage(_settings.shortLanguageCode, _settings.languageCode);

    _initialize();
  }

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
      await _ttsService.speak('homeGreeting'); // Use key
      _startListening();
    } else {
      await _ttsService.speak('speechNotAvailable'); // Use key
      if (mounted) setState(() {});
    }
  }

  void _startListening() {
    if (!_speechAvailable || _isListening || !mounted) return;
    setState(() => _isListening = true);

    // Get the localized command string
    final String openCommand = _localization.get(
        'openCameraCommand', _settings.shortLanguageCode
    ).toLowerCase();

    _speech.listen(
      localeId: _settings.sttLocaleId, // Use locale from provider
      onResult: (result) {
        if (mounted) setState(() => _recognizedWords = result.recognizedWords);
        if (result.finalResult) {
          if (result.recognizedWords.toLowerCase().contains(openCommand)) {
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

  void _openCamera() {
    if (_isListening) {
      _speech.stop();
      _isListening = false;
    }
    _ttsService.stop(); // Stop speaking

    if (widget.cameras.isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CameraScreen(camera: widget.cameras.first),
        ),
      ).then((_) {
        // Re-initialize when returning
        if (mounted) _initialize();
      });
    } else {
      _ttsService.speak('noCameraFound'); // Use key
    }
  }

  @override
  void dispose() {
    cancelShakeDetector();
    _ttsService.stop();
    _speech.stop();
    _speech.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Localized strings
    String listeningText = _localization.get(_isListening ? 'listening' : 'tapOrSpeak', _settings.shortLanguageCode);
    String openCommandText = _localization.get('openCameraCommand', _settings.shortLanguageCode);
    String heardText = _localization.get('heard', _settings.shortLanguageCode, {'words': _recognizedWords});

    return GestureDetector(
      onTap: _startListening,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings, color: Colors.white),
              tooltip: 'Settings',
              onPressed: () {
                if (_isListening) {
                  _speech.stop();
                  setState(() => _isListening = false);
                }
                _ttsService.stop(); // Stop speech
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
              Text(
                listeningText, // Use localized text
                style: const TextStyle(fontSize: 24, color: Colors.white),
              ),
              const SizedBox(height: 20),
              Text(
                openCommandText, // Use localized text
                style: const TextStyle(
                    fontSize: 28,
                    color: Colors.greenAccent,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 30),
              if (_recognizedWords.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: Text(
                    heardText, // Use localized text
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, color: Colors.amberAccent),
                  ),
                ),
              const SizedBox(height: 40),
              const Text(
                "Shake phone vigorously\n(3-4 times quickly)\nfor emergency",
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
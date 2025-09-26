import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'camera_screen.dart';

class HomeScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  const HomeScreen({super.key, required this.cameras});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final FlutterTts tts = FlutterTts();
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isListening = false;
  String _recognizedWords = "";
  bool _speechAvailable = false;

  @override
  void initState() {
    super.initState();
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
      await speak("Say open camera, or tap the screen to try again.");
      _startListening();
    } else {
      await speak("Speech recognition not available.");
      setState(() {});
    }
  }

  Future<void> speak(String text) async {
    await tts.setSpeechRate(0.5);
    await tts.setVolume(1.0);
    await tts.speak(text);
  }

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
          }
        }
      },
      listenFor: const Duration(seconds: 10), // Listen for up to 10 seconds
    );
  }

  void _openCamera() {
    // Stop listening before navigating away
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
        // When user returns, re-initialize to be safe
        _initialize();
      });
    } else {
      speak("No camera found on this device.");
    }
  }

  @override
  void dispose() {
    tts.stop();
    _speech.stop();
    _speech.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // ✅ ADDED: Tap the screen to restart listening if it fails
      onTap: _startListening,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _isListening ? "🎙 Listening..." : "🛑 Tap or Speak",
                style: const TextStyle(fontSize: 24, color: Colors.white),
              ),
              const SizedBox(height: 20),
              const Text(
                "Say 'open camera'",
                style: TextStyle(
                    fontSize: 28,
                    color: Colors.greenAccent,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 30),
              if (_recognizedWords.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: Text(
                    'Heard: "$_recognizedWords"',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, color: Colors.amberAccent),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
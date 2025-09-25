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
  bool _cameraOpened = false;
  String _recognizedWords = "";

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    await [Permission.microphone, Permission.camera].request();

    bool available = await _speech.initialize(
      onStatus: (status) {
        if (status == stt.SpeechToText.notListeningStatus && !_cameraOpened) {
          if (mounted) {
            setState(() => _isListening = false);
            Future.delayed(const Duration(milliseconds: 500), () {
              _startListening();
            });
          }
        }
      },
      onError: (errorNotification) {
        debugPrint('Speech recognition error: $errorNotification');
        if (mounted) {
          setState(() => _isListening = false);
        }
      },
    );

    if (available) {
      await speak("Say open camera to begin.");
      _startListening();
    } else {
      await speak("Speech recognition not available.");
    }
  }

  Future<void> speak(String text) async {
    await tts.setSpeechRate(0.5);
    await tts.setVolume(1.0);
    await tts.speak(text);
  }

  void _startListening() {
    if (!_isListening && mounted && !_cameraOpened) {
      setState(() => _isListening = true);
      _speech.listen(
        onResult: (result) {
          if (mounted) setState(() => _recognizedWords = result.recognizedWords);

          // ⭐️ ADDED LOGIC: Check the command only when the user stops speaking
          if (result.finalResult) {
            if (result.recognizedWords.toLowerCase().contains("open camera")) {
              // Correct command
              _cameraOpened = true;
              _speech.stop();
              if (mounted) setState(() => _isListening = false);
              _openCamera();
            } else {
              // Incorrect command
              speak("Invalid command. Please say open camera.");
            }
          }
        },
      );
    }
  }

  void _openCamera() {
    if (widget.cameras.isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CameraScreen(camera: widget.cameras.first),
        ),
      ).then((_) {
        _cameraOpened = false;
        speak("Say open camera to begin.");
        _startListening();
      });
    } else {
      speak("No camera found on this device.");
    }
  }

  @override
  void dispose() {
    tts.stop();
    _speech.cancel();
    _speech.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _isListening ? "🎙️ Listening..." : "🛑 Waiting for command...",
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
    );
  }
}
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image/image.dart' as img;


late List<CameraDescription> _cameras;

// --- MODEL CONFIGURATION ---
// This must match the 'imgsz' used during model export (e.g., 320)
const int _inputSize = 320;
// Confidence threshold for displaying a detection
const double _confidenceThreshold = 0.5; // Adjusted for better initial results

/// Entry point of the application
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _cameras = await availableCameras();
  runApp(const BlindAssistApp());
}

// =================================================================
// ISOLATE HANDLER FOR TFLITE INFERENCE
// =================================================================

/// This is the entry point for the inference isolate.
/// It handles all the heavy lifting of running the model.
void inferenceIsolate(Map<String, dynamic> initialData) async {
  final SendPort sendPort = initialData['sendPort'];
  final Uint8List modelData = initialData['modelData'];
  final List<String> labels = initialData['labels'];

  final ReceivePort receivePort = ReceivePort();
  sendPort.send(receivePort.sendPort);

  Interpreter? interpreter;
  try {
    // Create the interpreter from the model buffer
    interpreter = Interpreter.fromBuffer(modelData, options: InterpreterOptions());
    print("✅ Isolate: Interpreter created successfully.");
  } catch (e) {
    print("❌ Isolate: Error creating interpreter: $e");
    sendPort.send('Error: $e');
    return;
  }

  // Listen for image data from the main thread
  await for (final dynamic message in receivePort) {
    if (message is Map<String, dynamic>) {
      // Decode image data, prepare input tensor
      final cameraImage = _convertCameraImage(message);
      final input = _prepareInput(cameraImage);

      // Define the model's output tensor shape
      // For YOLOv8, this is typically [1, num_classes + 4, 8400]
      final outputShape = interpreter.getOutputTensor(0).shape;
      final output = List.filled(outputShape.reduce((a, b) => a * b), 0.0)
          .reshape(outputShape);

      // Run inference
      interpreter.run(input, output);

      // Process the output to get recognitions and send back to main thread
      final recognitions = _processOutput(output, labels);
      sendPort.send(recognitions);
    }
  }
}

/// Converts CameraImage (YUV420_888 format) to a standard RGB Image.
img.Image _convertCameraImage(Map<String, dynamic> imageData) {
  final int width = imageData['width'];
  final int height = imageData['height'];
  final List<Uint8List> planes = imageData['planes'];
  final List<int> strides = imageData['strides'];
  final yBuffer = planes[0];
  final uBuffer = planes[1];
  final vBuffer = planes[2];
  final yRowStride = strides[0];
  final uRowStride = strides[1];
  final vRowStride = strides[2];
  final uvPixelStride = (imageData['uvPixelStride'] as num).toInt();

  final image = img.Image(width: width, height: height);

  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final yIndex = y * yRowStride + x;
      final uvx = x ~/ 2;
      final uvy = y ~/ 2;
      final uIndex = uvy * uRowStride + uvx * uvPixelStride;
      final vIndex = uvy * vRowStride + uvx * uvPixelStride;

      final Y = yBuffer[yIndex];
      final U = uBuffer[uIndex];
      final V = vBuffer[vIndex];

      // YUV to RGB conversion
      int r = (Y + 1.402 * (V - 128)).round().clamp(0, 255);
      int g = (Y - 0.344136 * (U - 128) - 0.714136 * (V - 128)).round().clamp(0, 255);
      int b = (Y + 1.772 * (U - 128)).round().clamp(0, 255);

      image.setPixelRgb(x, y, r, g, b);
    }
  }
  return image;
}

/// Prepares the image for the model: resizes and normalizes.
List<List<List<List<double>>>> _prepareInput(img.Image image) {
  // Resize the image to the model's input size
  img.Image resizedImage = img.copyResize(image, width: _inputSize, height: _inputSize);

  // Create a 4D list (tensor) with shape [1, 320, 320, 3] and normalize pixel values
  var input = List.generate(1, (i) => List.generate(_inputSize, (y) => List.generate(_inputSize, (x) {
    final pixel = resizedImage.getPixel(x, y);
    // Normalize RGB values to be between 0.0 and 1.0
    return [pixel.r / 255.0, pixel.g / 255.0, pixel.b / 255.0];
  })));

  return input;
}


/// Processes the raw YOLOv8 model output to a list of detected objects.
List<Map<String, dynamic>> _processOutput(List<dynamic> output, List<String> labels) {
  // YOLOv8 output tensor shape is [1, num_classes + 4, 8400]
  // We need to transpose it to [1, 8400, num_classes + 4] to process detections
  final transposedOutput = List.generate(
      output[0][0].length,
          (i) => List.generate(output[0].length, (j) => output[0][j][i]));

  List<Map<String, dynamic>> recognitions = [];

  for (final box in transposedOutput) {
    // Find the class with the highest confidence score
    double maxScore = 0.0;
    int maxClassId = -1;
    // The first 4 elements are box coordinates (cx, cy, w, h)
    // The rest are class scores
    for (int i = 4; i < box.length; i++) {
      if (box[i] > maxScore) {
        maxScore = box[i];
        maxClassId = i - 4; // Class ID is index - 4
      }
    }

    // Filter out detections with low confidence
    if (maxScore > _confidenceThreshold && maxClassId != -1) {
      final centerX = box[0];
      final centerY = box[1];
      final width = box[2];
      final height = box[3];

      // Convert center coordinates to top-left coordinates
      final left = centerX - width / 2;
      final top = centerY - height / 2;

      recognitions.add({
        "rect": Rect.fromLTWH(left, top, width, height),
        "detectedClass": labels[maxClassId],
        "confidence": maxScore,
      });
    }
  }
  return recognitions;
}


// =================================================================
// MAIN APPLICATION UI (No changes needed here)
// =================================================================

class BlindAssistApp extends StatelessWidget {
  const BlindAssistApp({super.key});
  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final FlutterTts tts = FlutterTts();
  late stt.SpeechToText _speech;
  bool _isListening = false;
  String _command = '';

  @override
  void initState() {
    super.initState();
    _initializeSpeech();
  }

  Future<void> speak(String text) async {
    await tts.setSpeechRate(0.5);
    await tts.setVolume(1.0);
    await tts.speak(text);
  }

  Future<void> _initializeSpeech() async {
    _speech = stt.SpeechToText();
    await Permission.microphone.request();
    await Permission.camera.request();
    bool available = await _speech.initialize(
      onError: (error) => print("Speech Error: $error"),
      onStatus: (status) => print("Speech Status: $status"),
    );
    if (available) {
      await speak("Say open camera to begin.");
      _startListening();
    } else {
      await speak("Speech recognition not available. Please check your microphone.");
    }
  }

  void _startListening() {
    if (!_isListening) {
      setState(() => _isListening = true);
      _speech.listen(
        onResult: (result) {
          setState(() => _command = result.recognizedWords.toLowerCase());
          if (result.finalResult && _command.contains("open camera")) {
            _speech.stop();
            setState(() => _isListening = false);
            _openCamera();
          }
        },
        listenOptions: stt.SpeechListenOptions(partialResults: true),
        listenFor: const Duration(minutes: 1),
      );
    }
  }

  void _openCamera() {
    if (_cameras.isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CameraScreen(camera: _cameras.first),
        ),
      );
    } else {
      speak("No camera found on this device.");
    }
  }

  @override
  void dispose() {
    tts.stop();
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
              _isListening ? "🎙 Listening..." : "🛑 Not listening",
              style: const TextStyle(fontSize: 24, color: Colors.white),
            ),
            const SizedBox(height: 20),
            Text(
              "Say 'open camera'",
              style: const TextStyle(fontSize: 28, color: Colors.greenAccent, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            if (_command.isNotEmpty)
              Text(
                'Heard: "$_command"',
                style: const TextStyle(fontSize: 20, color: Colors.amberAccent),
              )
          ],
        ),
      ),
    );
  }
}

class CameraScreen extends StatefulWidget {
  final CameraDescription camera;
  const CameraScreen({super.key, required this.camera});
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  // late CameraController _controller;
  // late Future<void> _initializeControllerFuture;
  // final FlutterTts tts = FlutterTts();
  // Isolate? _isolate;
  // ReceivePort? _receivePort;
  // SendPort? _sendPort;
  // List<Map<String, dynamic>>? _recognitions;
  // int _imageHeight = 0;
  // int _imageWidth = 0;
  // bool _isProcessing = false;
  // final Stopwatch _stopwatch = Stopwatch();
  // // Throttle inference to run ~6-7 times per second
  // final int _throttleInterval = 150;
  // String _lastSpokenLabel = '';
  // Timer? _speakTimer;

  late CameraController _controller;
  late Future<void> _initializeControllerFuture;
  final FlutterTts tts = FlutterTts();
  Isolate? _isolate;
  ReceivePort? _receivePort;
  SendPort? _sendPort;
  List<Map<String, dynamic>>? _recognitions;
  bool _isProcessing = false;
  final Stopwatch _stopwatch = Stopwatch();
  final int _throttleInterval = 150;
  String _lastSpokenLabel = '';
  Timer? _speakTimer;


  @override
  void initState() {
    super.initState();
    _initializeControllerFuture = _initializeCamera();
    _stopwatch.start();
    // Speak the detected object label periodically
    _speakTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (_recognitions != null && _recognitions!.isNotEmpty) {
        String currentLabel = _recognitions![0]['detectedClass'];
        if (currentLabel != _lastSpokenLabel) {
          speak(currentLabel);
          _lastSpokenLabel = currentLabel;
        }
      }
    });
  }

  // Future<void> _initializeCamera() async {
  //   _controller = CameraController(widget.camera, ResolutionPreset.medium, enableAudio: false);
  //   await _controller.initialize();
  //   await speak("Camera opened successfully. Starting object detection.");
  //   await _startInferenceIsolate();
  //   _controller.startImageStream(_runModelOnFrame);
  // }

  Future<void> _initializeCamera() async {
    _controller = CameraController(widget.camera, ResolutionPreset.medium, enableAudio: false);
    await _controller.initialize();
    await speak("Camera opened successfully. Starting object detection.");
    await _startInferenceIsolate();
    if (mounted) {
      setState(() {}); // Crucial to rebuild and get preview size
      _controller.startImageStream(_runModelOnFrame);
    }
  }

  Future<void> _startInferenceIsolate() async {
    _receivePort = ReceivePort();

    // Load model and labels from assets on the main thread
    final modelData = await rootBundle.load('assets/best.tflite');
    final labelsData = await rootBundle.loadString('assets/labels.txt');
    final labels = labelsData.split('\n').where((label) => label.isNotEmpty).toList();

    // Spawn the isolate
    _isolate = await Isolate.spawn(
      inferenceIsolate,
      {
        'sendPort': _receivePort!.sendPort,
        'modelData': modelData.buffer.asUint8List(),
        'labels': labels,
      },
    );

    _receivePort!.listen((message) {
      if (message is SendPort) {
        _sendPort = message;
      } else if (message is List<Map<String, dynamic>>) {
        if (mounted) {
          setState(() {
            _recognitions = message;
          });
        }
      } else if (message is String && message.startsWith('Error')) {
        print("❌ Main Thread: Received error from isolate: $message");
      }
      // Inference is done, allow a new frame to be processed
      _isProcessing = false;
    });
  }

  void _runModelOnFrame(CameraImage cameraImage) {
    // Throttle the frame processing to avoid overwhelming the isolate
    if (_stopwatch.elapsedMilliseconds < _throttleInterval) {
      return;
    }
    _stopwatch.reset();

    if (_sendPort != null && !_isProcessing) {
      _isProcessing = true;
      // Send image data to the isolate for processing
      _sendPort!.send({
        'width': cameraImage.width,
        'height': cameraImage.height,
        'planes': cameraImage.planes.map((plane) => plane.bytes).toList(),
        'strides': cameraImage.planes.map((plane) => plane.bytesPerRow).toList(),
        'uvPixelStride': cameraImage.planes[1].bytesPerPixel ?? 1,
      });
    }
  }

  Future<void> speak(String text) async {
    await tts.setSpeechRate(0.5);
    await tts.setVolume(1.0);
    await tts.speak(text);
  }

  /// Renders the bounding boxes on the screen
  List<Widget> _renderBoxes() {
    if (_recognitions == null || !_controller.value.isInitialized) {
      return [];
    }

    // Get the screen and camera preview dimensions
    final screenSize = MediaQuery.of(context).size;
    final previewSize = _controller.value.previewSize!;

    // The camera feed is usually landscape, but displayed in portrait.
    // We need to handle the rotation and aspect ratio difference.
    final previewWidth = previewSize.height;
    final previewHeight = previewSize.width;
    final screenWidth = screenSize.width;
    final screenHeight = screenSize.height;

    final screenAspectRatio = screenWidth / screenHeight;
    final previewAspectRatio = previewWidth / previewHeight;

    double scaleX = 1.0;
    double scaleY = 1.0;
    double offsetX = 0.0;
    double offsetY = 0.0;

    // The CameraPreview widget uses BoxFit.cover. We need to mimic this logic
    // to find the correct scale and offset.
    if (previewAspectRatio > screenAspectRatio) {
      // Preview is wider than the screen, so it will be scaled to fit the screen width
      // and cropped vertically.
      scaleX = screenWidth / previewWidth;
      scaleY = scaleX; // Use the same scale for both axes to maintain aspect ratio
      final scaledPreviewHeight = previewHeight * scaleY;
      offsetY = (scaledPreviewHeight - screenHeight) / 2;
    } else {
      // Preview is taller than or equal to the screen's aspect ratio,
      // so it will be scaled to fit the screen height and cropped horizontally.
      scaleY = screenHeight / previewHeight;
      scaleX = scaleY;
      final scaledPreviewWidth = previewWidth * scaleX;
      offsetX = (scaledPreviewWidth - screenWidth) / 2;
    }

    // The model's output coordinates are normalized (0.0 to 1.0).
    // We need to scale them to the size of the original preview image,
    // then apply the screen scale and offset.
    return _recognitions!.map((re) {
      final rect = re["rect"] as Rect;

      final double left = (rect.left * previewWidth * scaleX) - offsetX;
      final double top = (rect.top * previewHeight * scaleY) - offsetY;
      final double width = rect.width * previewWidth * scaleX;
      final double height = rect.height * previewHeight * scaleY;

      return Positioned(
        left: left,
        top: top,
        width: width,
        height: height,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.all(Radius.circular(8.0)),
            border: Border.all(color: Colors.yellow, width: 2),
          ),
          child: Text(
            "${re["detectedClass"]} ${(re["confidence"] * 100).toStringAsFixed(0)}%",
            style: TextStyle(
              background: Paint()..color = Colors.yellow,
              color: Colors.black,
              fontSize: 14,
            ),
          ),
        ),
      );
    }).toList();
  }

  // @override
  // void dispose() {
  //   super.dispose();
  //   tts.stop();
  //   _speakTimer?.cancel();
  //   _receivePort?.close();
  //   _isolate?.kill(priority: Isolate.immediate);
  //   _controller.stopImageStream().catchError((e) {
  //     print("Error stopping image stream: $e");
  //   });
  //   _controller.dispose();
  // }
  @override
  void dispose() {
    super.dispose();
    tts.stop();
    _speakTimer?.cancel();
    _receivePort?.close();
    _isolate?.kill(priority: Isolate.immediate);
    // Use a then() block to handle potential errors when the controller is already disposed.
    _controller.stopImageStream().then((_) {
      _controller.dispose();
    }).catchError((e) {
      print("Error disposing camera controller: $e");
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FutureBuilder<void>(
        future: _initializeControllerFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done) {
            return Stack(
              children: [
                SizedBox.expand(child: CameraPreview(_controller)),
                ..._renderBoxes(),
              ],
            );
          } else {
            return const Center(child: CircularProgressIndicator());
          }
        },
      ),
    );
  }
}
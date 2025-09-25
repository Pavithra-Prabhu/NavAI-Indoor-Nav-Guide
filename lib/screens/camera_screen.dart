import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class CameraScreen extends StatefulWidget {
  final CameraDescription camera;
  const CameraScreen({super.key, required this.camera});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  late CameraController _controller;
  late Future<void> _initializeControllerFuture;
  final FlutterTts tts = FlutterTts();
  List<Map<String, dynamic>>? _recognitions;
  Timer? _speakTimer;
  final Map<String, DateTime> _recentlySpoken = {};

  Isolate? _processingIsolate;
  ReceivePort? _receivePort;
  SendPort? _sendPort;
  bool _isProcessing = false;
  final Duration _throttleInterval = const Duration(seconds: 2);
  CameraImage? _latestImage;
  Timer? _processingTimer;

  StreamSubscription? _accelerometerSubscription;
  bool _isPhoneStable = true;
  Timer? _stabilityAlertTimer;
  bool _alertSpoken = false;
  static const double _motionThreshold = 2.0;
  bool _isPhoneTilted = false;
  static const double _tiltThreshold = 4.5;

  @override
  void initState() {
    super.initState();
    _initializeControllerFuture = _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    _controller = CameraController(
      widget.camera,
      ResolutionPreset.medium,
      enableAudio: false,
    );
    await _controller.initialize();
    speak("Camera opened.");

    await _startProcessingIsolate();

    if (mounted) {
      _controller.startImageStream((image) {
        _latestImage = image;
      });
    }

    _startSpeakTimer();
    _initializeSensors();
    _startProcessingTimer();
  }

  void _startProcessingTimer() {
    _processingTimer = Timer.periodic(_throttleInterval, (timer) {
      if (_latestImage != null && !_isProcessing) {
        _sendFrameToIsolate(_latestImage!);
      }
    });
  }

  void _initializeSensors() {
    _accelerometerSubscription = accelerometerEvents.listen((event) {
      double magnitude = sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
      bool isCurrentlyStable = (magnitude - 9.8).abs() < _motionThreshold;
      bool isCurrentlyTilted = (event.x).abs() > _tiltThreshold || (event.z).abs() > _tiltThreshold;

      if (_isPhoneStable != isCurrentlyStable || _isPhoneTilted != isCurrentlyTilted) {
        setState(() {
          _isPhoneStable = isCurrentlyStable;
          _isPhoneTilted = isCurrentlyTilted;
        });
      }
    });

    _stabilityAlertTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (_alertSpoken) return;

      if (!_isPhoneStable) {
        speak("Please hold phone steady");
        _alertSpoken = true;
      } else if (_isPhoneTilted) {
        speak("Please hold phone straight");
        _alertSpoken = true;
      }
    });

    Timer.periodic(const Duration(seconds: 5), (timer) {
      _alertSpoken = false;
    });
  }

  Future<void> _startProcessingIsolate() async {
    _receivePort = ReceivePort();
    final modelData = await rootBundle.load('assets/best.tflite');
    final labelsData = await rootBundle.loadString('assets/labels.txt');
    final labels = labelsData.split('\n').where((label) => label.isNotEmpty).toList();

    _processingIsolate = await Isolate.spawn(
      processingIsolateEntry,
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
        if (mounted) setState(() => _recognitions = message);
        _isProcessing = false;
      } else if (message is String && message.startsWith('Error')) {
        debugPrint("Error from isolate: $message");
        _isProcessing = false;
      }
    });
  }

  void _sendFrameToIsolate(CameraImage cameraImage) {
    if (_sendPort != null && !_isProcessing && _isPhoneStable && !_isPhoneTilted) {
      _isProcessing = true;
      _sendPort!.send({
        'width': cameraImage.width,
        'height': cameraImage.height,
        'planes': cameraImage.planes.map((p) => p.bytes).toList(),
        'strides': cameraImage.planes.map((p) => p.bytesPerRow).toList(),
        'uvPixelStride': cameraImage.planes[1].bytesPerPixel ?? 1,
      });
    }
  }

  void _startSpeakTimer() {
    _speakTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (_recognitions != null && _recognitions!.isNotEmpty) {
        _recognitions!.sort((a, b) => (b['confidence'] as double).compareTo(a['confidence'] as double));
        final bestObject = _recognitions![0];

        String label = bestObject['class'];
        if (_recentlySpoken.containsKey(label) &&
            DateTime.now().difference(_recentlySpoken[label]!) < const Duration(seconds: 6)) {
          return;
        }

        speak(label);
        _recentlySpoken[label] = DateTime.now();
      }
    });
  }

  Future<void> speak(String text) async {
    await tts.setSpeechRate(0.5);
    await tts.setVolume(1.0);
    await tts.speak(text);
  }

  List<Widget> _renderBoxes() {
    if (_recognitions == null || !_controller.value.isInitialized) return [];

    final screenSize = MediaQuery.of(context).size;
    final previewSize = _controller.value.previewSize!;

    double factorX = screenSize.width / previewSize.height;
    double factorY = screenSize.height / previewSize.width;

    return _recognitions!.map((re) {
      final box = re['box'] as List<dynamic>;
      final left = box[0] * factorX;
      final top = box[1] * factorY;
      final width = (box[2] - box[0]) * factorX;
      final height = (box[3] - box[1]) * factorY;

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
            "${re["class"]} ${(re["confidence"] * 100).toStringAsFixed(0)}%",
            style: TextStyle(
              background: Paint()..color = Colors.yellow,
              color: Colors.black,
              fontSize: 12,
            ),
          ),
        ),
      );
    }).toList();
  }

  @override
  void dispose() {
    _accelerometerSubscription?.cancel();
    _stabilityAlertTimer?.cancel();
    _speakTimer?.cancel();
    _processingTimer?.cancel();
    _receivePort?.close();
    _processingIsolate?.kill(priority: Isolate.immediate);
    if(_controller.value.isInitialized) {
      _controller.stopImageStream();
    }
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String statusText;
    Color statusColor;
    if (!_isPhoneStable) {
      statusText = "Hold Steady";
      statusColor = Colors.red.withOpacity(0.7);
    } else if (_isPhoneTilted) {
      statusText = "Hold Phone Straight";
      statusColor = Colors.orange.withOpacity(0.7);
    } else {
      statusText = "Ready";
      statusColor = Colors.green.withOpacity(0.7);
    }

    return Scaffold(
      body: FutureBuilder<void>(
        future: _initializeControllerFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done && _controller.value.isInitialized) {
            return Stack(
              fit: StackFit.expand,
              children: [
                CameraPreview(_controller),
                ..._renderBoxes(),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    margin: const EdgeInsets.all(20),
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                    decoration: BoxDecoration(
                      color: statusColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      statusText,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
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

// ======================================================================
// Isolate Code
// ======================================================================

void processingIsolateEntry(Map<String, dynamic> initialData) async {
  final sendPort = initialData['sendPort'] as SendPort;
  final modelData = initialData['modelData'] as Uint8List;
  final labels = initialData['labels'] as List<String>;
  const int inputSize = 320;
  const double confidenceThreshold = 0.5;

  final isolateReceivePort = ReceivePort();
  sendPort.send(isolateReceivePort.sendPort);

  try {
    final interpreter = Interpreter.fromBuffer(modelData);

    await for (final dynamic message in isolateReceivePort) {
      if (message is Map<String, dynamic>) {
        final img.Image cameraImage = _convertRawImage(message);

        final img.Image resizedImage = img.copyResize(img.copyRotate(cameraImage, angle: 90), width: inputSize, height: inputSize);
        final inputTensor = imageToFloat32List(resizedImage);

        final outputShape = interpreter.getOutputTensor(0).shape;
        final output = List.filled(outputShape.reduce((a,b)=>a*b), 0.0).reshape(outputShape);

        // TFLite interpreter expects a Uint8List buffer
        interpreter.run(inputTensor.buffer.asUint8List(), output);

        final List<Map<String, dynamic>> recognitions = processOutput(output, labels, confidenceThreshold, cameraImage.width, cameraImage.height);

        sendPort.send(recognitions);
      }
    }
  } catch (e) {
    sendPort.send('Error: $e');
  }
}

Float32List imageToFloat32List(img.Image image) {
  var convertedBytes = Float32List(1 * image.height * image.width * 3);
  var buffer = Float32List.view(convertedBytes.buffer);
  int pixelIndex = 0;
  for (var i = 0; i < image.height; i++) {
    for (var j = 0; j < image.width; j++) {
      var pixel = image.getPixel(j, i);
      buffer[pixelIndex++] = pixel.r / 255.0;
      buffer[pixelIndex++] = pixel.g / 255.0;
      buffer[pixelIndex++] = pixel.b / 255.0;
    }
  }
  return convertedBytes;
}

List<Map<String, dynamic>> processOutput(List<dynamic> output, List<String> labels, double confidenceThreshold, int originalImageWidth, int originalImageHeight) {
  final transposedOutput = List.generate(
      output[0][0].length,
          (i) => List.generate(output[0].length, (j) => output[0][j][i]));

  List<Map<String, dynamic>> recognitions = [];

  for (final boxData in transposedOutput) {
    double maxScore = 0.0;
    int maxClassId = -1;
    for (int i = 4; i < boxData.length; i++) {
      if (boxData[i] > maxScore) {
        maxScore = boxData[i];
        maxClassId = i - 4;
      }
    }

    if (maxScore > confidenceThreshold) {
      final centerX = boxData[0] * originalImageWidth;
      final centerY = boxData[1] * originalImageHeight;
      final width = boxData[2] * originalImageWidth;
      final height = boxData[3] * originalImageHeight;

      final x1 = centerX - (width / 2);
      final y1 = centerY - (height / 2);
      final x2 = centerX + (width / 2);
      final y2 = centerY + (height / 2);

      recognitions.add({
        "class": labels[maxClassId],
        "confidence": maxScore,
        "box": [x1, y1, x2, y2],
      });
    }
  }
  return recognitions;
}

img.Image _convertRawImage(Map<String, dynamic> data) {
  final width = data['width'] as int;
  final height = data['height'] as int;
  final planes = data['planes'] as List<Uint8List>;
  final strides = data['strides'] as List<int>;
  final uvPixelStride = data['uvPixelStride'] as int;

  final yPlane = planes[0];
  final uPlane = planes[1];
  final vPlane = planes[2];
  final yStride = strides[0];
  final uStride = strides[1];
  final vStride = strides[2];

  final image = img.Image(width: width, height: height);

  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final yIndex = y * yStride + x;
      final uvx = x ~/ 2;
      final uvy = y ~/ 2;
      final uIndex = uvy * uStride + uvx * uvPixelStride;
      final vIndex = uvy * vStride + uvx * uvPixelStride;

      final yValue = yPlane[yIndex];
      final uValue = uPlane[uIndex];
      final vValue = vPlane[vIndex];

      final r = (yValue + 1.402 * (vValue - 128)).round().clamp(0, 255);
      final g = (yValue - 0.344136 * (uValue - 128) - 0.714136 * (vValue - 128))
          .round()
          .clamp(0, 255);
      final b = (yValue + 1.772 * (uValue - 128)).round().clamp(0, 255);

      image.setPixelRgb(x, y, r, g, b);
    }
  }
  return image;
}
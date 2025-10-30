// lib/screens/camera_screen.dart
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
import '../shake_detector.dart'; // ✅ Import the mixin

import 'native_bridge.dart' as nativeBridge;


class CameraScreen extends StatefulWidget {
  final CameraDescription camera;
  const CameraScreen({super.key, required this.camera});

  @override
  // ✅ Add 'with ShakeDetectorMixin'
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with ShakeDetectorMixin { // ✅ Use the mixin
  late CameraController _controller;
  late Future<void> _initializeControllerFuture;

  final FlutterTts tts = FlutterTts(); // Keep TTS for non-mixin speech

  List<Map<String, dynamic>>? _recognitions;
  Timer? _speakTimer;
  final Map<String, DateTime> _recentlySpoken = {};

  Isolate? _processingIsolate;
  ReceivePort? _receivePort;
  SendPort? _sendPort;
  bool _isProcessing = false;
  final Duration _throttleInterval = const Duration(milliseconds: 1000);
  CameraImage? _latestImage;
  Timer? _processingTimer;
  Timer? _failsafeTimer;

  StreamSubscription? _accelerometerSubscription; // Keep for tilt/stability
  bool _isPhoneStable = true;
  Timer? _stabilityAlertTimer;
  bool _alertSpoken = false;
  static const double _motionThreshold = 2.5;
  bool _isPhoneTilted = false;
  static const double _tiltThreshold = 4.5;


  // Native pose data
  List<double> _pose = [0.0, 0.0, 0.0];
  Timer? _poseTimer;

  @override
  void initState() {
    super.initState();
    _initializeControllerFuture = _initializeCamera();
    initShakeDetector(); // ✅ Initialize the mixin's detector
  }

  // Keep _initializeCamera, _initializeSensors, _startProcessingIsolate, etc.
  // ... (No changes needed in these methods, EXCEPT maybe TTS calls if mixin handles all) ...
  Future<void> _initializeCamera() async {
    _controller = CameraController(widget.camera, ResolutionPreset.medium, enableAudio: false);
    await _controller.initialize();


    speak("Camera opened");

    nativeBridge.initNativeEngine();


    try {
      await _startProcessingIsolate();

      if (mounted) {
        _controller.startImageStream((image) {
          _latestImage = image;

          final double now = DateTime.now().millisecondsSinceEpoch.toDouble() / 1000.0;
          nativeBridge.sendImuToNative(0.0, 0.0, 9.8, 0.0, 0.0, 0.0, now);
        });
      }

      _startSpeakTimer();
      _initializeSensors(); // Keep initializing sensors for tilt/stability display


      // Get native pose regularly
      _poseTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
        final p = nativeBridge.getPoseFromNative();
        setState(() => _pose = p);
      });

    } catch (e) {
      debugPrint("Camera init failed: $e");
    }
  }

  void _initializeSensors() {
    // Keep this method if you still want the "Hold Steady"/"Ready" display
    // It uses the _accelerometerSubscription variable defined in this class
    _accelerometerSubscription?.cancel(); // Cancel previous if any
    _accelerometerSubscription = accelerometerEventStream().listen((event) {
      double magnitude = sqrt(event.x * event.x + event.y * event.y + event.z * event.z);

      bool isCurrentlyStable = (magnitude - 9.8).abs() < _motionThreshold;
      bool isCurrentlyTiltedSideways = (event.x).abs() > _tiltThreshold;

      if (_isPhoneStable != isCurrentlyStable || _isPhoneTilted != isCurrentlyTiltedSideways) {
        if (mounted) {
          setState(() {
            _isPhoneStable = isCurrentlyStable;
            _isPhoneTilted = isCurrentlyTiltedSideways;
          });
        }
      }

    });

    _stabilityAlertTimer?.cancel(); // Cancel previous if any
    _stabilityAlertTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (!mounted || _alertSpoken) return;
      if (!_isPhoneStable) {
        speak("Please hold phone steady"); // Using local speak
        _alertSpoken = true;
      } else if (_isPhoneTilted) {
        speak("Please hold phone straight"); // Using local speak
        _alertSpoken = true;
      }
    });

  }


  Future<void> _startProcessingIsolate() async {
    _receivePort = ReceivePort();
    final yoloData = await rootBundle.load('assets/best.tflite');
    final labelsData = await rootBundle.loadString('assets/labels.txt');
    final labels = labelsData.split('\n').where((e) => e.isNotEmpty).toList();

    _processingIsolate = await Isolate.spawn(
      processingIsolateEntry,
      {'sendPort': _receivePort!.sendPort, 'yoloModelData': yoloData.buffer.asUint8List(), 'labels': labels},
    );

    _receivePort!.listen((msg) {
      _failsafeTimer?.cancel();
      if (msg is SendPort) {
        _sendPort = msg;

        if (_processingTimer == null) {
          _startProcessingTimer();
        }
      } else if (msg is List<Map<String, dynamic>>) {
        if (mounted) setState(() => _recognitions = msg);
        _isProcessing = false;
      } else if (msg is String && msg.startsWith('Error')) {
        debugPrint("ISOLATE: $msg");
        _isProcessing = false;
      } else if (msg is String) {
        // debugPrint("ISOLATE: $msg");

      }
    });
  }

  void _startProcessingTimer() {

    _processingTimer ??= Timer.periodic(_throttleInterval, (timer) {

      if (_latestImage != null && !_isProcessing) _sendFrameToIsolate(_latestImage!);
    });
  }

  void _sendFrameToIsolate(CameraImage img) {
    if (_sendPort == null || _isProcessing) return;
    _isProcessing = true;

    _failsafeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _isProcessing) {
        debugPrint("Failsafe triggered: Resetting processing flag.");
        _isProcessing = false;
      }
    });

    _sendPort!.send({
      'width': img.width,
      'height': img.height,
      'planes': img.planes.map((p) => p.bytes).toList(),
      'strides': img.planes.map((p) => p.bytesPerRow).toList(),
      'uvPixelStride': img.planes[1].bytesPerPixel ?? 1,
    });
  }

  void _startSpeakTimer() {
    _speakTimer = Timer.periodic(const Duration(seconds: 3), (timer) async {

      if (!mounted || _recognitions == null || _recognitions!.isEmpty) return;


      _recognitions!.sort((a, b) => (b['area'] as double).compareTo(a['area'] as double));
      final obj = _recognitions!.first;
      final label = obj['class'];
      final box = obj['box'];


      double frameW = _controller.value.isInitialized ? _controller.value.previewSize!.height : 320.0;
      double frameH = _controller.value.isInitialized ? _controller.value.previewSize!.width : 240.0;


      double x1 = box[0], y1 = box[1], x2 = box[2], y2 = box[3];
      double objW = x2 - x1;
      double objH = y2 - y1;
      double objArea = objW * objH;
      double totalArea = frameW * frameH;

      double areaRatio = (totalArea > 0) ? (objArea / totalArea) : 0.0;

      double centerX = (x1 + x2) / 2;

      if (_recentlySpoken.containsKey(label) &&
          DateTime.now().difference(_recentlySpoken[label]!) < const Duration(seconds: 5)) return;

      String distanceDesc;

      double zDist = _pose[2];
      if (areaRatio > 0.6 || zDist < 0.6) {
        distanceDesc = "very close, please stop";
      } else if (areaRatio > 0.3 || zDist < 1.0) {
        distanceDesc = "close ahead";
      } else if (areaRatio > 0.1 || zDist < 2.5) {

        distanceDesc = "at medium distance";
      } else {
        distanceDesc = "far ahead";
      }


      String direction;
      double centerZoneWidth = frameW * 0.4;
      double leftBoundary = (frameW / 2) - (centerZoneWidth / 2);
      double rightBoundary = (frameW / 2) + (centerZoneWidth / 2);


      if (centerX < leftBoundary) {
        direction = "on your left";
      } else if (centerX > rightBoundary) {
        direction = "on your right";
      } else {
        direction = "in front of you";
      }


      // // ✅ Navigation guidance based on both
      // String action;
      // if (distanceDesc.contains("very close")) {
      //   action = "Stop immediately.";
      // } else if (distanceDesc.contains("close")) {
      //   if (direction.contains("left")) {
      //     action = "Move slightly right.";
      //   } else if (direction.contains("right")) {
      //     action = "Move slightly left.";
      //   } else {
      //     action = "Slow down and move carefully.";
      //   }
      // } else if (distanceDesc.contains("medium")) {
      //   if (direction.contains("front")) {
      //     action = "You can go straight.";
      //   } else if (direction.contains("left")) {
      //     action = "You can go slightly right.";
      //   } else {
      //     action = "You can go slightly left.";
      //   }
      // } else {
      //   action = "Path is clear, you can go straight.";
      // }
      //
      // String finalCommand = "$label is $direction and $distanceDesc. $action";
      // debugPrint("🗣️ $finalCommand");
      // await speak(finalCommand);


      String action;
      if (distanceDesc.contains("very close")) {
        action = "Stop.";
      } else if (distanceDesc.contains("close")) {
        if (direction.contains("left")) {
          action = "Move right slightly.";
        } else if (direction.contains("right")) {
          action = "Move left slightly.";
        } else {
          action = "Move carefully.";
        }
      } else if (distanceDesc.contains("medium")) {
        action = "Proceed with caution.";
      } else {
        action = "Path ahead is clear.";
      }

      String finalCommand = "$label $direction, $distanceDesc. $action";
      debugPrint("🗣️ $finalCommand");
      if (mounted) {
        await speak(finalCommand); // Using local speak
        _recentlySpoken[label] = DateTime.now();
      }
    });
  }

  Future<void> speak(String text) async {
    // This local speak method is used by CameraScreen's logic
    await tts.setSpeechRate(0.5);
    await tts.setVolume(1.0);
    await tts.speak(text);
  }

  // Keep _renderBoxes and build methods as they were in the corrected version
  List<Widget> _renderBoxes() {
    if (_recognitions == null || !_controller.value.isInitialized) return [];
    final screenSize = MediaQuery.of(context).size;
    final previewSize = _controller.value.previewSize!;
    double factorX = screenSize.width / previewSize.height;
    double factorY = screenSize.height / previewSize.width;

    return _recognitions!.map((re) {
      final box = re['box'] as List;

      final double screenW = screenSize.width;
      final double screenH = screenSize.height;

      double left = box[0] * factorX;
      double top = box[1] * factorY;
      double width = (box[2] - box[0]) * factorX;
      double height = (box[3] - box[1]) * factorY;

      final double constrainedLeft = max(0.0, left.toDouble());
      final double constrainedTop = max(0.0, top.toDouble());
      final double constrainedWidth = min(width.toDouble(), (screenW - constrainedLeft).toDouble());
      final double constrainedHeight = min(height.toDouble(), (screenH - constrainedTop).toDouble());

      if (constrainedWidth <= 0 || constrainedHeight <= 0) {
        return Container();
      }


      return Positioned(
        left: constrainedLeft,
        top: constrainedTop,
        width: constrainedWidth,
        height: constrainedHeight,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.yellow, width: 2),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            "${re["class"]} ${(re["confidence"] * 100).toStringAsFixed(0)}%",
            style: const TextStyle(backgroundColor: Colors.yellow, color: Colors.black, fontSize: 12),
          ),
        ),
      );
    }).toList();
  }


  @override
  void dispose() {

    cancelShakeDetector(); // ✅ Cancel the mixin's detector
    _accelerometerSubscription?.cancel(); // Also cancel local sensor subscription

    _stabilityAlertTimer?.cancel();
    _speakTimer?.cancel();
    _processingTimer?.cancel();
    _failsafeTimer?.cancel();

    _receivePort?.close();
    _processingIsolate?.kill(priority: Isolate.immediate);
    if (_controller.value.isInitialized) {
      try {

        Future.value(_controller.stopImageStream());
      } catch (e) {
        debugPrint("Error stopping image stream: $e");
      }
    }
    Future.delayed(const Duration(milliseconds: 100), () => _controller.dispose());


    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String status;
    Color color;
    if (!_isPhoneStable) {
      status = "Hold Steady";
      color = Colors.redAccent;

    } else if (_isPhoneTilted) { // Sideways tilt
      status = "Hold Straight";
      color = Colors.orangeAccent;
    } else { // Stable and not tilted sideways

      status = "Ready";
      color = Colors.green;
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
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [

                      Text(
                        "Pose: x=${_pose[0].toStringAsFixed(2)} y=${_pose[1].toStringAsFixed(2)} z=${_pose[2].toStringAsFixed(2)}",
                        style: const TextStyle(color: Colors.white, fontSize: 16),
                      ),

                      const SizedBox(height: 6),
                      Container(
                        margin: const EdgeInsets.all(16),
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),

                        decoration: BoxDecoration(
                            color: color.withOpacity(0.8), // Using non-deprecated opacity
                            borderRadius: BorderRadius.circular(20)
                        ),

                        child: Text(status, style: const TextStyle(color: Colors.white, fontSize: 18)),
                      ),
                    ],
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

// ===============================================================

// Isolate code (no changes here)

// ===============================================================
void processingIsolateEntry(Map<String, dynamic> init) async {
  final sendPort = init['sendPort'] as SendPort;
  final yoloModelData = init['yoloModelData'] as Uint8List;
  final labels = init['labels'] as List<String>;

  const int inputSize = 320;
  const double confThreshold = 0.3;

  final isolateReceive = ReceivePort();
  sendPort.send(isolateReceive.sendPort);

  try {
    final interpreter = Interpreter.fromBuffer(yoloModelData);
    await for (final msg in isolateReceive) {
      if (msg is Map<String, dynamic>) {
        final img.Image cam = _convertRawImage(msg);
        final rotated = img.copyRotate(cam, angle: 90);
        final img.Image resized = img.copyResize(rotated, width: inputSize, height: inputSize);
        final Float32List input = imageToFloat32List(resized);
        final shape = interpreter.getOutputTensor(0).shape;
        final output = List.filled(shape.reduce((a, b) => a * b), 0.0).reshape(shape);
        interpreter.run(input.buffer.asUint8List(), output);
        final result = processYoloOutput(output, labels, confThreshold, rotated.width, rotated.height);
        sendPort.send(result);
      }
    }
  } catch (e) {
    sendPort.send('Error in isolate: $e');

  } finally {
    isolateReceive.close();

  }
}

Float32List imageToFloat32List(img.Image image) {

  var buffer = Float32List(1 * image.height * image.width * 3);
  var bufferView = Float32List.view(buffer.buffer);
  int pixelIndex = 0;
  for (var i = 0; i < image.height; i++) {
    for (var j = 0; j < image.width; j++) {
      var pixel = image.getPixel(j, i);
      bufferView[pixelIndex++] = pixel.r / 255.0;
      bufferView[pixelIndex++] = pixel.g / 255.0;
      bufferView[pixelIndex++] = pixel.b / 255.0;

    }
  }
  return buffer;
}

List<Map<String, dynamic>> processYoloOutput(List<dynamic> output, List<String> labels,
    double conf, int w, int h) {

  if (output.isEmpty || output[0].isEmpty || output[0][0].isEmpty) {
    return [];
  }

  final transposed =
  List.generate(output[0][0].length, (i) => List.generate(output[0].length, (j) => output[0][j][i]));
  List<Map<String, dynamic>> results = [];
  for (final box in transposed) {
    double maxScore = 0.0;
    int clsId = -1;

    if (box.length <= 4) { continue; }


    for (int i = 4; i < box.length; i++) {
      if (box[i] > maxScore) {
        maxScore = box[i];
        clsId = i - 4;
      }
    }

    if (maxScore > conf && clsId >= 0 && clsId < labels.length) {

      final cx = box[0] * w;
      final cy = box[1] * h;
      final bw = box[2] * w;
      final bh = box[3] * h;

      if (bw <= 0 || bh <= 0) { continue; }

      results.add({
        "class": labels[clsId],
        "confidence": maxScore,
        "box": [max<double>(0.0, (cx - bw / 2).toDouble()), max<double>(0.0, (cy - bh / 2).toDouble()), min<double>(w.toDouble(), (cx + bw / 2).toDouble()), min<double>(h.toDouble(), (cy + bh / 2).toDouble())],

        "area": bw * bh,
      });
    }
  }
  return results;
}


img.Image _convertRawImage(Map<String, dynamic> data) {
  final W = data['width'] as int;
  final H = data['height'] as int;
  final planes = data['planes'] as List<Uint8List>;
  final Y = planes[0];
  final U = planes[1];
  final V = planes[2];
  final yStride = data['strides'][0] as int;
  final uStride = data['strides'][1] as int;
  final vStride = data['strides'][2] as int;
  final uvPixelStride = data['uvPixelStride'] as int;

  final image = img.Image(width: W, height: H);

  for (int y = 0; y < H; y++) {
    final int uvRow = y ~/ 2;
    for (int x = 0; x < W; x++) {
      final int yIndex = y * yStride + x;
      final int uvCol = x ~/ 2;
      final int uIndex = uvRow * uStride + uvCol * uvPixelStride;
      final int vIndex = uvRow * vStride + uvCol * uvPixelStride;

      if (yIndex >= Y.length || uIndex >= U.length || vIndex >= V.length) {
        continue;
      }

      final int yValue = Y[yIndex];
      final int uValue = U[uIndex] - 128;
      final int vValue = V[vIndex] - 128;

      int r = (yValue + 1.13983 * vValue + 0.5).round().clamp(0, 255);
      int g = (yValue - 0.39465 * uValue - 0.58060 * vValue + 0.5).round().clamp(0, 255);
      int b = (yValue + 2.03211 * uValue + 0.5).round().clamp(0, 255);


      image.setPixelRgb(x, y, r, g, b);
    }
  }
  return image;

}


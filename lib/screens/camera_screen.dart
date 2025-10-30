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
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with ShakeDetectorMixin {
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
  final Duration _throttleInterval = const Duration(milliseconds: 1000);
  CameraImage? _latestImage;
  Timer? _processingTimer;
  Timer? _failsafeTimer;

  StreamSubscription? _accelerometerSubscription;
  bool _isPhoneStable = true;
  Timer? _stabilityAlertTimer;
  bool _alertSpoken = false;
  static const double _motionThreshold = 2.5;
  bool _isPhoneTilted = false;
  static const double _tiltThreshold = 4.5;

  // Pose (from SLAM or native)
  List<double> _pose = [0.0, 0.0, 0.0];
  Timer? _poseTimer;

  // === DQN related ===
  late Interpreter _dqnInterpreter;
  static const int STATE_DIM = 8;
  static const int NUM_ACTIONS = 4;
  bool _dqnReady = false;

  @override
  void initState() {
    super.initState();
    _initializeControllerFuture = _initializeCamera();
    initShakeDetector();
    initDqnInterpreter(); // ✅ Initialize DQN model here
  }

  // === DQN Initialization ===
  Future<void> initDqnInterpreter() async {
    try {
      final modelData = await rootBundle.load('assets/dqn_model_quant.tflite');
      _dqnInterpreter = Interpreter.fromBuffer(modelData.buffer.asUint8List());
      _dqnReady = true;
      debugPrint("✅ DQN model loaded successfully");
    } catch (e) {
      debugPrint("❌ Error loading DQN model: $e");
    }
  }

  List<double> runDqn(List<double> state) {
    if (!_dqnReady) return List.filled(NUM_ACTIONS, 0.0);
    var input = [state];
    var output = List.filled(NUM_ACTIONS, 0.0).reshape([1, NUM_ACTIONS]);
    _dqnInterpreter.run(input, output);
    return List<double>.from(output[0]);
  }

  int selectAction(List<double> state) {
    final qvals = runDqn(state);
    final best = qvals.indexOf(qvals.reduce(max));
    return best;
  }

  // === Camera initialization ===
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
      _initializeSensors();

      _poseTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
        final p = nativeBridge.getPoseFromNative();
        setState(() => _pose = p);
      });
    } catch (e) {
      debugPrint("Camera init failed: $e");
    }
  }

  // === Sensors (tilt & stability) ===
  void _initializeSensors() {
    _accelerometerSubscription?.cancel();
    _accelerometerSubscription = accelerometerEventStream().listen((event) {
      double magnitude = sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
      bool stable = (magnitude - 9.8).abs() < _motionThreshold;
      bool tilted = (event.x).abs() > _tiltThreshold;

      if (_isPhoneStable != stable || _isPhoneTilted != tilted) {
        if (mounted) {
          setState(() {
            _isPhoneStable = stable;
            _isPhoneTilted = tilted;
          });
        }
      }
    });

    _stabilityAlertTimer?.cancel();
    _stabilityAlertTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (!mounted || _alertSpoken) return;
      if (!_isPhoneStable) {
        speak("Please hold phone steady");
        _alertSpoken = true;
      } else if (_isPhoneTilted) {
        speak("Please hold phone straight");
        _alertSpoken = true;
      }
    });
  }

  // === Isolate setup for YOLO ===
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
        _processingTimer ??= Timer.periodic(_throttleInterval, (timer) {
          if (_latestImage != null && !_isProcessing) _sendFrameToIsolate(_latestImage!);
        });
      } else if (msg is List<Map<String, dynamic>>) {
        if (mounted) setState(() => _recognitions = msg);
        _isProcessing = false;
      } else if (msg is String && msg.startsWith('Error')) {
        debugPrint("ISOLATE: $msg");
        _isProcessing = false;
      }
    });
  }

  void _sendFrameToIsolate(CameraImage img) {
    if (_sendPort == null || _isProcessing) return;
    _isProcessing = true;
    _failsafeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _isProcessing) {
        debugPrint("Failsafe triggered.");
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

  // === Speak timer — integrate DQN ===
  void _startSpeakTimer() {
    _speakTimer = Timer.periodic(const Duration(seconds: 3), (timer) async {
      if (!mounted || _recognitions == null || _recognitions!.isEmpty) return;

      // sort largest object
      _recognitions!.sort((a, b) => (b['area'] as double).compareTo(a['area'] as double));
      final obj = _recognitions!.first;
      final box = obj['box'];
      final label = obj['class'];

      double frameW = _controller.value.previewSize?.height ?? 320.0;
      double frameH = _controller.value.previewSize?.width ?? 240.0;

      double x1 = box[0], y1 = box[1], x2 = box[2], y2 = box[3];
      double objW = x2 - x1, objH = y2 - y1;
      double objArea = objW * objH;
      double totalArea = frameW * frameH;
      double areaRatio = (totalArea > 0) ? (objArea / totalArea) : 0.0;
      double centerX = (x1 + x2) / 2;

      if (_recentlySpoken.containsKey(label) &&
          DateTime.now().difference(_recentlySpoken[label]!) <
              const Duration(seconds: 5)) return;

      // normalize features for DQN
      double objCxNorm = centerX / frameW;
      double objCyNorm = ((y1 + y2) / 2) / frameH;
      double objAreaNorm = min(1.0, areaRatio);
      double yawNorm = ((_pose[0]) % 6.28) / 6.28;
      double zDist = _pose[2];

      final state = <double>[
        _pose[0] / 5.0,
        _pose[1] / 5.0,
        _pose[2] / 3.0,
        objCxNorm,
        objCyNorm,
        objAreaNorm,
        yawNorm,
        _isPhoneStable ? 1.0 : 0.0,
      ];

      int action = _dqnReady ? selectAction(state) : 1; // forward default
      if (objAreaNorm > 0.6 || zDist < 0.5) action = 0;

      String command;
      switch (action) {
        case 0:
          command = "Stop immediately.";
          break;
        case 1:
          command = "Path clear, move forward.";
          break;
        case 2:
          command = "Turn slightly left.";
          break;
        case 3:
          command = "Turn slightly right.";
          break;
        default:
          command = "Hold position.";
      }

      String sentence = "$label detected. $command";
      debugPrint("🗣️ $sentence");
      await speak(sentence);
      _recentlySpoken[label] = DateTime.now();
    });
  }

  Future<void> speak(String text) async {
    try {
      await tts.awaitSpeakCompletion(true); // Wait for ongoing speech to finish
      await tts.setLanguage("en-US");
      await tts.setSpeechRate(0.5);
      await tts.setVolume(1.0);
      await tts.setPitch(1.0);
      debugPrint("🔊 Speaking: $text");
      await tts.speak(text);
    } catch (e) {
      debugPrint("❌ TTS error: $e");
    }
  }



  // === Render bounding boxes ===
  List<Widget> _renderBoxes() {
    if (_recognitions == null || !_controller.value.isInitialized) return [];
    final screenSize = MediaQuery.of(context).size;
    final previewSize = _controller.value.previewSize!;
    double factorX = screenSize.width / previewSize.height;
    double factorY = screenSize.height / previewSize.width;

    return _recognitions!.map((re) {
      final box = re['box'] as List;
      double left = box[0] * factorX;
      double top = box[1] * factorY;
      double width = (box[2] - box[0]) * factorX;
      double height = (box[3] - box[1]) * factorY;
      return Positioned(
        left: left,
        top: top,
        width: width,
        height: height,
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
    cancelShakeDetector();
    _accelerometerSubscription?.cancel();
    _stabilityAlertTimer?.cancel();
    _speakTimer?.cancel();
    _processingTimer?.cancel();
    _failsafeTimer?.cancel();
    _receivePort?.close();
    _processingIsolate?.kill(priority: Isolate.immediate);
    if (_controller.value.isInitialized) {
      _controller.stopImageStream();
    }
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String status;
    Color color;
    if (!_isPhoneStable) {
      status = "Hold Steady";
      color = Colors.redAccent;
    } else if (_isPhoneTilted) {
      status = "Hold Straight";
      color = Colors.orangeAccent;
    } else {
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
                          color: color.withOpacity(0.8),
                          borderRadius: BorderRadius.circular(20),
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

// ======================= YOLO isolate helper functions =======================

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
  int i = 0;
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      var p = image.getPixel(x, y);
      buffer[i++] = p.r / 255.0;
      buffer[i++] = p.g / 255.0;
      buffer[i++] = p.b / 255.0;
    }
  }
  return buffer;
}

List<Map<String, dynamic>> processYoloOutput(List<dynamic> output, List<String> labels,
    double conf, int w, int h) {
  if (output.isEmpty || output[0].isEmpty || output[0][0].isEmpty) return [];
  final transposed =
  List.generate(output[0][0].length, (i) => List.generate(output[0].length, (j) => output[0][j][i]));
  List<Map<String, dynamic>> results = [];
  for (final box in transposed) {
    double maxScore = 0.0;
    int clsId = -1;
    if (box.length <= 4) continue;
    for (int i = 4; i < box.length; i++) {
      if (box[i] > maxScore) {
        maxScore = box[i];
        clsId = i - 4;
      }
    }
    if (maxScore > conf && clsId >= 0 && clsId < labels.length) {
      final cx = box[0] * w, cy = box[1] * h, bw = box[2] * w, bh = box[3] * h;
      results.add({
        "class": labels[clsId],
        "confidence": maxScore,
        "box": [
          max<double>(0.0, (cx - bw / 2).toDouble()),
          max<double>(0.0, (cy - bh / 2).toDouble()),
          min<double>(w.toDouble(), (cx + bw / 2).toDouble()),
          min<double>(h.toDouble(), (cy + bh / 2).toDouble()),
        ],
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
    final uvRow = y ~/ 2;
    for (int x = 0; x < W; x++) {
      final yIndex = y * yStride + x;
      final uvCol = x ~/ 2;
      final uIndex = uvRow * uStride + uvCol * uvPixelStride;
      final vIndex = uvRow * vStride + uvCol * uvPixelStride;
      if (yIndex >= Y.length || uIndex >= U.length || vIndex >= V.length) continue;
      final yValue = Y[yIndex];
      final uValue = U[uIndex] - 128;
      final vValue = V[vIndex] - 128;
      int r = (yValue + 1.13983 * vValue + 0.5).round().clamp(0, 255);
      int g = (yValue - 0.39465 * uValue - 0.58060 * vValue + 0.5).round().clamp(0, 255);
      int b = (yValue + 2.03211 * uValue + 0.5).round().clamp(0, 255);
      image.setPixelRgb(x, y, r, g, b);
    }
  }
  return image;
}

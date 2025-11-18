// lib/screens/camera_screen.dart
import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
// import 'package:flutter_tts/flutter_tts.dart'; // Removed
import 'package:sensors_plus/sensors_plus.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:provider/provider.dart'; // Added
import '../shake_detector.dart';
import 'native_bridge.dart' as nativeBridge;

// Added imports for services and provider
import '../services/tts_service.dart';
import '../services/localization_service.dart';
import '../providers/settings_provider.dart';

class CameraScreen extends StatefulWidget {
  final CameraDescription camera;
  const CameraScreen({super.key, required this.camera});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with ShakeDetectorMixin {
  late CameraController _controller;
  late Future<void> _initializeControllerFuture;



  // --- Service variables ---
  late TtsService _ttsService;
  late LocalizationService _localization;
  late SettingsProvider _settings;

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

  List<double> _pose = [0.0, 0.0, 0.0];
  Timer? _poseTimer;

  // ===Distance===
  double _prevArea = 0;
  DateTime _prevTime = DateTime.now();


  // === DQN ===
  late Interpreter _dqnInterpreter;
  static const int STATE_DIM = 8;
  static const int NUM_ACTIONS = 4;
  bool _dqnReady = false;

  // === Flashlight ===
  bool _torchOn = false;
  bool _flashSwitching = false;


  @override
  void initState() {
    super.initState();
    // Note: Services are initialized in didChangeDependencies
    _initializeControllerFuture = _initializeCamera();
    initShakeDetector();
    initDqnInterpreter();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Initialize services here, as context is available
    _ttsService = Provider.of<TtsService>(context);
    _localization = Provider.of<LocalizationService>(context);
    _settings = Provider.of<SettingsProvider>(context, listen: false); // No need to listen

    // Pass language to shake detector
    setShakeDetectorLanguage(_settings.shortLanguageCode, _settings.languageCode);
  }

  // =======================
// Distance Score Function
// =======================
  double computeDistanceScore(double area) {
    final now = DateTime.now();
    final dt = now.difference(_prevTime).inMilliseconds / 1000.0;

    // Movement speed of object (approaching or going away)
    double speed = (area - _prevArea) / (dt == 0 ? 0.001 : dt);

    // Save for next call
    _prevArea = area;
    _prevTime = now;

    // Base distance score from actual bounding box area
    double sizeScore;
    if (area > 90000) {
      sizeScore = 1.0;        // extremely close
    } else if (area > 50000) {
      sizeScore = 0.8;        // close
    } else if (area > 20000) {
      sizeScore = 0.5;        // medium
    } else {
      sizeScore = 0.2;        // far
    }

    // Speed-based adjustment (stabilized)
    double speedScore = (speed * 0.00002).clamp(-0.2, 0.2);

    // Combined score
    return sizeScore + speedScore;
  }


  // === DQN init ===
  Future<void> initDqnInterpreter() async {
    try {
      final modelData = await rootBundle.load('assets/dqn_model_quant_1500.tflite');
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

  // === Camera init ===
  Future<void> _initializeCamera() async {
    _controller = CameraController(widget.camera, ResolutionPreset.medium, enableAudio: false);
    await _controller.initialize();

    // Use service
    // Wait for services to be ready before speaking
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ttsService.speak('cameraOpened');
    });

    nativeBridge.initNativeEngine();

    try {
      await _startProcessingIsolate();

      if (mounted) {
        _controller.startImageStream((image) {
          _latestImage = image;
          final double now = DateTime.now().millisecondsSinceEpoch.toDouble() / 1000.0;
          nativeBridge.sendImuToNative(0.0, 0.0, 9.8, 0.0, 0.0, 0.0, now);
          _checkLightLevel(image); // ✅ flashlight auto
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

  // === Flashlight helpers ===
  Future<void> _setTorch(bool on) async {
    try {
      if (_controller.value.isInitialized) {

        // Prevent multiple toggles
        if (_flashSwitching) return;
        _flashSwitching = true;

        // Pause TTS temporarily
        _ttsService.stop();   // <-- prevents voice cutting

        await _controller.setFlashMode(on ? FlashMode.torch : FlashMode.off);
        setState(() => _torchOn = on);

        // Camera needs stabilization time
        await Future.delayed(const Duration(milliseconds: 300));

        // Now allow speaking again
        _flashSwitching = false;

        if (on) {
          _ttsService.speak('torchOn');
        }
      }
    } catch (e) {
      debugPrint("⚠ Flashlight error: $e");
      _flashSwitching = false;
    }
  }


  void _checkLightLevel(CameraImage image) {
    try {
      final plane = image.planes.first;
      final bytes = plane.bytes;
      int step = max(1, bytes.length ~/ 4000);
      double avg = 0;
      int count = 0;
      for (int i = 0; i < bytes.length; i += step) {
        avg += bytes[i];
        count++;
      }
      avg /= count;

      if (avg < 30 && !_torchOn) {
        _setTorch(true);
      } else if (avg > 80 && _torchOn) {
        _setTorch(false);
      }
    } catch (e) {
      debugPrint("⚠ Light check error: $e");
    }
  }

  // === Sensors ===
  // === Sensors ===
  // === Sensors (with tilt voice + detection block) ===
  void _initializeSensors() {
    _accelerometerSubscription?.cancel();
    _accelerometerSubscription = accelerometerEventStream().listen((event) async {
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

      // 🚫 If tilted: stop detection + keep speaking repeatedly
      if (tilted) {
        if (!_alertSpoken) {
          _alertSpoken = true;
          _recognitions = [];
          try {
            if (_controller.value.isStreamingImages) {
              await _controller.stopImageStream();
              debugPrint("🛑 Detection paused due to tilt");
            }
          } catch (_) {}
          _ttsService.speakText("Please hold phone straight.");
        }
      } else {
        if (_alertSpoken) {
          _alertSpoken = false;
          try {
            if (!_controller.value.isStreamingImages) {
              await _controller.startImageStream((image) {
                _latestImage = image;
                final double now = DateTime.now().millisecondsSinceEpoch.toDouble() / 1000.0;
                nativeBridge.sendImuToNative(0.0, 0.0, 9.8, 0.0, 0.0, 0.0, now);
                _checkLightLevel(image);
              });
              debugPrint("▶ Detection resumed");
            }
          } catch (_) {}
        }
      }
    });

    // 🔁 Repeat warning every 4 seconds while tilted
    _stabilityAlertTimer?.cancel();
    _stabilityAlertTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (!mounted) return;
      if (_isPhoneTilted) {
        _ttsService.speakText("Please hold phone straight.");
      }
    });
  }





  // === YOLO Isolate ===
  Future<void> _startProcessingIsolate() async {
    _receivePort = ReceivePort();
    final yoloData = await rootBundle.load('assets/best.tflite');
    final labelsData = await rootBundle.loadString('assets/labels.txt');
    final labels = labelsData.split('\n').where((e) => e.isNotEmpty).toList();

    _processingIsolate = await Isolate.spawn(
      processingIsolateEntry,
      {
        'sendPort': _receivePort!.sendPort,
        'yoloModelData': yoloData.buffer.asUint8List(),
        'labels': labels
      },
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
      }
    });
  }

  void _sendFrameToIsolate(CameraImage img) {
    if (_sendPort == null || _isProcessing || _isPhoneTilted) return; // <-- block here

    _isProcessing = true;
    _sendPort!.send({
      'width': img.width,
      'height': img.height,
      'planes': img.planes.map((p) => p.bytes).toList(),
      'strides': img.planes.map((p) => p.bytesPerRow).toList(),
      'uvPixelStride': img.planes[1].bytesPerPixel ?? 1,
    });
  }


  // === Speak timer (direction-aware) ===
  // === Speak timer (direction-aware, queued, non-overlapping) ===
  // === Speak timer (direction + distance aware) ===
  // === Speak timer (distance + z-depth + non-overlapping) ===
  // lib/screens/camera_screen.dart

  void _startSpeakTimer() {
    bool _isSpeaking = false;
    final List<Map<String, dynamic>> _speechQueue = [];
    final Duration _repeatSuppress = const Duration(seconds: 6);

    Future<void> processQueue() async {
      if (_isSpeaking || _speechQueue.isEmpty) return;
      _isSpeaking = true;
      final sentence = _speechQueue.removeAt(0)['text'] as String;
      try {
        await _ttsService.speakRaw(sentence);
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 500));
      _isSpeaking = false;
      processQueue();
    }

    void enqueue(String text) {
      _speechQueue.add({'text': text});
      processQueue();
    }

    _speakTimer?.cancel();
    _speakTimer = Timer.periodic(const Duration(seconds: 3), (timer) async {
      if (!mounted) return;
      if (_flashSwitching) return;
      if (_recognitions == null || _recognitions!.isEmpty) return;

      final String shortLang = _settings.shortLanguageCode;

      // =====================================================
// 1️⃣ FILTER OUT FLOOR → KEEP ONLY REAL OBJECTS
// =====================================================
      final realObjects = _recognitions!.where((r) {
        final cls = r["class"].toString().trim().toLowerCase();

        // treat these as FLOOR:
        if (cls == "floor") return false;
        if (cls == "ground") return false;
        if (cls.contains("floor")) return false;
        if (cls.contains("ground")) return false;

        return true; // keep other objects
      }).toList();


      // =====================================================
      // 2️⃣ IF NO OBJECTS → ONLY FLOOR → PATH CLEAR
      // =====================================================
      if (realObjects.isEmpty) {
        final String tLabel = _localization.getLabel("floor", shortLang);
        final String tAction = _localization.get("clearAction", shortLang);

        final String sentence = "$tLabel detected. $tAction.";
        enqueue(sentence);

        _recentlySpoken["floor"] = DateTime.now();
        return;
      }

      // =====================================================
      // 3️⃣ SORT REAL OBJECTS BY LARGEST AREA
      // =====================================================
      realObjects.sort(
              (a, b) => (b['area'] as double).compareTo(a['area'] as double));

      final first = realObjects.first;
      final label = first['class'] as String;

      // =====================================================
      // 4️⃣ SUPPRESS REPEATING SAME OBJECT NAME
      // =====================================================
      final lastSpoken = _recentlySpoken[label];
      if (lastSpoken != null &&
          DateTime.now().difference(lastSpoken) < _repeatSuppress) {
        return;
      }

      // =====================================================
      // 5️⃣ POSITION + DISTANCE LOGIC (FINAL CLEAN VERSION)
      // =====================================================
      final box = first['box'] as List;

      double frameW = _controller.value.previewSize!.width;
      double frameH = _controller.value.previewSize!.height;

      double x1 = box[0];
      double y1 = box[1];
      double x2 = box[2];
      double y2 = box[3];

      double centerX = (x1 + x2) / 2;

// -------- POSITION → left / center / right --------
      String positionKey;
      if (centerX < frameW * 0.33) {
        positionKey = "left";
      } else if (centerX > frameW * 0.66) {
        positionKey = "right";
      } else {
        positionKey = "center";
      }

// -------- DISTANCE (based on bounding box size) --------
      double boxW = (x2 - x1).abs();
      double boxH = (y2 - y1).abs();

      double widthRatio = boxW / frameW;
      double heightRatio = boxH / frameH;

      String distanceKey;
      String actionKey;

// VERY NEAR
      if (widthRatio > 0.70 || heightRatio > 0.70) {
        distanceKey = "very near";

        if (positionKey == "center")
          actionKey = "stopAction";
        else if (positionKey == "left")
          actionKey = "moveRightAction";
        else
          actionKey = "moveLeftAction";
      }

// NEAR
      else if (widthRatio > 0.45 || heightRatio > 0.45) {
        distanceKey = "near";

        if (positionKey == "center")
          actionKey = "moveLeftAction";   // small danger
        else if (positionKey == "left")
          actionKey = "moveRightAction";
        else
          actionKey = "moveLeftAction";
      }

// FAR / AHEAD
      else {
        distanceKey = "ahead";

        if (positionKey == "center")
          actionKey = "clearAction";    // move forward
        else if (positionKey == "left")
          actionKey = "moveRightAction";
        else
          actionKey = "moveLeftAction";
      }


      // =====================================================
      // 6️⃣ LOCALIZED SPEECH OUTPUT
      // =====================================================
      final String tLabel = _localization.getLabel(label, shortLang);
      final String tDistance = _localization.get(distanceKey, shortLang);
      final String tPosition = _localization.get(positionKey, shortLang);
      final String tAction = _localization.get(actionKey, shortLang);

      final sentence = _localization.get('detectionAlert', shortLang, {
        'label': tLabel,
        'distance': tDistance,
        'position': tPosition,
        'action': tAction,
      });

      enqueue(sentence);
      _recentlySpoken[label] = DateTime.now();
    });
  }







  // === Render Boxes ===
  List<Widget> _renderBoxes() {

    if (_recognitions == null || !_controller.value.isInitialized) return [];
    final screenSize = MediaQuery.of(context).size;
    final previewSize = _controller.value.previewSize!;
    double factorX = screenSize.width / previewSize.height;
    double factorY = screenSize.height / previewSize.width;

    return _recognitions!.map((re) {
      if (re["class"].toString().toLowerCase() == "floor") {
        return const SizedBox.shrink();
      }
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

    // Get lang code from provider so the UI text rebuilds on change
    String lang = Provider.of<SettingsProvider>(context).shortLanguageCode;

    if (!_isPhoneStable) {
      status = _localization.get('statusSteady', lang); // Localize
      color = Colors.redAccent;
    } else if (_isPhoneTilted) {
      status = _localization.get('statusStraight', lang); // Localize
      color = Colors.orangeAccent;
    } else {
      status = _localization.get('statusReady', lang); // Localize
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
                Positioned(
                  top: 40,
                  right: 20,
                  child: IconButton(
                    icon: Icon(
                      _torchOn ? Icons.flash_on : Icons.flash_off,
                      color: Colors.white,
                      size: 32,
                    ),
                    onPressed: () => _setTorch(!_torchOn),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    margin: const EdgeInsets.all(16),
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                    decoration: BoxDecoration(
                        color: color.withOpacity(0.8),
                        borderRadius: BorderRadius.circular(20)),
                    child: Text(status, style: const TextStyle(color: Colors.white, fontSize: 18)),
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
// This entire section is UNCHANGED.
// ===========================================================================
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
  var buffer = Float32List(image.height * image.width * 3);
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

List<Map<String, dynamic>> processYoloOutput(List<dynamic> output, List<String> labels, double conf, int w, int h) {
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
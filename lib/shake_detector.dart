// lib/shake_detector.dart
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
// import 'package:url_launcher/url_launcher.dart'; // Not needed now
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_tts/flutter_tts.dart';
// import 'package:flutter_sms/flutter_sms.dart'; // REMOVE
import 'package:telephony/telephony.dart';     // ✅ ADD
import 'package:permission_handler/permission_handler.dart';

// Make sure Telephony instance is created outside the method if needed globally
// Or create it locally as needed.
final Telephony telephony = Telephony.instance;


mixin ShakeDetectorMixin<T extends StatefulWidget> on State<T> {
  // ... (other mixin variables and methods remain the same) ...
  StreamSubscription? _accelSubscription;
  List<double> _accelerometerMagnitudes = [];
  DateTime? _lastShakeTime;
  final double _shakeThreshold = 25.0;
  final int _shakeCountThreshold = 3;
  final Duration _shakeWindow = const Duration(seconds: 3);
  final Duration _cooldown = const Duration(seconds: 10);
  final FlutterTts _tts = FlutterTts();

  void initShakeDetector() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_accelSubscription == null && mounted) {
        _startShakeDetection();
        debugPrint("Shake detector initialized.");
      }
    });
  }

  void cancelShakeDetector() {
    _accelSubscription?.cancel();
    _accelSubscription = null;
    debugPrint("Shake detector cancelled.");
  }

  Future<void> _speak(String text) async {
    await _tts.setSpeechRate(0.5);
    await _tts.setVolume(1.0);
    await _tts.speak(text);
  }

  void _startShakeDetection() {
    // ... (Shake detection logic remains the same) ...
    _accelSubscription?.cancel();
    _accelSubscription = accelerometerEventStream().listen((event) {
      if (!mounted) return;

      double magnitude = sqrt(pow(event.x, 2) + pow(event.y, 2) + pow(event.z, 2));
      final now = DateTime.now();
      _accelerometerMagnitudes.add(magnitude);
      const maxSamples = 120;
      if (_accelerometerMagnitudes.length > maxSamples) {
        _accelerometerMagnitudes = _accelerometerMagnitudes.sublist(_accelerometerMagnitudes.length - maxSamples);
      }

      int peakCount = 0;
      bool wasRising = false;
      final relevantMagnitudes = _accelerometerMagnitudes;
      for (int i = 1; i < relevantMagnitudes.length; i++) {
        bool currentlyAbove = relevantMagnitudes[i] > _shakeThreshold;
        bool previouslyAbove = relevantMagnitudes[i - 1] > _shakeThreshold;
        if (currentlyAbove && !previouslyAbove) { wasRising = true; }
        if (!currentlyAbove && wasRising) { peakCount++; wasRising = false; }
      }

      bool onCooldown = _lastShakeTime != null && now.difference(_lastShakeTime!) < _cooldown;

      if (peakCount >= _shakeCountThreshold && !onCooldown) {
        debugPrint("Shake Detected via Mixin! Triggering contact...");
        _triggerEmergencyContact(); // Call the updated method
        _lastShakeTime = now;
        _accelerometerMagnitudes.clear();
      } else if (peakCount >= _shakeCountThreshold && onCooldown) {
        debugPrint("Shake detected but on cooldown.");
      }
    },
        onError: (error){ debugPrint("Accelerometer Error: $error"); },
        cancelOnError: false
    );
    debugPrint("Shake detector started listening.");
  }


  // ✅ UPDATED: Uses the 'telephony' package to send directly
  Future<void> _triggerEmergencyContact() async {
    final prefs = await SharedPreferences.getInstance();
    final String? caregiverNumber = prefs.getString('caregiver_number');

    debugPrint("Attempting to trigger emergency via Mixin (Telephony). Caregiver Number: $caregiverNumber");

    if (caregiverNumber == null || caregiverNumber.isEmpty) {
      await _speak("Emergency number not set. Please set it in settings.");
      debugPrint("Emergency contact failed: Number not set.");
      return;
    }

    String message = "Emergency alert! Need assistance."; // The message
    // TODO: Optionally add location data

    // --- SMS Permission Check (Still needed) ---
    var status = await Permission.sms.status;
    if (!status.isGranted) {
      debugPrint("SMS permission not granted. Requesting...");
      status = await Permission.sms.request();
      if (!status.isGranted) {
        await _speak("SMS permission denied. Cannot send emergency message.");
        debugPrint("SMS permission denied after request.");
        return;
      }
      debugPrint("SMS permission granted.");
    }
    // --- End Permission Check ---

    // Clean the number
    final String cleanedNumber = caregiverNumber.replaceAll(RegExp(r'[^0-9+]'), '');

    await _speak("Emergency detected. Sending message to caregiver."); // Announce action

    try {
      // Send SMS directly using telephony
      await telephony.sendSms(
        to: cleanedNumber,
        message: message,
        isMultipart: true, // Allows longer messages if needed
      );
      debugPrint("Telephony: SMS send initiated to $cleanedNumber.");
      // Confirmation is harder as sending happens in background. Assume initiated.
      // await _speak("Message sending initiated.");

    } catch (error) {
      await _speak("Error sending emergency message.");
      debugPrint("Error sending SMS using telephony: $error");
    }
  }
}
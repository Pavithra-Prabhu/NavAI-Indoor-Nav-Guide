// lib/shake_detector.dart
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
// import 'package:url_launcher/url_launcher.dart'; // REMOVED
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:telephony/telephony.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_phone_direct_caller/flutter_phone_direct_caller.dart'; // ✅ ADDED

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
  final Telephony _telephony = Telephony.instance;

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
        debugPrint("Shake Detected via Mixin! Triggering emergency sequence...");
        _triggerEmergencyContact();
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

  // ✅ UPDATED: Uses flutter_phone_direct_caller for the call part
  Future<void> _triggerEmergencyContact() async {
    final prefs = await SharedPreferences.getInstance();
    final String? caregiverNumber = prefs.getString('caregiver_number');

    debugPrint("Attempting hybrid emergency. Caregiver: $caregiverNumber");

    if (caregiverNumber == null || caregiverNumber.isEmpty) {
      await _speak("Emergency number not set. Please set it in settings.");
      debugPrint("Emergency contact failed: Number not set.");
      return;
    }

    // --- 1. Check ALL Required Permissions ---
    var smsStatus = await Permission.sms.status;
    var phoneStatus = await Permission.phone.status;

    if (!smsStatus.isGranted || !phoneStatus.isGranted) {
      debugPrint("Requesting SMS and Phone permissions...");
      Map<Permission, PermissionStatus> statuses = await [
        Permission.sms,
        Permission.phone,
      ].request();

      if (statuses[Permission.sms] != PermissionStatus.granted || statuses[Permission.phone] != PermissionStatus.granted) {
        await _speak("SMS and Phone permissions are required to send emergency alerts.");
        debugPrint("Permissions denied. Aborting emergency action.");
        return;
      }
    }
    debugPrint("SMS and Phone permissions are granted.");

    // Clean the number
    final String cleanedNumber = caregiverNumber.replaceAll(RegExp(r'[^0-9+]'), '');

    await _speak("Emergency detected. Sending alert and calling caregiver.");

    // --- 2. Send the Automated SMS (using telephony) ---
    String message = "Emergency alert from NavAI. User triggered alert, may be unresponsive. Please call back or check on them.";
    // TODO: Add location data if available

    bool smsSentSuccessfully = false; // Flag to track SMS status
    try {
      await _telephony.sendSms(
        to: cleanedNumber,
        message: message,
        isMultipart: true,
      );
      debugPrint("Telephony: SMS send initiated to $cleanedNumber.");
      smsSentSuccessfully = true; // Assume initiated if no immediate error
    } catch (e) {
      debugPrint("Error sending SMS using telephony: $e");
      await _speak("Error sending SMS alert."); // Inform user about SMS failure
      // Continue to call anyway
    }

    // --- 3. Initiate the Direct Call ---
    // Add a short delay AFTER attempting SMS
    await Future.delayed(const Duration(seconds: 3));

    try {
      // Use flutter_phone_direct_caller to initiate the call directly
      bool? called = await FlutterPhoneDirectCaller.callNumber(cleanedNumber);
      debugPrint("Direct call initiated to $cleanedNumber. Success flag: $called");
      if (called != true) {
        // This might happen if the OS blocks it, or number is invalid
        await _speak("Could not initiate phone call automatically.");
      }
      // No need to check canLaunchUrl for direct caller

    } catch (e) {
      await _speak("Error making emergency call.");
      debugPrint("Error using FlutterPhoneDirectCaller: $e");
    }
  }
}
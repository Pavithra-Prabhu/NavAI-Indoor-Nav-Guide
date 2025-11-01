// lib/providers/settings_provider.dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsProvider with ChangeNotifier {
  String _languageCode = 'en-US'; // Default
  String _caregiverNumber = '';

  String get languageCode => _languageCode;
  String get caregiverNumber => _caregiverNumber;

  // Helper for speech_to_text, which uses 'en_US' format
  String get sttLocaleId => _languageCode.replaceAll('-', '_');
  // Helper for localization, which just uses 'en' or 'kn'
  String get shortLanguageCode => _languageCode.split('-')[0];

  bool _isInitialized = false;

  SettingsProvider() {
    loadSettings();
  }

  Future<void> loadSettings() async {
    if (_isInitialized) return;

    final prefs = await SharedPreferences.getInstance();
    _languageCode = prefs.getString('language_code') ?? 'en-US';
    _caregiverNumber = prefs.getString('caregiver_number') ?? '';
    _isInitialized = true;
    notifyListeners();
  }

  Future<void> setLanguage(String newCode) async {
    _languageCode = newCode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('language_code', newCode);
    notifyListeners();
  }

  Future<void> setCaregiverNumber(String number) async {
    _caregiverNumber = number;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('caregiver_number', number);
    notifyListeners();
  }
}
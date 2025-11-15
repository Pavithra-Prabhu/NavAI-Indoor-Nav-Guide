// lib/services/tts_service.dart
import 'package:flutter_tts/flutter_tts.dart';
import '../providers/settings_provider.dart';
import 'localization_service.dart';

class TtsService {
  final FlutterTts _tts = FlutterTts();
  final SettingsProvider _settings;
  final LocalizationService _localization;

  TtsService(this._settings, this._localization) {
    // Stop any speech when settings change (e.g., language switch)
    _settings.addListener(() {
      _tts.stop();
    });
  }

  Future<void> speakText(String text) async {
    await _tts.stop();
    await _tts.awaitSpeakCompletion(true);
    await _tts.setLanguage(_settings.languageCode);
    await _tts.setSpeechRate(0.5);
    await _tts.setPitch(1.0);
    await _tts.speak(text);
  }


  /// Speaks a localized string based on its key.
  Future<void> speak(String key, [Map<String, String> args = const {}]) async {
    try {
      final langCode = _settings.languageCode; // e.g., 'en-US' or 'kn-IN'
      final shortLang = _settings.shortLanguageCode; // e.g., 'en' or 'kn'

      // Get the translated text from the localization service
      String text = _localization.get(key, shortLang, args);

      await _tts.stop(); // Stop previous speech
      await _tts.awaitSpeakCompletion(true);
      await _tts.setLanguage(langCode);
      await _tts.setSpeechRate(0.5);
      await _tts.setPitch(1.0);
      await _tts.speak(text);
    } catch (e) {
      print("❌ TTS error: $e");
    }
  }

  /// Speaks a raw, non-translated string. Use sparingly.
  Future<void> speakRaw(String text) async {
    try {
      await _tts.stop();
      await _tts.awaitSpeakCompletion(true);
      await _tts.setLanguage(_settings.languageCode);
      await _tts.setSpeechRate(0.5);
      await _tts.setPitch(1.0);
      await _tts.speak(text);
    } catch (e) {
      print("❌ TTS error: $e");
    }
  }

  Future<void> stop() async {
    await _tts.stop();
  }
}
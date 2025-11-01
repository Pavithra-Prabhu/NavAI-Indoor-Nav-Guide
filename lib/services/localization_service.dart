// lib/services/localization_service.dart
class LocalizationService {
  static final LocalizationService _instance = LocalizationService._internal();
  factory LocalizationService() => _instance;
  LocalizationService._internal();

  static const Map<String, Map<String, String>> _localizedValues = {
    // ================== ENGLISH ==================
    'en': {
      // --- General ---
      'language': 'English',
      'error': 'Error',
      'notSet': 'Not Set',

      // --- Home Screen ---
      'homeGreeting': 'Say open camera, tap the screen, or shake vigorously for emergency.',
      'speechNotAvailable': 'Speech recognition not available.',
      'openCameraCommand': 'open camera',
      'noCameraFound': 'No camera found on this device.',
      'listening': '🎙 Listening...',
      'tapOrSpeak': '🛑 Tap or Speak',
      'heard': 'Heard: "{words}"',

      // --- Camera Screen ---
      'cameraOpened': 'Camera opened',
      'torchOn': 'Low light detected. Turning on flashlight.',
      'statusSteady': 'Hold Steady',
      'statusStraight': 'Hold Straight',
      'statusReady': 'Ready',

      // --- Directions & Distance ---
      'left': 'left',
      'right': 'right',
      'center': 'center',
      'very near': 'very near',
      'near': 'near',
      'ahead': 'ahead',

      // --- Actions ---
      'stopAction': 'Stop immediately',
      'moveRightAction': 'Move slightly right',
      'moveLeftAction': 'Move slightly left',
      'clearAction': 'Path clear, move forward',

      // --- Detection Alert (Dynamic) ---
      'detectionAlert': '{label} detected {distance} on your {position}. {action}.',

      // --- Emergency (Shake) ---
      // These keys were missing from your version but were in my previous instructions
      // for the shake_detector.dart file.
      'emergencyAlert': 'Emergency detected. Sending alert and calling caregiver.',
      'emergencyNotSet': 'Emergency number not set. Please set it in settings.',
      'emergencyPermissions': 'SMS and Phone permissions are required to send emergency alerts.',
      'emergencySmsError': 'Error sending SMS alert. Proceeding to call.',
      'emergencyCallError1': 'Could not initiate phone call automatically.',
      'emergencyCallError2': 'Error making emergency call.',
    },
    // ================== KANNADA ==================
    'kn': {
      // --- General ---
      'language': 'ಕನ್ನಡ',
      'error': 'ದೋಷ',
      'notSet': 'ಹೊಂದಿಸಿಲ್ಲ',

      // --- Home Screen ---
      'homeGreeting': 'ಕ್ಯಾಮೆರಾ ತೆರೆಯಿರಿ ಎಂದು ಹೇಳಿ, ಪರದೆಯನ್ನು ಟ್ಯಾಪ್ ಮಾಡಿ, ಅಥವಾ ತುರ್ತು ಪರಿಸ್ಥಿತಿಗಾಗಿ ಫೋನ್ ಶೇಕ್ ಮಾಡಿ.',
      'speechNotAvailable': 'ಧ್ವನಿ ಗುರುತಿಸುವಿಕೆ ಲಭ್ಯವಿಲ್ಲ.',
      'openCameraCommand': 'ಕ್ಯಾಮೆರಾ ತೆರೆಯಿರಿ', // The command to listen for
      'noCameraFound': 'ಈ ಸಾಧನದಲ್ಲಿ ಯಾವುದೇ ಕ್ಯಾಮೆರಾ ಕಂಡುಬಂದಿಲ್ಲ.',
      'listening': '🎙 ಆಲಿಸಲಾಗುತ್ತಿದೆ...',
      'tapOrSpeak': '🛑 ಟ್ಯಾಪ್ ಮಾಡಿ ಅಥವಾ ಮಾತನಾಡಿ',
      'heard': 'ಕೇಳಿದ್ದು: "{words}"',

      // --- Camera Screen ---
      'cameraOpened': 'ಕ್ಯಾಮೆರಾ ತೆರೆಯಲಾಗಿದೆ',
      'torchOn': 'ಕಡಿಮೆ ಬೆಳಕು ಪತ್ತೆಯಾಗಿದೆ. ಫ್ಲ್ಯಾಶ್‌ಲೈಟ್ ಆನ್ ಮಾಡಲಾಗುತ್ತಿದೆ.',
      'statusSteady': 'ಸ್ಥಿರವಾಗಿ ಹಿಡಿಯಿರಿ',
      'statusStraight': 'ನೇರವಾಗಿ ಹಿಡಿಯಿರಿ',
      'statusReady': 'ಸಿದ್ಧವಾಗಿದೆ',

      // --- Directions & Distance ---
      'left': 'ಎಡ',
      'right': 'ಬಲ',
      'center': 'ಮಧ್ಯ',
      'very near': 'ಬಹಳ ಹತ್ತಿರ',
      'near': 'ಹತ್ತಿರ',
      'ahead': 'ಮುಂದೆ',

      // --- Actions ---
      'stopAction': 'ತಕ್ಷಣ ನಿಲ್ಲಿಸಿ',
      'moveRightAction': 'ಸ್ವಲ್ಪ ಬಲಕ್ಕೆ ಸರಿಸಿ',
      'moveLeftAction': 'ಸ್ವಲ್ಪ ಎಡಕ್ಕೆ ಸರಿಸಿ',
      'clearAction': 'ದಾರಿ ಸ್ಪಷ್ಟವಾಗಿದೆ, ಮುಂದೆ ಸಾಗಿ',

      // --- Detection Alert (Dynamic) ---
      'detectionAlert': 'ನಿಮ್ಮ {position} {distance} {label} ಪತ್ತೆಯಾಗಿದೆ. {action}.',

      // --- Emergency (Shake) ---
      'emergencyAlert': 'ತುರ್ತು ಪರಿಸ್ಥಿತಿ ಪತ್ತೆಯಾಗಿದೆ. ಆರೈಕೆದಾರರಿಗೆ ಎಚ್ಚರಿಕೆ ಕಳುಹಿಸಲಾಗುತ್ತಿದೆ ಮತ್ತು ಕರೆ ಮಾಡಲಾಗುತ್ತಿದೆ.',
      'emergencyNotSet': 'ತುರ್ತು ಸಂಖ್ಯೆಯನ್ನು ಹೊಂದಿಸಲಾಗಿಲ್ಲ. ದಯವಿಟ್ಟು ಸೆಟ್ಟಿಂಗ್‌ಗಳಲ್ಲಿ ಹೊಂದಿಸಿ.',
      'emergencyPermissions': 'ತುರ್ತು ಎಚ್ಚರಿಕೆಗಳನ್ನು ಕಳುಹಿಸಲು SMS ಮತ್ತು ಫೋನ್ ಅನುಮತಿಗಳು ಅಗತ್ಯವಿದೆ.',
      'emergencySmsError': 'SMS ಎಚ್ಚರಿಕೆ ಕಳುಹಿಸುವಲ್ಲಿ ದೋಷ. ಕರೆ ಮಾಡಲು ಮುಂದುವರಿಯಲಾಗುತ್ತಿದೆ.',
      'emergencyCallError1': 'ಸ್ವಯಂಚಾಲಿತವಾಗಿ ಫೋನ್ ಕರೆ ಮಾಡಲು ಸಾಧ್ಯವಾಗಲಿಲ್ಲ.',
      'emergencyCallError2': 'ತುರ್ತು ಕರೆ ಮಾಡುವಲ್ಲಿ ದೋಷ.',
    },
  };

  /// Gets the localized string for a given key.
  String get(String key, String lang, [Map<String, String> args = const {}]) {
    String text = _localizedValues[lang]?[key] ?? _localizedValues['en']?[key] ?? '...$key...';

    if (args.isNotEmpty) {
      args.forEach((argKey, value) {
        text = text.replaceAll('{$argKey}', value);
      });
    }
    return text;
  }

  /// A special function to translate detection labels.
  /// This is now populated with all items from your labels.txt
  String getLabel(String englishLabel, String lang) {
    if (lang == 'kn') {
      const Map<String, String> labels = {
        'person': 'ವ್ಯಕ್ತಿ',
        'car': 'ಕಾರು', // Note: 'car' was not in your labels.txt, but was in the old code
        'chair': 'ಕುರ್ಚಿ',
        'table': 'ಮೇಜು',
        'door': 'ಬಾಗಿಲು',
        'bag': 'ಚೀಲ',
        'basket': 'ಬುಟ್ಟಿ',
        'bathtub': 'ಸ್ನಾನದ ತೊಟ್ಟಿ',
        'bed': 'ಹಾಸಿಗೆ',
        'bottle': 'ಬಾಟಲಿ',
        'box': 'ಪೆಟ್ಟಿಗೆ',
        'cabinet': 'ಕಪಾಟು',
        'carpet': 'ಜಮಖಾನೆ',
        'clothes': 'ಬಟ್ಟೆ',
        'curtains': 'ಪರದೆಗಳು',
        'device': 'ಸಾಧನ',
        'fruits': 'ಹಣ್ಣುಗಳು',
        'lamp': 'ದೀಪ',
        'mirror': 'ಕನ್ನಡಿ',
        'ottoman': 'ಪಾದಪೀಠ',
        'oven': 'ಒಲೆ',
        'picture_frame': 'ಚಿತ್ರದ ಚೌಕಟ್ಟು',
        'pillow': 'ದಿಂಬು',
        'plate': 'ತಟ್ಟೆ',
        'potted_plant': 'ಕುಂಡದ ಗಿಡ',
        'refrigerator': 'ರೆಫ್ರಿಜರೇಟರ್',
        'sink': 'ಸಿಂಕ್',
        'sofa': 'ಸೋಫಾ',
        'table fan': 'ಟೇಬಲ್ ಫ್ಯಾನ್',
        'tap': 'ನಳ್ಳಿ',
        'tissues': 'ಟಿಶ್ಯೂ',
        'toilet': 'ಶೌಚಾಲಯ',
        'wall': 'ಗೋಡೆ',
        'wardrobe': 'ಬಟ್ಟೆ ಕಪಾಟು',
        'windows': 'ಕಿಟಕಿಗಳು',
      };
      return labels[englishLabel] ?? englishLabel; // Fallback to English
    }
    return englishLabel; // Return English by default
  }
}
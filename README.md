<br>
<p align="center">
  <img src="assets/logo.png" alt="NavAI App Logo" width="200">
</p>

<h1 align="center">NavAI: AI Navigation for the Visually Impaired</h1>

<p align="center">
  <strong>An AI-powered mobile assistant designed to help the visually impaired safely navigate their environment.</strong>
</p>

<p align="center">
  This Flutter application uses real-time object detection (YOLOv8), a Deep Q-Network (DQN) for navigation logic, and an automated emergency alert system to provide hands-free audio guidance.
</p>

---

## 🚀 Core Features

* *Real-Time Object Detection:* Identifies 37 classes of common objects using a custom-trained *YOLOv8* model (best.tflite) running on-device.
* *AI-Powered Navigation:* A *Deep Q-Network (DQN)* model (dqn_model_quant.tflite) analyzes the visual data (object location, size) and phone status (stability, pose) to generate real-time audio commands.
* *Audio Guidance:* Provides clear, spoken instructions to the user (e.g., "Stop immediately," "Turn slightly left," "Path clear, move forward") using flutter_tts.
* *Multi-Language Support (i18n):* All audio prompts and UI text are translated based on user preference (e.g., English, Kannada). All TTS and STT commands adapt to the user's selected language.
* *Hybrid Emergency Alert:* A *shake-to-alert* gesture (using sensors_plus) triggers a two-stage emergency sequence:
    1.  *Automated SMS:* Sends a direct, background SMS (using telephony) with a pre-defined alert message to a caregiver.
    2.  *Direct Call:* Immediately after the SMS, it initiates a direct phone call (using flutter_phone_direct_caller) to the caregiver.
* *Smart Tilt Handling:* The app warns the user if the phone is tilted excessively sideways, but allows forward/downward tilt for scanning ground-level obstacles without warnings.
* *Auto-Flashlight:* Automatically turns on the camera torch (FlashMode.torch) if the ambient light level (calculated from the camera's Y-plane) drops below a threshold.
* *Configurable Settings:* A dedicated settings screen allows the user to save/update their caregiver's phone number and select their preferred app language.

---

## ⚙ Tech Stack & Workflow

1.  *Input:* The camera package provides a continuous CameraImage stream. sensors_plus provides accelerometer data.
2.  *YOLO Processing (Isolate):* The CameraImage is passed to a separate Isolate for heavy processing. It is converted to an img.Image, rotated, resized, and fed into the best.tflite model. Detections are sent back to the main thread.
3.  *DQN State & Action:* The main thread receives the list of detected objects. It constructs a *state vector* using the largest object's properties (position, area) and the phone's (placeholder) SLAM/pose data.
4.  *Navigation Logic:* This state vector is fed into the dqn_model_quant.tflite model, which outputs the best action (Stop, Forward, Left, Right).
5.  *Audio Feedback:* The action and object label are translated and spoken to the user via flutter_tts.
6.  *Emergency (Parallel):* A ShakeDetectorMixin listens for the accelerometer shake pattern. If triggered, it checks permission_handler for SMS/Call permissions and executes the hybrid alert.

* *Core:* Flutter, Dart
* *ML:* tflite_flutter (local version), YOLOv8, DQN
* *Hardware:* camera, sensors_plus
* *Emergency:* telephony, flutter_phone_direct_caller, permission_handler
* *UI/Speech:* flutter_tts, speech_to_text
* *Data:* shared_preferences, Isolate
* *Native Bridge (Placeholder):* native_bridge.dart exists as a placeholder for a future SLAM/pose tracking system.

---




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

## 🛠 Getting Started

Before you can run the project, you need to download the required model and label files and place them in the correct folder.

### *Setup Instructions*

1.  *Clone the repository:*
    bash
    git clone [https://github.com/ranirkini2004/NavAI-Indoor-nav-guide.git](https://github.com/ranirkini2004/NavAI-Indoor-nav-guide.git)
    cd NavAI-Indoor-nav-guide
    

2.  *Download the Model & Asset Files:*
    Download the following files:
    * *YOLO Model:* [best.tflite](https://drive.google.com/file/d/1kftLS0nU5wtZNnPN4UmRlFqD_a9qMeTQ/view?usp=sharing)
    * *Labels:* [labels.txt](https://drive.google.com/file/d/1HaIAQlj3Ca95onRWogUazsPymph0Z8xc/view?usp=sharing)
    * *DQN Model:* [dqn_model_quant.tflite](https-your-link-here) *<-- [REPLACE THIS WITH YOUR LINK]*
    * *Logo:* [logo.png](https-your-link-here) *<-- [REPLACE THIS WITH YOUR LINK]*
3.  *Place the Files:*
    Create a folder named assets in the root of the project. Place all the downloaded files inside this assets folder.

    Your project structure should look like this:
    
    .
    ├── android
    ├── assets
    │   ├── best.tflite
    │   ├── labels.txt
    │   ├── dqn_model_quant.tflite
    │   └── logo.png
    ├── lib
    └── pubspec.yaml
    

4.  *Install Packages:*
    Fetch all the dependencies listed in pubspec.yaml.
    bash
    flutter pub get
    

5.  *(CRITICAL) Manually Patch Native Dependencies:*
    This project uses packages that require manual patching to work with modern Android builds.

    * **Patch telephony package:**
        1.  Navigate to the package cache (e.g., C:\Users\ranik\AppData\Local\Pub\Cache\hosted\pub.dev\telephony-0.2.0\android\).
        2.  Open the build.gradle file.
        3.  Add the following lines inside the android { ... } block:
            gradle
            namespace "com.shounakmulay.telephony"
   * **Patch flutter_phone_direct_caller (if needed):**
        1.  If you get a build error for flutter_phone_direct_caller, navigate to its cache folder (e.g., ...pub.dev\flutter_phone_direct_caller-2.1.1\android\).
        2.  Open build.gradle and add namespace "com.yanis.flutter_phone_direct_caller" inside the android { ... } block.

6.  *Clean and Run:*
    You must run the app on a *physical Android device* to use the camera, sensors, and telephony features.
    bash
    flutter clean
    flutter run
    

---

## 🔮 Future Work

* *Implement Real SLAM:* The top priority is to replace the nativeBridge.dart placeholder with a functional Platform Channel implementation that uses *ARCore (Android)*. This will provide real-time 3D pose data (camX, camY, camZ, yaw) to the DQN, making the navigation commands truly world-aware and effective.
* *DQN Retraining:* Once real pose data is available, retrain the DQN model using state vectors collected from real-world navigation scenarios.
* *Map Saving & Loading:* Allow users to scan and save 3D maps of common locations (e.g., "Home," "Office") for more advanced path-finding.


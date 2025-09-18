# Blind Assistant Flutter Project

This project uses a TFLite model for real-time object detection.

## 🚀 Getting Started

Before you can run the project, you need to download the required model and label files.

### **Setup Instructions**

1.  **Clone the repository:**
    ```bash
    git clone [https://github.com/your-username/your-repository-name.git](https://github.com/your-username/your-repository-name.git)
    cd your-repository-name
    ```

2.  **Download the Model Files:**
    Download the following files from Google Drive:
    * **Model:** [`best.tflite`](https://drive.google.com/file/d/1kftLS0nU5wtZNnPN4UmRlFqD_a9qMeTQ/view?usp=sharing)
    * **Labels:** [`labels.txt`](https://drive.google.com/file/d/1HaIAQlj3Ca95onRWogUazsPymph0Z8xc/view?usp=sharing)

3.  **Place the Files:**
    Create a folder named `assets` in the root of the project (if it doesn't already exist). Place the `best.tflite` and `labels.txt` files inside this `assets` folder.

    Your project structure should look like this:
    ```
    .
    ├── android
    ├── assets
    │   ├── best.tflite   <-- Place here
    │   └── labels.txt    <-- Place here
    ├── ios
    ├── lib
    └── pubspec.yaml
    ```

4.  **Run the App:**
    Now you can fetch the dependencies and run the application.
    ```bash
    flutter pub get
    flutter run
    ```

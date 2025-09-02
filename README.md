## 🏁 Getting Started

To get a local copy up and running, follow these steps.

### Prerequisites

- A working Python 3.9+ environment.
- A connected webcam.

### Installation

1.  **Clone the repo**
    ```sh
    git clone [https://github.com/your_username/your_project.git](https://github.com/your_username/your_project.git)
    cd your_project
    ```

2.  **Download the Trained Model**
    - The trained model is not stored in Git. You need to download it manually.
    - **Click here to download `best.pt`:** [**(https://drive.google.com/file/d/1oGaK4ud2vf6qoZRzmIDYDX7pTa7-mB0A/view?usp=sharing)**]
    - After downloading, place the `best.pt` file in the main project folder.

3.  **Install Python Dependencies**
    - It's recommended to create a virtual environment first.
    - Then, install the required packages:
    ```sh
    pip install -r requirements.txt
    ```

4.  **Run the Application**
    ```sh
    python webcam_depth_detector.py
    ```

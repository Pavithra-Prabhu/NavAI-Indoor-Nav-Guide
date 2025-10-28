// native_lib.cpp
#include <cstdint>
#include <cstring>
#include <cmath>
#include <chrono>
#include <atomic>

extern "C" {

// simple state (for demo)
static std::atomic<bool> g_initialized(false);

// Initialize the native engine
void native_init() {
    g_initialized.store(true);
}

// Accept a raw image buffer pointer (byte array).
// For this demo we just read first few bytes and store nothing.
void native_send_frame(const uint8_t* data, int length, int width, int height, int format) {
    if (!g_initialized.load()) return;
    // In real use: copy data to internal buffer or process directly.
    // Here we safely read up to first 16 bytes for demonstration (no-op).
    int to_read = (length < 16) ? length : 16;
    volatile uint8_t tmp = 0;
    for (int i = 0; i < to_read; ++i) {
        tmp ^= data[i];
    }
    (void)tmp;
}

// Send an IMU sample (accelerometer + gyro + timestamp)
void native_send_imu(float ax, float ay, float az,
                     float gx, float gy, float gz,
                     double timestamp) {
    if (!g_initialized.load()) return;
    // For demo: no-op. In real engine feed it into VIO pipeline.
    volatile float s = ax + ay + az + gx + gy + gz + (float)timestamp;
    (void)s;
}

// Fill out_xyz[0..2] with current estimated pose (x,y,z).
// For demo we return a simple moving pose using system clock.
void native_get_pose(float* out_xyz) {
    if (!g_initialized.load()) {
        out_xyz[0] = out_xyz[1] = out_xyz[2] = 0.0f;
        return;
    }
    using namespace std::chrono;
    double t = duration_cast<milliseconds>(system_clock::now().time_since_epoch()).count() / 1000.0;
    // simple circular motion demo
    out_xyz[0] = (float)(std::sin(t) * 1.0); // x
    out_xyz[1] = (float)(std::cos(t) * 0.5); // y
    out_xyz[2] = (float)(1.5 + 0.2 * std::sin(t*0.7)); // z (height)
}

} // extern "C"

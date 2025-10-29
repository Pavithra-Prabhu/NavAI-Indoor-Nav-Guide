// lib/native_bridge.dart
import 'dart:ffi';
import 'dart:io' show Platform;
import 'dart:typed_data';
import 'package:ffi/ffi.dart';

/// Load the native library (.so on Android).
DynamicLibrary _openNativeLib() {
  if (Platform.isAndroid) {
    return DynamicLibrary.open('libnavai_engine.so');
  } else if (Platform.isIOS) {
    return DynamicLibrary.process();
  } else {
    throw UnsupportedError('Unsupported platform');
  }
}

final DynamicLibrary _nativeLib = _openNativeLib();

// FFI typedefs
typedef native_init_t = Void Function();
typedef NativeInit = void Function();

typedef native_send_frame_t = Void Function(Pointer<Uint8> data, Int32 length, Int32 width, Int32 height, Int32 format);
typedef NativeSendFrame = void Function(Pointer<Uint8> data, int length, int width, int height, int format);

typedef native_send_imu_t = Void Function(Float ax, Float ay, Float az, Float gx, Float gy, Float gz, Double timestamp);
typedef NativeSendImu = void Function(double ax, double ay, double az, double gx, double gy, double gz, double timestamp);

// ✅ MODIFIED: Changed to retrieve 4 floats
typedef native_get_pose_t = Void Function(Pointer<Float> out_pose);
typedef NativeGetPose = void Function(Pointer<Float> out_pose);

// Look up functions
final NativeInit nativeInit = _nativeLib.lookup<NativeFunction<native_init_t>>('native_init').asFunction();
final NativeSendFrame nativeSendFrame = _nativeLib.lookup<NativeFunction<native_send_frame_t>>('native_send_frame').asFunction();
final NativeSendImu nativeSendImu = _nativeLib.lookup<NativeFunction<native_send_imu_t>>('native_send_imu').asFunction();
final NativeGetPose nativeGetPose = _nativeLib.lookup<NativeFunction<native_get_pose_t>>('native_get_pose').asFunction();

/// Helper: call native init
void initNativeEngine() {
  nativeInit();
}

/// Helper: send a Dart Uint8List (image bytes) to native memory and call native_send_frame
void sendFrameToNative(Uint8List bytes, int width, int height, {int format = 0}) {
  final Pointer<Uint8> nativeBuf = malloc.allocate<Uint8>(bytes.length);
  // This is slow. For production, you would want to pass the pointer
  // directly without copying if possible.
  final Uint8List nativeList = nativeBuf.asTypedList(bytes.length);
  nativeList.setAll(0, bytes);
  nativeSendFrame(nativeBuf, bytes.length, width, height, format);
  malloc.free(nativeBuf);
}

/// Helper: send IMU
void sendImuToNative(double ax, double ay, double az, double gx, double gy, double gz, double timestamp) {
  nativeSendImu(ax, ay, az, gx, gy, gz, timestamp);
}

/// ✅ MODIFIED: Helper: get pose (returns a List<double> [x, y, z, yaw])
List<double> getPoseFromNative() {
  // Allocate memory for 4 floats (x, y, z, yaw)
  const int poseSize = 4;
  final Pointer<Float> out = malloc.allocate<Float>(poseSize * sizeOf<Float>());
  nativeGetPose(out);

  // Read the 4 floats into a Dart list
  final Float32List fl = out.asTypedList(poseSize);
  final List<double> pose = [
    fl[0].toDouble(),
    fl[1].toDouble(),
    fl[2].toDouble(),
    fl[3].toDouble()
  ];

  malloc.free(out);
  return pose;
}
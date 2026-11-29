import 'dart:async';

import 'package:sensors_plus/sensors_plus.dart';

/// Một mẫu gia tốc kế (m/s², đã gồm trọng lực), trục theo máy: z hướng ra khỏi màn hình.
class AccelSample {
  const AccelSample(this.x, this.y, this.z);
  final double x, y, z;
}

/// Gia tốc kế, để biết máy có nằm song song mặt bàn không. Tách giao diện để test không cần cảm biến.
abstract class MotionSensor {
  Stream<AccelSample> get accelerometer;
}

class DeviceMotionSensor implements MotionSensor {
  @override
  Stream<AccelSample> get accelerometer => accelerometerEventStream(
    samplingPeriod: SensorInterval.uiInterval,
  ).map((e) => AccelSample(e.x, e.y, e.z)).handleError((_) {}); // máy không có cảm biến: bỏ qua
}

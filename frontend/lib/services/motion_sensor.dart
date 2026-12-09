import 'dart:async';
import 'dart:math' as math;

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
  Stream<AccelSample> get accelerometer async* {
    try {
      await for (final e in accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval)) {
        yield AccelSample(e.x, e.y, e.z);
      }
    } catch (_) {
      // Không có cảm biến/plugin (test, máy tính): không nhắc nghiêng.
    }
  }
}

/// Theo dõi gia tốc kế: góc nghiêng so với mặt bàn (độ).
///
/// 0° khi máy nằm ngang, màn hình hướng lên (camera sau hướng xuống bàn) — đúng tư thế chụp trang sách.
/// Cần hiệu chỉnh ngưỡng trên điện thoại thật.
class MotionTracker {
  MotionTracker({this.window = 8});

  /// Số mẫu gần nhất để làm mượt hướng trọng lực.
  final int window;

  double? _gx, _gy, _gz;
  final List<double> _mags = [];

  /// Thêm một mẫu gia tốc (m/s², đã gồm trọng lực).
  void add(double x, double y, double z) {
    // Lọc thông thấp để lấy hướng trọng lực, bỏ rung tay.
    const k = 0.25;
    _gx = _gx == null ? x : _gx! + k * (x - _gx!);
    _gy = _gy == null ? y : _gy! + k * (y - _gy!);
    _gz = _gz == null ? z : _gz! + k * (z - _gz!);
    _mags.add(math.sqrt(x * x + y * y + z * z));
    if (_mags.length > window) _mags.removeAt(0);
  }

  void reset() {
    _gx = _gy = _gz = null;
    _mags.clear();
  }

  /// Góc giữa mặt máy và mặt bàn (độ): 0 khi nằm ngang màn hình hướng lên. `null` khi chưa có số đo.
  double? get tiltDegrees {
    final x = _gx, y = _gy, z = _gz;
    if (x == null || y == null || z == null) return null;
    final g = math.sqrt(x * x + y * y + z * z);
    if (g < 1e-6) return null;
    return math.acos((z / g).clamp(-1.0, 1.0)) * 180 / math.pi;
  }

  /// Máy đang rung mạnh (biên độ gia tốc lớn trong cửa sổ gần nhất).
  bool get shaking {
    if (_mags.length < 3) return false;
    final lo = _mags.reduce(math.min);
    final hi = _mags.reduce(math.max);
    return hi - lo > 2.0;
  }
}

/// Ngưỡng nghiêng (độ). Chưa hiệu chỉnh trên điện thoại thật.
const double tiltThresholdDegrees = 15.0;

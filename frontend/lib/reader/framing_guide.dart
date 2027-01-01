import 'dart:math' as math;
import 'dart:typed_data';

import '../strings.dart';

/// Hướng dẫn căn chỉnh khi đang ngắm: đo khung xem trước + cảm biến nghiêng,
/// phân loại thành [FramingState], rồi quyết định có nhắc (và nhắc gì) hay không.
///
/// Lớp thuần Dart, không phụ thuộc camera hay giao diện, để test được.
/// Màn hình chính chỉ việc đưa số đo vào và phát lời nhắc trả về.

/// Mọi ngưỡng để một chỗ. Ngưỡng ảnh tham khảo `ai/capture/quality.py` (Thresholds),
/// nhưng nới cho khung xem trước: camera tự tăng sáng nên khung xem trước ít khi tối như ảnh chụp,
/// và độ nét đo trên lưới thưa ở vùng giữa khung chứ không phải ảnh thu về 640.
/// Cần hiệu chỉnh lại trên điện thoại thật (xem docs/CHECKLIST_TRO_NANG.md, mục căn chỉnh).
class FramingThresholds {
  FramingThresholds._();

  /// Độ sáng trung bình (0–255) dưới mức này là quá tối. Cổng chất lượng của AI chặn ở 30, cảnh báo ở 60.
  static const darkBrightness = 45.0;

  /// Phương sai Laplace trên lưới thưa dưới mức này là mờ (máy rung hoặc chưa lấy nét).
  /// Cổng chất lượng của AI chặn ở 10, cảnh báo ở 40 (ảnh thu về cạnh dài 640).
  static const blurSharpness = 20.0;

  /// Nghiêng quá góc này (độ, so với nằm song song mặt bàn) thì nhắc.
  static const maxTiltDegrees = 15.0;

  /// Từ góc này trở lên là người dùng đang cầm máy dựng lên để chụp đồ vật, cảnh vật trước mặt,
  /// không phải chụp trang sách trên bàn: không nhắc đặt máy song song. Ước lượng, chưa đo trên người dùng.
  static const uprightDegrees = 50.0;

  /// Độ lớn gia tốc dao động quá mức này (m/s², trong cửa sổ gần nhất) là máy đang rung.
  static const shakeRange = 2.0;

  /// Bao lâu lấy một khung xem trước (khoảng 3 khung/giây).
  static const sampleInterval = Duration(milliseconds: 300);

  /// Cạnh dài của lưới đo (số điểm), lấy ở vùng giữa khung.
  static const gridLongSide = 240;

  /// Tỉ lệ vùng giữa khung dùng để đo (trang sách thường ở giữa).
  static const centerFraction = 0.6;

  /// Trạng thái phải giữ nguyên bao nhiêu khung liền thì mới tính (chống nhảy qua lại).
  static const stableSamples = 2;

  /// Cùng một lời nhắc không nói lại trong khoảng này.
  static const sameCueCooldown = Duration(seconds: 4);

  /// Vẫn chưa sửa được (vẫn tối, vẫn nghiêng) thì sau khoảng này nhắc lại.
  static const remindEvery = Duration(seconds: 8);
}

enum FramingState {
  dark(S.framingDark),
  blurry(S.framingBlurry),
  tilted(S.framingTilted),
  ready(null);

  const FramingState(this.prompt);

  /// Câu nhắc; `null` với [ready] (sẵn sàng thì phát âm báo + rung, không nói).
  final String? prompt;
}

/// Số đo một khung xem trước.
class FrameMetrics {
  const FrameMetrics({required this.brightness, required this.sharpness});

  /// Độ sáng trung bình 0–255.
  final double brightness;

  /// Phương sai Laplace (xấp xỉ) trên lưới thưa.
  final double sharpness;

  @override
  String toString() => 'FrameMetrics(sáng ${brightness.toStringAsFixed(1)}, nét ${sharpness.toStringAsFixed(1)})';
}

/// Mặt phẳng Y (độ sáng) của một khung YUV, chưa sao chép.
class LumaFrame {
  const LumaFrame({required this.bytes, required this.width, required this.height, required this.rowStride});

  final Uint8List bytes;
  final int width;
  final int height;
  final int rowStride;

  /// Đo độ sáng và độ nét trên lưới thưa ở vùng giữa khung (chừng 240×135 điểm, dưới 1 ms).
  FrameMetrics measure({
    int gridLongSide = FramingThresholds.gridLongSide,
    double centerFraction = FramingThresholds.centerFraction,
  }) {
    final cw = (width * centerFraction).floor();
    final ch = (height * centerFraction).floor();
    final step = math.max(1, (math.max(cw, ch) / gridLongSide).floor());
    final gw = cw ~/ step, gh = ch ~/ step;
    if (gw < 3 || gh < 3) return const FrameMetrics(brightness: 0, sharpness: 0);
    final x0 = (width - cw) ~/ 2, y0 = (height - ch) ~/ 2;

    int at(int gx, int gy) {
      final i = (y0 + gy * step) * rowStride + x0 + gx * step;
      return i < bytes.length ? bytes[i] : 0;
    }

    var sum = 0;
    for (var gy = 0; gy < gh; gy++) {
      for (var gx = 0; gx < gw; gx++) {
        sum += at(gx, gy);
      }
    }
    // Laplace 4 lân cận trên lưới: 4·giữa − trên − dưới − trái − phải.
    var lSum = 0.0, lSq = 0.0, n = 0;
    for (var gy = 1; gy < gh - 1; gy++) {
      for (var gx = 1; gx < gw - 1; gx++) {
        final l = 4 * at(gx, gy) - at(gx, gy - 1) - at(gx, gy + 1) - at(gx - 1, gy) - at(gx + 1, gy);
        lSum += l;
        lSq += l * l;
        n++;
      }
    }
    final mean = lSum / n;
    return FrameMetrics(brightness: sum / (gw * gh), sharpness: lSq / n - mean * mean);
  }
}

/// Theo dõi gia tốc kế: độ nghiêng so với mặt bàn và máy có đang rung không.
class MotionTracker {
  MotionTracker({this.window = 8});

  /// Số mẫu gần nhất để đo rung (khoảng nửa giây ở tốc độ giao diện của cảm biến).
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

  /// Góc giữa mặt máy và mặt bàn (độ): 0 khi máy nằm ngang màn hình hướng lên (camera sau hướng xuống),
  /// 90 khi cầm dựng đứng. `null` khi chưa có số đo (máy không có cảm biến).
  double? get tiltDegrees {
    final x = _gx, y = _gy, z = _gz;
    if (x == null || y == null || z == null) return null;
    final g = math.sqrt(x * x + y * y + z * z);
    if (g < 1e-6) return null;
    return math.acos((z / g).clamp(-1.0, 1.0)) * 180 / math.pi;
  }

  bool get shaking {
    if (_mags.length < 3) return false;
    final lo = _mags.reduce(math.min), hi = _mags.reduce(math.max);
    return hi - lo > FramingThresholds.shakeRange;
  }
}

/// Phân loại một khung. Thứ tự ưu tiên: tối → nghiêng → rung/mờ → sẵn sàng
/// (tối thì độ nét cũng thấp, nên báo tối trước; nghiêng thì sửa trước rồi mới giữ yên).
FramingState classifyFrame(FrameMetrics m, {double? tiltDegrees, bool shaking = false}) {
  if (m.brightness < FramingThresholds.darkBrightness) return FramingState.dark;
  if (tiltDegrees != null &&
      tiltDegrees > FramingThresholds.maxTiltDegrees &&
      tiltDegrees < FramingThresholds.uprightDegrees) {
    return FramingState.tilted;
  }
  if (shaking || m.sharpness < FramingThresholds.blurSharpness) return FramingState.blurry;
  return FramingState.ready;
}

/// Quyết định lúc nào nhắc: trạng thái phải ổn định [stableSamples] khung, cùng lời nhắc không lặp trong
/// [cooldown], vẫn chưa sửa thì nhắc lại sau [remindEvery]. Khi không được nói (app đang đọc, đang chụp)
/// thì hoãn, nói khi được phép.
class FramingGuide {
  FramingGuide({
    this.stableSamples = FramingThresholds.stableSamples,
    this.cooldown = FramingThresholds.sameCueCooldown,
    this.remindEvery = FramingThresholds.remindEvery,
  });

  final int stableSamples;
  final Duration cooldown;
  final Duration remindEvery;

  FramingState? _candidate;
  int _count = 0;
  FramingState? _current;
  FramingState? _announced;
  final Map<FramingState, DateTime> _lastCue = {};

  /// Trạng thái ổn định hiện tại (`null` khi chưa đủ khung).
  FramingState? get current => _current;

  /// Đưa trạng thái của khung mới vào. Trả về trạng thái cần báo (nói [FramingState.prompt], hoặc âm báo
  /// sẵn sàng), hoặc `null` nếu không báo gì.
  FramingState? update(FramingState state, DateTime now, {required bool canSpeak}) {
    if (state == _candidate) {
      _count++;
    } else {
      _candidate = state;
      _count = 1;
    }
    if (_count >= stableSamples) _current = state;
    final cur = _current;
    if (cur == null || !canSpeak) return null;

    final last = _lastCue[cur];
    if (cur != _announced) {
      _announced = cur;
      if (last != null && now.difference(last) < cooldown) return null;
      _lastCue[cur] = now;
      return cur;
    }
    if (cur != FramingState.ready && last != null && now.difference(last) >= remindEvery) {
      _lastCue[cur] = now;
      return cur;
    }
    return null;
  }

  /// Ngừng ngắm (sang màn hình khác, đang chụp): quên trạng thái, nhưng nhớ lúc nhắc gần nhất
  /// để quay lại ngay không bị nhắc lặp.
  void reset() {
    _candidate = null;
    _count = 0;
    _current = null;
    _announced = null;
  }
}

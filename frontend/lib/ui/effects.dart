import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

/// Các lớp chỉ để nhìn: nền theo màu trang sách, quầng sáng, quả cầu giọng nói, vệt quét, màn mở đầu.
///
/// Không lớp nào nhận chạm hay nói gì, và lớp nào cũng đứng yên khi máy tắt hiệu ứng chuyển động.

/// Chạy một vòng lặp 0 → 1 khi [active]; dừng tại chỗ khi không, hoặc khi máy tắt hiệu ứng chuyển động.
class LoopBuilder extends StatefulWidget {
  const LoopBuilder({super.key, required this.active, required this.duration, required this.builder});

  final bool active;
  final Duration duration;
  final Widget Function(BuildContext context, Animation<double> t) builder;

  @override
  State<LoopBuilder> createState() => _LoopBuilderState();
}

class _LoopBuilderState extends State<LoopBuilder> with SingleTickerProviderStateMixin {
  late final AnimationController _t;

  @override
  void initState() {
    super.initState();
    _t = AnimationController(vsync: this, duration: widget.duration);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(LoopBuilder old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run = widget.active && !MediaQuery.disableAnimationsOf(context);
    if (run && !_t.isAnimating) {
      _t.repeat();
    } else if (!run && _t.isAnimating) {
      _t.stop();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _t);
}

/// Giữ sắc màu nhưng ghìm độ sáng: trên nền này chữ `AppTheme.soft` và `AppTheme.paper` luôn đạt tương phản 7:1.
Color deepen(Color c, {double maxLuminance = 0.05}) {
  final l = c.computeLuminance();
  if (l <= maxLuminance) return c;
  // Độ sáng tỉ lệ với màu đã bỏ gamma (mũ 2.2), nên nhân cả ba kênh với căn 2.2 của tỉ lệ.
  final k = math.pow(maxLuminance / l, 1 / 2.2).toDouble() * 0.96;
  return Color.from(alpha: 1, red: c.r * k, green: c.g * k, blue: c.b * k);
}

/// Sắc màu nổi nhất của một ảnh (0–360), hoặc [fallback] khi ảnh gần như đen trắng.
/// Cam và nâu bị bỏ qua: đó thường là mặt bàn gỗ, giấy ngả vàng hay bàn tay, và làm nền thì xỉn.
double dominantHue(Uint8List rgba, {double fallback = 228}) {
  const bins = 24;
  final weight = List<double>.filled(bins, 0);
  var count = 0;
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    count++;
    final c = HSVColor.fromColor(Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]));
    if (c.saturation < 0.28 || c.value < 0.18 || (c.hue > 12 && c.hue < 52)) continue;
    weight[(c.hue / 360 * bins).floor() % bins] += c.saturation * c.saturation * c.value;
  }
  var best = 0;
  double around(int i) => weight[i] + 0.5 * (weight[(i + 1) % bins] + weight[(i + bins - 1) % bins]);
  for (var i = 1; i < bins; i++) {
    if (around(i) > around(best)) best = i;
  }
  return around(best) < count * 0.004 ? fallback : (best + 0.5) * 360 / bins;
}

/// Nền các mảng màu loang, lấy sắc từ ảnh trang sách (hoặc hai màu bìa sách), như màn hình đang phát
/// của trình nghe nhạc. [alive]: các mảng màu trôi chậm, chỉ bật khi app đang đọc. Không có gì thì nền đen.
class AmbientBackground extends StatefulWidget {
  const AmbientBackground({super.key, this.image, this.colors, this.alive = false});

  final Uint8List? image;
  final List<Color>? colors;
  final bool alive;

  @override
  State<AmbientBackground> createState() => _AmbientBackgroundState();
}

class _AmbientBackgroundState extends State<AmbientBackground> {
  /// Mỗi ảnh chỉ tính màu một lần, màn hình sau dùng lại ngay.
  static final _known = Expando<List<Color>>();

  List<Color>? _fromImage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AmbientBackground old) {
    super.didUpdateWidget(old);
    if (!identical(old.image, widget.image)) _load();
  }

  Future<void> _load() async {
    final bytes = widget.image;
    _fromImage = bytes == null ? null : _known[bytes];
    if (bytes == null || _fromImage != null) return;
    final found = await _paletteOf(bytes);
    if (found == null) return;
    _known[bytes] = found;
    if (mounted && identical(bytes, widget.image)) setState(() => _fromImage = found);
  }

  /// Sắc chính và hai sắc kề bên. Ảnh hỏng thì null (nền đen).
  static Future<List<Color>?> _paletteOf(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 48);
      final small = (await codec.getNextFrame()).image;
      final raw = await small.toByteData();
      small.dispose();
      codec.dispose();
      if (raw == null) return null;
      final hue = dominantHue(raw.buffer.asUint8List());
      return [
        for (final turn in const [0.0, 34.0, -38.0]) HSVColor.fromAHSV(1, (hue + turn) % 360, 0.82, 1).toColor(),
      ];
    } catch (_) {
      return null; // ảnh không giải mã được: màn hình vẫn dùng bình thường trên nền đen
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors ?? _fromImage;
    return ColoredBox(
      color: AppTheme.ink,
      child: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 600),
        layoutBuilder: (child, old) => Stack(fit: StackFit.expand, children: [...old, ?child]),
        child: colors == null
            ? const SizedBox.expand()
            : RepaintBoundary(
                key: ValueKey(colors),
                child: LoopBuilder(
                  active: widget.alive,
                  duration: const Duration(seconds: 18),
                  builder: (_, t) => CustomPaint(painter: _WashPainter(t, colors), size: Size.infinite),
                ),
              ),
      ),
    );
  }
}

class _WashPainter extends CustomPainter {
  _WashPainter(this.t, this.colors) : super(repaint: t);
  final Animation<double> t;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final a = 2 * math.pi * t.value;
    canvas
      ..clipRect(all)
      ..drawRect(all, Paint()..color = deepen(colors.last, maxLuminance: 0.012));
    void blob(Color c, double x, double y, double radius) {
      final o = Offset(size.width * x, size.height * y);
      final r = size.width * radius;
      canvas.drawCircle(
        o,
        r,
        Paint()
          ..shader = RadialGradient(
            stops: const [0, 0.5, 1],
            colors: [c, c.withValues(alpha: 0.55), c.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: o, radius: r)),
      );
    }

    blob(deepen(colors.last, maxLuminance: 0.040), 0.95 - 0.12 * math.sin(a), 0.42 + 0.08 * math.cos(a), 1.0);
    blob(deepen(colors[1 % colors.length], maxLuminance: 0.030), 0.1 + 0.1 * math.cos(a), 0.68, 0.9);
    blob(deepen(colors.first), 0.12 + 0.14 * math.sin(a), 0.04 + 0.05 * math.sin(2 * a), 1.15);
    // Tối dần xuống dưới để mắt dừng ở chữ và các nút.
    canvas.drawRect(
      all,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0, 0.55, 1],
          colors: [Color(0x00000000), Color(0x33000000), Color(0xB3000000)],
        ).createShader(all),
    );
  }

  @override
  bool shouldRepaint(_WashPainter old) => old.t != t || old.colors != colors;
}

/// Quả cầu nhiều màu của màn hình Hỏi, giữa là con mắt của logo. [active]: các mảng màu cuộn bên trong.
/// [level] là độ to của giọng người dùng (0 → 1): nói to thì quả cầu phồng lên, ba vạch cao lên.
/// Không có [level] (máy không báo) thì tự phập phồng nhẹ.
class VoiceOrb extends StatefulWidget {
  const VoiceOrb({super.key, required this.active, required this.size, this.level});

  final bool active;
  final double size;
  final ValueListenable<double>? level;

  @override
  State<VoiceOrb> createState() => _VoiceOrbState();
}

class _VoiceOrbState extends State<VoiceOrb> {
  /// Độ to đang vẽ, bám theo [VoiceOrb.level] từ từ để không giật.
  double _shown = 0;

  double _next(double t) {
    final heard = widget.level?.value ?? 0;
    final breath = 0.16 + 0.10 * math.sin(2 * math.pi * t * 3);
    final want = widget.active ? math.max(heard, breath) : 0.0;
    return _shown += (want - _shown) * (want > _shown ? 0.35 : 0.12);
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: LoopBuilder(
      active: widget.active,
      duration: const Duration(seconds: 7),
      builder: (_, t) => AnimatedBuilder(
        animation: t,
        builder: (_, _) {
          final v = MediaQuery.disableAnimationsOf(context) ? 0.0 : _next(t.value);
          final wave = 2 * math.pi * t.value * 7;
          return SizedBox.square(
            dimension: widget.size,
            child: CustomPaint(
              painter: _OrbPainter(t.value, v),
              child: Center(
                child: EyeMark(
                  size: widget.size * 0.42,
                  color: AppTheme.paper,
                  levels: [
                    for (var i = 0; i < 3; i++) (v * 1.25 * (0.75 + 0.25 * math.sin(wave + i * 2.1))).clamp(0.0, 1.0),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _OrbPainter extends CustomPainter {
  const _OrbPainter(this.t, this.level);
  final double t;
  final double level;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width * (0.34 + 0.07 * level);
    final a = 2 * math.pi * t;

    void glow(Offset o, double radius, Color color, double alpha) => canvas.drawCircle(
      o,
      radius,
      Paint()
        ..shader = RadialGradient(
          stops: const [0, 0.5, 1],
          colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.5),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: o, radius: radius)),
    );
    const turns = [1, -1, 2, -2, 1];
    Offset at(int i, double far) {
      final angle = a * turns[i] + i * 2 * math.pi / 5;
      return c + Offset(math.cos(angle), math.sin(angle)) * far;
    }

    // Quầng sáng ngoài cùng màu với mảng bên trong, loang theo giọng nói.
    for (var i = 0; i < 5; i++) {
      glow(at(i, r * 0.52), r * (0.98 + 0.25 * level), AppTheme.glow[i + 1], 0.42);
    }

    final ball = Rect.fromCircle(center: c, radius: r);
    canvas
      ..save()
      ..clipPath(Path()..addOval(ball))
      ..drawRect(ball, Paint()..color = const Color(0xFF1B0F4A));
    for (var i = 0; i < 5; i++) {
      glow(at(i, r * (0.62 + 0.14 * math.sin(a * 2 + i))), r * 1.02, AppTheme.glow[i + 1], 1);
    }
    canvas
      // Giữa quả cầu tối hơn để con mắt trắng nổi rõ, mép ngoài hắt sáng như thuỷ tinh.
      ..drawRect(
        ball,
        Paint()
          ..shader = const RadialGradient(
            stops: [0, 0.45, 0.8, 0.93, 1],
            colors: [Color(0xB3100830), Color(0x8C100830), Color(0x00100830), Color(0x33FFFFFF), Color(0x99FFFFFF)],
          ).createShader(ball),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_OrbPainter old) => old.t != t || old.level != level;
}

/// Vệt sáng quét lên xuống trên ảnh vừa chụp trong lúc chờ máy chủ đọc trang.
class ScanSweep extends StatelessWidget {
  const ScanSweep({super.key, required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LoopBuilder(
      active: active,
      duration: const Duration(milliseconds: 3200),
      builder: (_, t) => CustomPaint(painter: _SweepPainter(t), size: Size.infinite),
    ),
  );
}

class _SweepPainter extends CustomPainter {
  _SweepPainter(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final p = t.value;
    if (p == 0) return; // chưa chạy, hoặc máy tắt hiệu ứng chuyển động
    final down = p < 0.5;
    final k = Curves.easeInOutSine.transform(down ? p * 2 : 2 - p * 2);
    final y = size.height * (0.06 + 0.88 * k);
    final tail = size.height * 0.24;
    final band = down ? Rect.fromLTRB(0, y - tail, size.width, y) : Rect.fromLTRB(0, y, size.width, y + tail);
    canvas
      ..drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: down ? Alignment.topCenter : Alignment.bottomCenter,
            end: down ? Alignment.bottomCenter : Alignment.topCenter,
            colors: const [Color(0x00FFFFFF), Color(0x66FFF3B0)],
          ).createShader(band),
      )
      ..drawRect(
        Rect.fromLTWH(0, y - 1.5, size.width, 3),
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0x00FFFFFF), Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
            stops: [0, 0.2, 0.8, 1],
          ).createShader(Rect.fromLTWH(0, y, size.width, 3)),
      );
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.t != t;
}

/// Ba dòng chữ giả lấp lánh màu chạy qua, báo câu trả lời sắp hiện ở chỗ này.
class ThinkingLines extends StatelessWidget {
  const ThinkingLines({super.key});

  @override
  Widget build(BuildContext context) => LoopBuilder(
    active: true,
    duration: const Duration(milliseconds: 2200),
    builder: (_, t) => AnimatedBuilder(
      animation: t,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => LinearGradient(
          tileMode: TileMode.repeated,
          begin: Alignment(-1 + 4 * t.value, 0),
          end: Alignment(3 + 4 * t.value, 0),
          colors: [for (final c in AppTheme.glow) c.withValues(alpha: 0.6)],
        ).createShader(r),
        child: child,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final w in const [0.94, 0.8, 0.52])
            FractionallySizedBox(
              widthFactor: w,
              child: Container(
                height: 20,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: const ShapeDecoration(color: Colors.white, shape: StadiumBorder()),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Màn mở đầu: con mắt của logo mở ra trên nền đen rồi phóng to, nhường chỗ cho hình camera.
/// Chỉ phủ lên trên: camera mở và lời chào vẫn chạy bên dưới, chạm xuyên qua được.
class LaunchEye extends StatefulWidget {
  const LaunchEye({super.key});

  @override
  State<LaunchEye> createState() => _LaunchEyeState();
}

class _LaunchEyeState extends State<LaunchEye> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 1350));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _t.value = 1;
    } else if (_t.value == 0) {
      _t.forward();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _t,
        builder: (_, _) {
          final t = _t.value;
          if (t == 1) return const SizedBox.shrink();
          double part(double a, double b, Curve c) => c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));
          final open = part(0, 0.36, Curves.easeOutBack);
          final talk = part(0.30, 0.66, Curves.easeInOut);
          final leave = part(0.68, 1, Curves.easeInCubic);
          return Opacity(
            opacity: 1 - part(0.74, 1, Curves.easeOut),
            child: ColoredBox(
              color: AppTheme.ink,
              child: Center(
                child: Transform.scale(
                  scale: 1 + 7 * leave,
                  child: Transform.scale(
                    scaleY: math.max(0.04, open),
                    child: EyeMark(
                      size: 148,
                      color: AppTheme.guide,
                      levels: [
                        for (var i = 0; i < 3; i++) (math.sin(math.pi * 2 * talk - i * 0.7) * talk).clamp(0.0, 1.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/speech.dart';
import '../strings.dart';
import 'effects.dart';
import 'explore.dart';
import 'theme.dart';

/// Viền chọn: vẽ trong khoảng đệm quanh nút, thấy rõ trên mọi nền.
/// Khoảng đệm luôn có sẵn để nút không nhảy kích thước khi được chọn.
class FocusFrame extends StatelessWidget {
  const FocusFrame({super.key, required this.focused, required this.child, this.radius = AppTheme.radius});

  final bool focused;
  final Widget child;
  final double radius;

  static const gap = 5.0;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedContainer(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 140),
      padding: const EdgeInsets.all(gap),
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(radius + gap),
          side: BorderSide(color: focused ? AppTheme.paper : Colors.transparent, width: 3),
        ),
      ),
      child: child,
    );
  }
}

/// Mặt kính mờ viền sáng mảnh. [blur] chỉ cần khi nằm trên ảnh hoặc hình camera.
///
/// Lớp phủ đen 74% giữ chữ trắng trên kính luôn đạt tương phản 7:1, kể cả khi sau kính là trang giấy trắng.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = AppTheme.radius, this.blur = false, this.onDark = false});

  final Widget child;
  final double radius;
  final bool blur;

  /// Phía sau đã là nền tối: kính sáng hơn nền một chút thay vì tối đi.
  final bool onDark;

  /// Mờ rồi tăng độ rực màu, như kính của iOS: màu phía sau vẫn thấm qua.
  static final _filter = ui.ImageFilter.compose(
    outer: const ColorFilter.matrix(<double>[
      1.55, -0.50, -0.05, 0, 0, //
      -0.15, 1.20, -0.05, 0, 0, //
      -0.15, -0.50, 1.65, 0, 0, //
      0, 0, 0, 1, 0,
    ]),
    inner: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22, tileMode: TileMode.clamp),
  );

  @override
  Widget build(BuildContext context) {
    final body = CustomPaint(
      foregroundPainter: _RimPainter(radius),
      child: ColoredBox(
        color: onDark ? const Color(0x1FFFFFFF) : (blur ? const Color(0xBD000000) : AppTheme.surface),
        child: child,
      ),
    );
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(radius),
      child: blur && !onDark ? BackdropFilter.grouped(filter: _filter, child: body) : body,
    );
  }
}

/// Viền kính: sáng ở mép trên, mờ dần, hơi sáng lại ở mép dưới.
class _RimPainter extends CustomPainter {
  const _RimPainter(this.radius);
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(0.6);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(r, Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: [0, 0.45, 1],
          colors: [Color(0x66FFFFFF), Color(0x14FFFFFF), Color(0x3DFFFFFF)],
        ).createShader(r),
    );
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.radius != radius;
}

/// Logo "Mắt sóng âm": con mắt, bên trong là ba vạch âm thanh. Nét vẽ theo đúng tệp logo (khung 100×100).
class EyeMark extends StatelessWidget {
  const EyeMark({super.key, required this.size, this.color = AppTheme.ink, this.levels = const [0, 0, 0]});

  final double size;
  final Color color;

  /// Độ cao thêm của ba vạch, 0 (như logo) tới 1 (cao nhất).
  final List<double> levels;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _EyePainter(color, levels));
}

class _EyePainter extends CustomPainter {
  _EyePainter(this.color, this.levels);
  final Color color;
  final List<double> levels;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Một đường liền: màu trong suốt cũng không bị đậm ở chỗ nét chồng nhau.
    final path = Path()
      ..moveTo(6, 50)
      ..cubicTo(20, 27, 34, 18, 50, 18)
      ..cubicTo(66, 18, 80, 27, 94, 50)
      ..cubicTo(80, 73, 66, 82, 50, 82)
      ..cubicTo(34, 82, 20, 73, 6, 50)
      ..close();
    const x = [33.0, 50.0, 67.0], rest = [6.0, 15.0, 6.0], most = [11.0, 19.0, 11.0];
    for (var i = 0; i < 3; i++) {
      final h = rest[i] + (most[i] - rest[i]) * levels[i];
      path
        ..moveTo(x[i], 50 - h)
        ..lineTo(x[i], 50 + h);
    }
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_EyePainter old) => old.color != color || !listEquals(old.levels, levels);
}

/// Con mắt có ba vạch nhấp nhô khi [active] (app đang nói, đang nghe, đang đọc trang).
/// Máy tắt hiệu ứng chuyển động thì đứng yên.
class VoiceEye extends StatelessWidget {
  const VoiceEye({super.key, required this.active, required this.size, this.color = AppTheme.ink});

  final bool active;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => LoopBuilder(
    active: active,
    duration: const Duration(milliseconds: 1400),
    builder: (context, t) => AnimatedBuilder(
      animation: t,
      builder: (_, _) => EyeMark(
        size: size,
        color: color,
        levels: [
          for (var i = 0; i < 3; i++)
            active && !MediaQuery.disableAnimationsOf(context)
                ? 0.5 - 0.5 * math.cos(2 * math.pi * (t.value * (i == 1 ? 2 : 1) + i * 0.3))
                : 0,
        ],
      ),
    ),
  );
}

/// Quầng sáng nhiều màu chạy quanh mép màn hình khi app đang nghe hoặc đang đọc trang.
/// Máy tắt hiệu ứng chuyển động thì quầng sáng đứng yên.
class EdgeGlow extends StatelessWidget {
  const EdgeGlow({super.key, required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedOpacity(
      opacity: active ? 1 : 0,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 450),
      child: RepaintBoundary(
        child: LoopBuilder(
          active: active,
          duration: const Duration(seconds: 4),
          builder: (_, t) => CustomPaint(painter: _GlowPainter(t), size: Size.infinite),
        ),
      ),
    ),
  );
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.t) : super(repaint: t);
  final Animation<double> t;

  /// Viền mờ trắng vẽ sẵn một lần ở cỡ nhỏ. Mỗi khung hình chỉ xoay màu rồi cắt theo viền này,
  /// không phải làm mờ lại cả màn hình: máy yếu vẫn chạy mượt.
  static ui.Image? _mask;
  static Size? _maskSize;
  static const _scale = 0.25;

  static ui.Image _maskFor(Size size) {
    final old = _mask;
    if (old != null && _maskSize == size) return old;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(_scale);
    final shape = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(46));
    void ring(double width, double blur, double alpha) => canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = Colors.white.withValues(alpha: alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
    ring(30, 24, 0.7);
    ring(12, 7, 0.9);
    final pic = rec.endRecording();
    final img = pic.toImageSync((size.width * _scale).ceil(), (size.height * _scale).ceil());
    pic.dispose();
    old?.dispose();
    _mask = img;
    _maskSize = size;
    return img;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final r = Offset.zero & size;
    final color = Paint()
      ..shader = SweepGradient(
        colors: AppTheme.glow,
        transform: GradientRotation(2 * math.pi * t.value),
      ).createShader(r);
    final mask = _maskFor(size);
    canvas
      ..saveLayer(r, Paint())
      ..drawRect(r, color)
      ..drawImageRect(
        mask,
        Offset.zero & Size(mask.width.toDouble(), mask.height.toDouble()),
        r,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..filterQuality = FilterQuality.medium,
      )
      ..restore()
      ..drawRRect(
        RRect.fromRectAndRadius(r.deflate(1), const Radius.circular(44)),
        color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.t != t;
}

/// Tấm kính nổi ở mép dưới màn hình chính: lời app đang nói ở trên, ba nút ở dưới.
class GlassBar extends StatelessWidget {
  const GlassBar({super.key, required this.children, this.header, this.onDark = false});
  final List<Widget> children;
  final Widget? header;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Glass(
    radius: 40,
    blur: true,
    onDark: onDark,
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?header,
          SizedBox(
            height: 88,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final c in children) Expanded(child: c)],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Một nút trong [GlassBar]: biểu tượng trên, chữ dưới. [highlight] tô vàng việc nên làm tiếp.
class BarItem extends StatelessWidget {
  const BarItem({
    super.key,
    required this.label,
    required this.spoken,
    required this.icon,
    required this.onActivate,
    this.highlight = false,
  });

  final String label;
  final String spoken;
  final IconData icon;
  final VoidCallback onActivate;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final color = highlight ? AppTheme.guide : AppTheme.paper;
    return ExploreTarget(
      label: label,
      spoken: spoken,
      onActivate: onActivate,
      builder: (context, focused) => AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 160),
        decoration: ShapeDecoration(
          color: focused ? const Color(0x33FFFFFF) : Colors.transparent,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(34),
            side: BorderSide(color: focused ? AppTheme.paper : Colors.transparent, width: 3),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 30, color: color),
            const SizedBox(height: 7),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(fontSize: 16, letterSpacing: -0.2, fontWeight: FontWeight.w600, color: color),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nút kính tròn ở góc trên. Vùng chạm rộng bằng nửa màn hình, hình tròn chỉ là phần nhìn thấy.
class CornerButton extends StatelessWidget {
  const CornerButton({
    super.key,
    required this.label,
    required this.spoken,
    required this.icon,
    required this.alignment,
    required this.onActivate,
    this.onDark = false,
  });

  final String label;
  final String spoken;
  final IconData icon;
  final Alignment alignment;
  final VoidCallback onActivate;
  final bool onDark;

  @override
  Widget build(BuildContext context) => ExploreTarget(
    label: label,
    spoken: spoken,
    onActivate: onActivate,
    builder: (context, focused) => SizedBox(
      height: AppTheme.minTouch,
      child: Align(
        alignment: alignment,
        child: FocusFrame(
          focused: focused,
          radius: 27,
          child: SizedBox.square(
            dimension: 54,
            child: Glass(
              radius: 27,
              blur: true,
              onDark: onDark,
              child: Icon(icon, size: 26, color: AppTheme.paper),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Viên đen giữa mép trên, như Dynamic Island: con mắt và một từ cho biết app đang làm gì.
class StatusIsland extends StatelessWidget {
  const StatusIsland({super.key, required this.text, required this.active, bool? lit}) : lit = lit ?? active;
  final String text;

  /// Ba vạch nhấp nhô.
  final bool active;

  /// Con mắt sáng vàng (đang nói, đang đọc trang, hoặc ngắm đã đẹp).
  final bool lit;

  @override
  Widget build(BuildContext context) => Container(
    height: 42,
    padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
    decoration: const ShapeDecoration(color: AppTheme.ink, shape: StadiumBorder()),
    child: AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          VoiceEye(active: active, size: 27, color: lit ? AppTheme.guide : AppTheme.paper),
          const SizedBox(width: 9),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 16,
                  letterSpacing: -0.2,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.paper,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Một hàng trong nhóm kiểu Cài đặt của iOS. Nhiều hàng liền nhau tạo thành một khối:
/// hàng đầu bo góc trên ([first]), hàng cuối bo góc dưới ([last]), giữa hai hàng có vạch mảnh.
class RowButton extends StatelessWidget {
  const RowButton({
    super.key,
    required this.title,
    required this.spoken,
    required this.icon,
    required this.onActivate,
    this.iconColor = const Color(0xFF636366),
    this.subtitle,
    this.value,
    this.isOn,
    this.first = true,
    this.last = true,
  });

  final String title;
  final String spoken;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onActivate;
  final String? subtitle;

  /// Giá trị hiện tại (vd "Bình thường"), chữ xám ở cuối hàng.
  final String? value;

  /// Khác null: hàng là công tắc bật/tắt.
  final bool? isOn;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final on = isOn;
    final said = on == null ? value : (on ? S.on : S.off);
    const r = Radius.circular(24);
    final corners = BorderRadius.vertical(top: first ? r : Radius.zero, bottom: last ? r : Radius.zero);
    return ExploreTarget(
      label: said == null ? title : '$title: $said',
      spoken: spoken,
      onActivate: onActivate,
      builder: (context, focused) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 8),
        constraints: const BoxConstraints(minHeight: AppTheme.minTouch),
        decoration: ShapeDecoration(
          color: focused ? const Color(0xFF3A3A3D) : AppTheme.surface,
          shape: RoundedSuperellipseBorder(borderRadius: corners),
        ),
        foregroundDecoration: focused
            ? ShapeDecoration(
                shape: RoundedSuperellipseBorder(
                  borderRadius: corners,
                  side: const BorderSide(color: AppTheme.paper, width: 3),
                ),
              )
            : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(width: 16),
            Center(
              child: Container(
                width: 38,
                height: 38,
                decoration: ShapeDecoration(
                  color: iconColor,
                  shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(11)),
                ),
                child: Icon(icon, size: 23, color: Colors.white),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: last ? null : const Border(bottom: BorderSide(color: AppTheme.line, width: 0.8)),
                ),
                child: Row(
                  children: [
                    // Chữ xuống dòng theo đúng bề rộng hàng, rồi thu nhỏ nếu hàng thấp hơn
                    // (màn hình nhỏ, chữ hệ thống phóng 200%): không bao giờ tràn.
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) => FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            width: box.maxWidth,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: subtitle == null ? 2 : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 19,
                                    height: 1.25,
                                    letterSpacing: -0.3,
                                    fontWeight: FontWeight.w500,
                                    color: AppTheme.paper,
                                  ),
                                ),
                                if (subtitle != null)
                                  Text(
                                    subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 15, height: 1.35, color: AppTheme.mute),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (on != null)
                      IgnorePointer(
                        child: CupertinoSwitch(value: on, activeTrackColor: const Color(0xFF30D158), onChanged: (_) {}),
                      )
                    else ...[
                      if (value != null)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 120),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              value!,
                              style: const TextStyle(fontSize: 18, letterSpacing: -0.3, color: AppTheme.mute),
                            ),
                          ),
                        ),
                      const SizedBox(width: 6),
                      const Icon(CupertinoIcons.chevron_right, size: 19, color: Color(0xFF8E8E93)),
                    ],
                    const SizedBox(width: 16),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dải "Quay lại" chiếm cả mép dưới của mọi màn hình con: luôn cùng một chỗ.
class BackBar extends StatelessWidget {
  const BackBar({super.key, required this.onActivate, this.height = 84});

  final VoidCallback onActivate;
  final double height;

  @override
  Widget build(BuildContext context) => ExploreTarget(
    label: S.back,
    spoken: S.backSay,
    onActivate: onActivate,
    builder: (context, focused) => FocusFrame(
      focused: focused,
      radius: 37,
      child: SizedBox(
        height: height - FocusFrame.gap * 2,
        child: const Glass(
          radius: 37,
          onDark: true,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(CupertinoIcons.chevron_left, size: 24, color: AppTheme.paper),
                  SizedBox(width: 8),
                  Text(
                    S.back,
                    style: TextStyle(
                      fontSize: 20,
                      letterSpacing: -0.3,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.paper,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Đầu màn hình con: tiêu đề lớn kiểu iOS. Chạm một lần nghe lại lời giới thiệu màn hình.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    required this.intro,
    required this.onIntro,
    this.note,
    this.trailing,
  });

  final String title;
  final String intro;
  final VoidCallback onIntro;

  /// Dòng nhỏ dưới tiêu đề (nguồn sách, số trang).
  final String? note;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tall = MediaQuery.sizeOf(context).height >= 740;
    return ExploreTarget(
      label: title,
      spoken: intro,
      onActivate: onIntro,
      builder: (context, focused) => FocusFrame(
        focused: focused,
        radius: 20,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: tall ? 84 : 54),
          child: Row(
            children: [
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.largeTitle.copyWith(fontSize: !tall ? 25 : (title.length > 14 ? 27 : 34)),
                    ),
                    if (note != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          note!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, letterSpacing: -0.2, color: AppTheme.mute),
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 12), trailing!],
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// Đoạn của câu dài vừa với ba dòng phụ đề, chứa chữ đang đọc ([at] là vị trí chữ, 0 khi chưa biết).
/// Không biết đang đọc tới đâu thì trả về đoạn đầu kèm dấu "…".
String captionWindow(String text, int at, {int max = 84}) {
  if (text.length <= max + 12) return text;
  final parts = <String>[];
  var line = '';
  for (final w in text.split(' ')) {
    if (line.isNotEmpty && line.length + w.length + 1 > max) {
      parts.add(line);
      line = w;
    } else {
      line = line.isEmpty ? w : '$line $w';
    }
  }
  parts.add(line);
  var end = 0;
  for (final (i, p) in parts.indexed) {
    end += p.length + 1;
    if (at < end) return i == parts.length - 1 ? p : '$p…';
  }
  return parts.last;
}

/// Phụ đề: luôn hiện câu app đang nói (học theo Envision), nằm trong tấm kính ở mép dưới.
/// Câu dài thì chạy theo giọng đọc ([progress]). Chiều cao cố định: câu dài hay ngắn thì các nút cũng không xê dịch.
class CaptionLine extends StatelessWidget {
  const CaptionLine({super.key, required this.caption, this.progress, this.instead});
  final ValueListenable<Caption> caption;
  final ValueListenable<int>? progress;

  /// Câu thay thế khi lời đang nói đã hiện to ở giữa màn hình (null: cứ hiện phụ đề).
  final String? Function(Caption c)? instead;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([caption, progress]),
    builder: (context, _) {
      final c = caption.value;
      final other = instead?.call(c);
      final text = other ?? (c.text.isEmpty ? S.captionIdle : captionWindow(c.text, progress?.value ?? 0));
      final scaler = MediaQuery.textScalerOf(context);
      final lines = scaler.scale(10) > 14 ? 2 : 3; // chữ hệ thống phóng lớn: hai dòng, chừa chỗ cho vùng chụp
      return Container(
        height: scaler.scale(17) * 1.32 * lines + 12,
        alignment: Alignment.center,
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 2),
        child: Text(
          text,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 17,
            height: 1.32,
            letterSpacing: -0.2,
            fontWeight: FontWeight.w500,
            color: c.speaking && other == null ? AppTheme.paper : AppTheme.soft,
          ),
        ),
      );
    },
  );
}

/// Lời đọc từng câu như lời bài hát: chữ đã đọc trong câu hiện tại màu vàng, chữ sắp đọc màu trắng,
/// các câu khác dịu đi, tự cuộn theo giọng đọc. Không đọc thì mọi câu đều trắng.
///
/// [progress]: đã đọc tới chữ thứ mấy của câu hiện tại. Giọng đọc của máy không báo (-1) thì cả câu màu vàng.
class ReadingText extends StatefulWidget {
  const ReadingText({super.key, required this.sentences, required this.active, this.progress, this.fontSize = 27});

  final List<String> sentences;

  /// Câu đang đọc; -1 khi không đọc.
  final int active;
  final ValueListenable<int>? progress;
  final double fontSize;

  @override
  State<ReadingText> createState() => _ReadingTextState();
}

class _ReadingTextState extends State<ReadingText> {
  final _scroll = ScrollController();
  final _current = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ReadingText old) {
    super.didUpdateWidget(old);
    if (widget.active != old.active && widget.active >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
    } else if (!listEquals(widget.sentences, old.sentences) && _scroll.hasClients) {
      _scroll.jumpTo(0);
    } else if (widget.active < 0 && old.active == widget.sentences.length - 1 && _scroll.hasClients) {
      // Đọc hết: về lại đầu bài. Dừng giữa chừng thì giữ nguyên chỗ đang đọc.
      final still = MediaQuery.disableAnimationsOf(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        still
            ? _scroll.jumpTo(0)
            : _scroll.animateTo(0, duration: const Duration(milliseconds: 700), curve: Curves.easeInOutCubic);
      });
    }
  }

  /// Cuộn để câu đang đọc nằm ở khoảng một phần sáu trên của khung.
  void _follow() {
    final c = _current.currentContext;
    if (!mounted || c == null) return;
    Scrollable.ensureVisible(
      c,
      alignment: 0.16,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 560),
      curve: Curves.easeInOutCubic,
    );
  }

  Widget _sentence(int i) {
    final text = widget.sentences[i];
    final progress = widget.progress;
    if (i != widget.active || progress == null) return Text(text);
    return ValueListenableBuilder<int>(
      valueListenable: progress,
      builder: (_, at, _) => at < 0 || at >= text.length
          ? Text(text)
          : Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: text.substring(0, at)),
                  TextSpan(
                    text: text.substring(at),
                    style: const TextStyle(color: AppTheme.paper),
                  ),
                ],
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reading = widget.active >= 0;
    final fade = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 320);
    // Chữ tan dần ở hai mép thay vì bị cắt ngang dòng (mép trên chỉ tan khi đã cuộn).
    return AnimatedBuilder(
      animation: _scroll,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) {
          final top = _scroll.hasClients ? (_scroll.offset / 40).clamp(0.0, 1.0) : 0.0;
          return LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, 0.08, 0.86, 1],
            colors: [
              Colors.white.withValues(alpha: 1 - top),
              Colors.white,
              Colors.white,
              const Color(0x00FFFFFF),
            ],
          ).createShader(r);
        },
        child: child,
      ),
      child: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.only(bottom: 48),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < widget.sentences.length; i++)
              Padding(
                key: i == widget.active ? _current : null,
                padding: const EdgeInsets.only(bottom: 16),
                child: AnimatedDefaultTextStyle(
                  duration: fade,
                  style: TextStyle(
                    fontFamily: AppTheme.display,
                    fontSize: widget.fontSize,
                    height: 1.3,
                    letterSpacing: -0.4,
                    fontWeight: FontWeight.w700,
                    color: !reading ? AppTheme.paper : (i == widget.active ? AppTheme.guide : AppTheme.soft),
                  ),
                  child: _sentence(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bốn góc mảnh ôm trang sách trong khung camera. [ready] (máy đủ sáng, đứng yên, nằm ngang):
/// bốn góc khép lại một chút và chuyển vàng, như khung quét giấy tờ của iPhone.
class PageBrackets extends StatelessWidget {
  const PageBrackets({super.key, this.ready = false});
  final bool ready;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: ready ? 1 : 0),
    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 420),
    curve: Curves.easeOutBack,
    builder: (_, v, _) => CustomPaint(painter: _BracketPainter(v), child: const SizedBox.expand()),
  );
}

class _BracketPainter extends CustomPainter {
  const _BracketPainter(this.v);
  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    final box = (Offset.zero & size).deflate(10 * v);
    final arm = math.min(30.0, size.shortestSide * 0.13);
    const r = 24.0;
    final path = Path();
    void corner(Offset o, double dx, double dy) => path
      ..moveTo(o.dx, o.dy + dy * (r + arm))
      ..lineTo(o.dx, o.dy + dy * r)
      ..arcToPoint(Offset(o.dx + dx * r, o.dy), radius: const Radius.circular(r), clockwise: dx * dy > 0)
      ..lineTo(o.dx + dx * (r + arm), o.dy);
    corner(box.topLeft, 1, 1);
    corner(box.topRight, -1, 1);
    corner(box.bottomLeft, 1, -1);
    corner(box.bottomRight, -1, -1);
    Paint line(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    // Viền tối dưới nét sáng: góc vẫn nổi khi trang sách trắng, sáng.
    canvas.drawPath(path, line(const Color(0x73000000), 7.5));
    canvas.drawPath(path, line(Color.lerp(AppTheme.paper, AppTheme.guide, v.clamp(0, 1))!, 4));
  }

  @override
  bool shouldRepaint(_BracketPainter old) => old.v != v;
}

/// Nút chụp như máy ảnh iPhone, giữa là con mắt của logo (chỉ để nhìn: cả vùng chụp là nút).
class ShutterRing extends StatelessWidget {
  const ShutterRing({super.key, this.ready = false, this.pressed = false});
  final bool ready;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    final t = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260);
    return AnimatedContainer(
      duration: t,
      width: 86,
      height: 86,
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(
        color: AppTheme.ink.withValues(alpha: 0.35),
        shape: CircleBorder(side: BorderSide(color: ready ? AppTheme.guide : AppTheme.paper, width: 4)),
      ),
      child: AnimatedScale(
        scale: pressed ? 0.88 : 1,
        duration: t,
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: t,
          decoration: ShapeDecoration(color: ready ? AppTheme.guide : AppTheme.paper, shape: const CircleBorder()),
          child: const Center(child: EyeMark(size: 46)),
        ),
      ),
    );
  }
}

/// Ảnh nhỏ của trang vừa chụp (cho người hỗ trợ đối chiếu).
class PageThumb extends StatelessWidget {
  const PageThumb({super.key, required this.bytes, this.size = 58});
  final Uint8List? bytes;
  final double size;

  static double radiusFor(double size) => size * 0.26;

  @override
  Widget build(BuildContext context) {
    const empty = ColoredBox(
      color: AppTheme.surfaceHigh,
      child: Icon(CupertinoIcons.book_fill, color: AppTheme.mute),
    );
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(radiusFor(size)),
      child: SizedBox.square(
        dimension: size,
        child: bytes == null
            ? empty
            : Image.memory(bytes!, fit: BoxFit.cover, cacheWidth: 180, errorBuilder: (_, _, _) => empty),
      ),
    );
  }
}

/// Khung chung của mọi màn hình con: nền, đầu màn hình, nội dung, dải Quay lại sát mép dưới.
class ChildScreen extends StatelessWidget {
  const ChildScreen({super.key, required this.children, this.background, this.overlay});

  final List<Widget> children;
  final Widget? background;

  /// Lớp chỉ để nhìn nằm trên nền, dưới nội dung (quầng sáng khi đang nghe).
  final Widget? overlay;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ?background,
      ?overlay,
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ),
    ],
  );
}

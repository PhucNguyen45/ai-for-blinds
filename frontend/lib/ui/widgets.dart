import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/speech.dart';
import '../strings.dart';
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
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = AppTheme.radius, this.blur = false});

  final Widget child;
  final double radius;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final body = CustomPaint(
      foregroundPainter: _RimPainter(radius),
      child: ColoredBox(color: blur ? AppTheme.surface.withValues(alpha: 0.72) : AppTheme.surface, child: child),
    );
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(radius),
      child: blur ? BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24), child: body) : body,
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
class VoiceEye extends StatefulWidget {
  const VoiceEye({super.key, required this.active, required this.size, this.color = AppTheme.ink});

  final bool active;
  final double size;
  final Color color;

  @override
  State<VoiceEye> createState() => _VoiceEyeState();
}

class _VoiceEyeState extends State<VoiceEye> with SingleTickerProviderStateMixin {
  late final AnimationController _t;

  @override
  void initState() {
    super.initState();
    _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(VoiceEye old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run = widget.active && !MediaQuery.disableAnimationsOf(context);
    if (run && !_t.isAnimating) {
      _t.repeat();
    } else if (!run && _t.isAnimating) {
      _t.reset();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _t,
    builder: (_, _) => EyeMark(
      size: widget.size,
      color: widget.color,
      levels: [
        for (var i = 0; i < 3; i++)
          _t.isAnimating ? 0.5 - 0.5 * math.cos(2 * math.pi * (_t.value * (i == 1 ? 2 : 1) + i * 0.3)) : 0,
      ],
    ),
  );
}

/// Ảnh trang sách phóng mờ làm nền, như màn hình đang phát của trình nghe nhạc. Không có ảnh thì nền đen.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({super.key, this.image, this.color});

  final Uint8List? image;

  /// Dùng thay ảnh (màn hình đọc sách lấy màu bìa).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final b = image, c = color;
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: AppTheme.ink),
          if (b != null)
            ClipRect(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 40, sigmaY: 40, tileMode: TileMode.clamp),
                child: Image.memory(
                  b,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  cacheWidth: 120,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            )
          else if (c != null)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(center: const Alignment(-0.5, -1.1), radius: 1.5, colors: [c, AppTheme.ink]),
              ),
            ),
          // Trang giấy trắng tinh vẫn phải tối đủ để chữ trắng đọc rõ.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xB8000000), Color(0xE0000000)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Quầng sáng nhiều màu chạy quanh mép màn hình khi app đang nghe hoặc đang đọc trang.
/// Máy tắt hiệu ứng chuyển động thì quầng sáng đứng yên.
class EdgeGlow extends StatefulWidget {
  const EdgeGlow({super.key, required this.active});
  final bool active;

  @override
  State<EdgeGlow> createState() => _EdgeGlowState();
}

class _EdgeGlowState extends State<EdgeGlow> with SingleTickerProviderStateMixin {
  late final AnimationController _t;

  @override
  void initState() {
    super.initState();
    _t = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(EdgeGlow old) {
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
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedOpacity(
      opacity: widget.active ? 1 : 0,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 350),
      child: RepaintBoundary(
        child: CustomPaint(painter: _GlowPainter(_t), size: Size.infinite),
      ),
    ),
  );
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.t) : super(repaint: t);
  final Animation<double> t;

  static const _colors = [
    Color(0xFFFFD60A),
    Color(0xFFFF7A45),
    Color(0xFFFF4F9A),
    Color(0xFF9A6BFF),
    Color(0xFF4DA3FF),
    Color(0xFF5BE3C2),
    Color(0xFFFFD60A),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(r, const Radius.circular(44));
    final shader = SweepGradient(colors: _colors, transform: GradientRotation(2 * math.pi * t.value)).createShader(r);
    void ring(double width, double blur, double alpha) => canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = Colors.white.withValues(alpha: alpha)
        ..shader = shader
        ..maskFilter = blur == 0 ? null : MaskFilter.blur(BlurStyle.normal, blur),
    );
    ring(34, 22, 0.75);
    ring(12, 6, 0.9);
    ring(5, 0, 1);
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.t != t;
}

/// Thanh nổi ở mép dưới màn hình chính: một viên kính chứa ba nút.
class GlassBar extends StatelessWidget {
  const GlassBar({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: AppTheme.tileHeight,
    child: Glass(
      radius: 38,
      blur: true,
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final c in children) Expanded(child: c)],
        ),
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
          color: focused ? const Color(0xFF3A3A3D) : Colors.transparent,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(33),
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
  });

  final String label;
  final String spoken;
  final IconData icon;
  final Alignment alignment;
  final VoidCallback onActivate;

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
            child: Glass(radius: 27, blur: true, child: Icon(icon, size: 26, color: AppTheme.paper)),
          ),
        ),
      ),
    ),
  );
}

/// Viên đen giữa mép trên, như Dynamic Island: con mắt và một từ cho biết app đang làm gì.
class StatusIsland extends StatelessWidget {
  const StatusIsland({super.key, required this.text, required this.active});
  final String text;
  final bool active;

  @override
  Widget build(BuildContext context) => Container(
    height: 42,
    padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
    decoration: const ShapeDecoration(color: AppTheme.ink, shape: StadiumBorder()),
    child: AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          VoiceEye(active: active, size: 27, color: active ? AppTheme.guide : AppTheme.paper),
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

/// Phụ đề: luôn hiện câu app đang nói (học theo Envision), chữ nổi thẳng trên nền tối.
class CaptionLine extends StatelessWidget {
  const CaptionLine({super.key, required this.caption});
  final ValueListenable<Caption> caption;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Caption>(
    valueListenable: caption,
    builder: (context, c, _) => Container(
      constraints: const BoxConstraints(minHeight: 54),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(
        c.text.isEmpty ? S.captionIdle : c.text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 17,
          height: 1.35,
          letterSpacing: -0.2,
          fontWeight: FontWeight.w500,
          color: c.speaking ? AppTheme.paper : AppTheme.mute,
        ),
      ),
    ),
  );
}

/// Lời đọc từng câu như lời bài hát: câu đang đọc màu vàng, các câu khác dịu đi, tự cuộn theo giọng đọc.
/// Không đọc thì mọi câu đều trắng.
class ReadingText extends StatefulWidget {
  const ReadingText({super.key, required this.sentences, required this.active, this.fontSize = 26});

  final List<String> sentences;

  /// Câu đang đọc; -1 khi không đọc.
  final int active;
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
    }
  }

  /// Cuộn để câu đang đọc nằm ở khoảng một phần sáu trên của khung.
  void _follow() {
    final c = _current.currentContext;
    if (!mounted || c == null) return;
    Scrollable.ensureVisible(
      c,
      alignment: 0.16,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final reading = widget.active >= 0;
    // Chữ tan dần ở mép dưới thay vì bị cắt ngang dòng.
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: [0, 0.88, 1],
        colors: [Colors.white, Colors.white, Color(0x00FFFFFF)],
      ).createShader(r),
      child: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.only(bottom: 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < widget.sentences.length; i++)
              Padding(
                key: i == widget.active ? _current : null,
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  widget.sentences[i],
                  style: TextStyle(
                    fontFamily: AppTheme.display,
                    fontSize: widget.fontSize,
                    height: 1.32,
                    letterSpacing: -0.3,
                    fontWeight: FontWeight.w600,
                    color: !reading ? AppTheme.paper : (i == widget.active ? AppTheme.guide : AppTheme.mute),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bốn góc mảnh ôm trang sách trong khung camera.
class PageBrackets extends StatelessWidget {
  const PageBrackets({super.key});

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _BracketPainter(), child: const SizedBox.expand());
}

class _BracketPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final arm = math.min(34.0, size.shortestSide * 0.14);
    const r = 20.0;
    final path = Path();
    void corner(Offset o, double dx, double dy) => path
      ..moveTo(o.dx, o.dy + dy * (r + arm))
      ..lineTo(o.dx, o.dy + dy * r)
      ..arcToPoint(Offset(o.dx + dx * r, o.dy), radius: const Radius.circular(r), clockwise: dx * dy > 0)
      ..lineTo(o.dx + dx * (r + arm), o.dy);
    corner(Offset.zero, 1, 1);
    corner(Offset(size.width, 0), -1, 1);
    corner(Offset(0, size.height), 1, -1);
    corner(Offset(size.width, size.height), -1, -1);
    Paint line(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    // Viền tối dưới nét trắng: góc vẫn nổi khi trang sách trắng, sáng.
    canvas.drawPath(path, line(const Color(0x8C000000), 7));
    canvas.drawPath(path, line(AppTheme.paper, 3.5));
  }

  @override
  bool shouldRepaint(_BracketPainter old) => false;
}

/// Nút chụp như máy ảnh iPhone, giữa là con mắt của logo (chỉ để nhìn: cả vùng chụp là nút).
class ShutterRing extends StatelessWidget {
  const ShutterRing({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 88,
    height: 88,
    padding: const EdgeInsets.all(4),
    decoration: ShapeDecoration(
      color: AppTheme.ink.withValues(alpha: 0.4),
      shape: const CircleBorder(side: BorderSide(color: AppTheme.paper, width: 4)),
    ),
    child: const DecoratedBox(
      decoration: ShapeDecoration(color: AppTheme.paper, shape: CircleBorder()),
      child: Center(child: EyeMark(size: 48)),
    ),
  );
}

/// Ảnh nhỏ của trang vừa chụp (cho người hỗ trợ đối chiếu).
class PageThumb extends StatelessWidget {
  const PageThumb({super.key, required this.bytes, this.size = 58});
  final Uint8List? bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    const empty = ColoredBox(
      color: AppTheme.surfaceHigh,
      child: Icon(CupertinoIcons.book_fill, color: AppTheme.mute),
    );
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(size * 0.26),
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

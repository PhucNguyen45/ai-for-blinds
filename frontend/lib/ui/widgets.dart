import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/speech.dart';
import '../strings.dart';
import 'explore.dart';
import 'theme.dart';

/// Viền chọn: vẽ trong khoảng đệm quanh nút (trên nền tối), nên thấy rõ cả với nút màu sáng.
/// Khoảng đệm luôn có sẵn để nút không nhảy kích thước khi được chọn.
class FocusFrame extends StatelessWidget {
  const FocusFrame({
    super.key,
    required this.focused,
    required this.child,
    this.radius = AppTheme.radius,
    this.color = AppTheme.paper,
  });

  final bool focused;
  final Widget child;
  final double radius;

  /// Màu viền: trắng trên nền tối, đen trên đầu màn hình màu sáng.
  final Color color;

  static const gap = 5.0;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedContainer(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 140),
      padding: const EdgeInsets.all(gap),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius + gap),
        border: Border.all(color: focused ? color : Colors.transparent, width: 3),
      ),
      child: AnimatedScale(
        scale: focused && !reduce ? 0.97 : 1,
        duration: const Duration(milliseconds: 140),
        child: child,
      ),
    );
  }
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

/// Ba nút lớn ở mép dưới màn hình chính: mỗi nút một khối màu, biểu tượng lớn trên, chữ dưới.
class ColorTile extends StatelessWidget {
  const ColorTile({
    super.key,
    required this.label,
    required this.spoken,
    required this.icon,
    required this.color,
    required this.onActivate,
    this.height = AppTheme.tileHeight,
  });

  final String label;
  final String spoken;
  final IconData icon;
  final Color color;
  final VoidCallback onActivate;
  final double height;

  @override
  Widget build(BuildContext context) {
    // Nhãn dài ("Nghe chi tiết") xuống hai dòng thay vì bị thu nhỏ.
    final shown = label.length > 9 ? label.replaceFirst(' ', '\n') : label;
    return ExploreTarget(
      label: label,
      spoken: spoken,
      onActivate: onActivate,
      builder: (context, focused) => FocusFrame(
        focused: focused,
        child: Container(
          height: height - FocusFrame.gap * 2,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AppTheme.radius)),
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 36, color: AppTheme.ink),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.bottomLeft,
                  child: Text(
                    shown,
                    style: const TextStyle(
                      fontSize: 20,
                      height: 1.1,
                      letterSpacing: -0.3,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nút góc trên (Cài đặt, Trợ giúp): nền tối trong mờ nổi trên hình camera.
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.label,
    required this.spoken,
    required this.icon,
    required this.onActivate,
    this.accent = AppTheme.guide,
  });

  final String label;
  final String spoken;
  final IconData icon;
  final Color accent;
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) {
    return ExploreTarget(
      label: label,
      spoken: spoken,
      onActivate: onActivate,
      builder: (context, focused) => FocusFrame(
        focused: focused,
        radius: 35,
        child: Container(
          height: AppTheme.minTouch - FocusFrame.gap * 2,
          decoration: BoxDecoration(
            color: AppTheme.ink.withValues(alpha: 0.84),
            borderRadius: BorderRadius.circular(35),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 28, color: accent),
                  const SizedBox(width: 10),
                  Text(
                    label,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.paper),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hàng bấm được trong danh sách (Cài đặt, Thư viện, câu hỏi gợi ý).
class RowButton extends StatelessWidget {
  const RowButton({
    super.key,
    required this.title,
    required this.spoken,
    required this.icon,
    required this.accent,
    required this.onActivate,
    this.subtitle,
    this.value,
    this.valueOn = true,
  });

  final String title;
  final String spoken;
  final IconData icon;
  final Color accent;
  final VoidCallback onActivate;
  final String? subtitle;

  /// Giá trị hiện tại (vd "Bình thường", "Bật"), hiện thành nhãn vàng ở cuối hàng.
  final String? value;

  /// `false` (vd "Tắt"): nhãn chỉ có viền, nhìn khác hẳn nhãn vàng.
  final bool valueOn;

  @override
  Widget build(BuildContext context) {
    return ExploreTarget(
      label: value == null ? title : '$title: $value',
      spoken: spoken,
      onActivate: onActivate,
      builder: (context, focused) => FocusFrame(
        focused: focused,
        radius: 22,
        child: Container(
          constraints: const BoxConstraints(minHeight: AppTheme.minTouch - FocusFrame.gap * 2),
          decoration: BoxDecoration(color: AppTheme.surfaceHigh, borderRadius: BorderRadius.circular(22)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, size: 26, color: AppTheme.ink),
              ),
              const SizedBox(width: 14),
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
                            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: AppTheme.paper),
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15, color: AppTheme.mute),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (value != null) ...[
                const SizedBox(width: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 132),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: valueOn ? AppTheme.guide : null,
                        border: Border.all(color: valueOn ? AppTheme.guide : AppTheme.mute, width: 2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        value!,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: valueOn ? AppTheme.ink : AppTheme.paper,
                        ),
                      ),
                    ),
                  ),
                ),
              ] else
                const Icon(Icons.chevron_right_rounded, size: 30, color: AppTheme.mute),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dải "Quay lại" chiếm cả mép dưới của mọi màn hình con: luôn cùng một chỗ.
class BackBar extends StatelessWidget {
  const BackBar({super.key, required this.onActivate, this.height = 96});

  final VoidCallback onActivate;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ExploreTarget(
      label: S.back,
      spoken: S.backSay,
      onActivate: onActivate,
      builder: (context, focused) => FocusFrame(
        focused: focused,
        child: Container(
          height: height - FocusFrame.gap * 2,
          decoration: BoxDecoration(
            color: AppTheme.ink,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(color: AppTheme.paper, width: 2.5),
          ),
          child: const Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.arrow_back_rounded, size: 32, color: AppTheme.paper),
                  SizedBox(width: 10),
                  Text(
                    S.back,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.paper),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Đầu màn hình con: khối màu của chức năng, tràn lên cả thanh trạng thái, tên màn hình cỡ lớn.
/// Chạm một lần nghe lại lời giới thiệu màn hình. Đặt ngoài `SafeArea` trên, không chừa lề.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    required this.intro,
    required this.onIntro,
    required this.color,
    this.badge,
    this.trailing,
  });

  final String title;
  final String intro;
  final VoidCallback onIntro;
  final Color color;
  final String? badge;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // Màn hình thấp: đầu gọn lại để nhường chỗ cho các nút.
    final tall = MediaQuery.sizeOf(context).height >= 740;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: color,
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(AppTheme.radius)),
        ),
        child: Stack(
          children: [
            // Con mắt lớn, mờ, bị cắt ở góc phải: chỉ để trang trí. Tên dài hoặc có ảnh thì bỏ, để không nằm dưới chữ.
            if (trailing == null && title.length <= 10)
              Positioned(
                right: -46,
                top: 0,
                bottom: 0,
                width: 190,
                child: OverflowBox(
                  maxHeight: 190,
                  child: EyeMark(size: 190, color: AppTheme.ink.withValues(alpha: 0.1)),
                ),
              ),
            SafeArea(
              bottom: false,
              child: ExploreTarget(
                label: title,
                spoken: intro,
                onActivate: onIntro,
                builder: (context, focused) => FocusFrame(
                  focused: focused,
                  color: AppTheme.ink,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: tall ? 88 : 54),
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: tall ? 32 : 26,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                              letterSpacing: -0.6,
                              color: AppTheme.ink,
                            ),
                          ),
                        ),
                        if (badge != null) ...[const SizedBox(width: 8), Tag(text: badge!, color: color)],
                        if (trailing != null) ...[const SizedBox(width: 10), trailing!],
                        const SizedBox(width: 10),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nhãn nhỏ nền đen, chữ màu (loại hình, "Bản mẫu", số trang): đặt trên khối màu sáng.
class Tag extends StatelessWidget {
  const Tag({super.key, required this.text, this.color = AppTheme.guide});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(color: AppTheme.ink, borderRadius: BorderRadius.circular(999)),
      child: Text(
        text,
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

/// Bong bóng phụ đề: luôn hiện câu app đang nói (học theo Envision).
class CaptionBubble extends StatelessWidget {
  const CaptionBubble({super.key, required this.caption});
  final ValueListenable<Caption> caption;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Caption>(
      valueListenable: caption,
      builder: (context, c, _) {
        final idle = c.text.isEmpty;
        return Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.fromLTRB(14, 8, 16, 8),
          decoration: BoxDecoration(color: AppTheme.surfaceHigh, borderRadius: BorderRadius.circular(22)),
          child: Row(
            children: [
              VoiceEye(active: c.speaking, size: 44, color: AppTheme.guide),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  idle ? S.captionIdle : c.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: idle ? AppTheme.mute : AppTheme.paper,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Đoạn văn đọc từng câu: câu đang đọc tô vàng (học theo Lookout), tự cuộn theo giọng đọc.
class ReadingText extends StatefulWidget {
  const ReadingText({
    super.key,
    required this.sentences,
    required this.active,
    this.fontSize = 22,
    this.color = AppTheme.paper,
  });

  final List<String> sentences;

  /// Câu đang đọc; -1 khi không đọc.
  final int active;
  final double fontSize;
  final Color color;

  @override
  State<ReadingText> createState() => _ReadingTextState();
}

class _ReadingTextState extends State<ReadingText> {
  final _scroll = ScrollController();
  double _width = 0;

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

  TextStyle get _base =>
      TextStyle(fontSize: widget.fontSize, height: 1.5, fontWeight: FontWeight.w500, color: widget.color);

  TextSpan _span() => TextSpan(
    style: _base,
    children: [
      for (var i = 0; i < widget.sentences.length; i++) ...[
        if (i > 0) const TextSpan(text: ' '),
        TextSpan(
          text: widget.sentences[i],
          style: i == widget.active
              ? const TextStyle(backgroundColor: AppTheme.guide, color: AppTheme.ink, fontWeight: FontWeight.w600)
              : null,
        ),
      ],
    ],
  );

  /// Cuộn để câu đang đọc nằm ở khoảng một phần tư trên của khung.
  void _follow() {
    if (!mounted || !_scroll.hasClients || _width <= 0) return;
    var offset = 0;
    for (var i = 0; i < widget.active && i < widget.sentences.length; i++) {
      offset += widget.sentences[i].length + 1;
    }
    final painter = TextPainter(
      text: _span(),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: _width);
    final y = painter.getOffsetForCaret(TextPosition(offset: offset), Rect.zero).dy;
    painter.dispose();
    final pos = _scroll.position;
    final target = (y - pos.viewportDimension * 0.25).clamp(0.0, pos.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(target, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        _width = box.maxWidth;
        return SingleChildScrollView(controller: _scroll, child: Text.rich(_span()));
      },
    );
  }
}

/// Bốn góc vàng ôm trang sách trong khung camera (học theo khung tài liệu của Lookout).
class PageBrackets extends StatelessWidget {
  const PageBrackets({super.key, this.color = AppTheme.guide});
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _BracketPainter(color), child: const SizedBox.expand());
}

class _BracketPainter extends CustomPainter {
  _BracketPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final arm = math.min(46.0, size.shortestSide * 0.18);
    const r = 14.0;
    // Viền tối dưới nét vàng: góc vẫn nổi khi trang sách trắng, sáng.
    final shadow = Paint()
      ..color = AppTheme.ink.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    void corner(Offset o, double dx, double dy) {
      final path = Path()
        ..moveTo(o.dx, o.dy + dy * arm)
        ..lineTo(o.dx, o.dy + dy * r)
        ..quadraticBezierTo(o.dx, o.dy, o.dx + dx * r, o.dy)
        ..lineTo(o.dx + dx * arm, o.dy);
      canvas.drawPath(path, shadow);
      canvas.drawPath(path, p);
    }

    corner(Offset.zero, 1, 1);
    corner(Offset(size.width, 0), -1, 1);
    corner(Offset(0, size.height), 1, -1);
    corner(Offset(size.width, size.height), -1, -1);
  }

  @override
  bool shouldRepaint(_BracketPainter old) => old.color != color;
}

/// Nút chụp vẽ trong vùng chụp (chỉ để nhìn: cả vùng chụp là nút): con mắt của logo trong vòng tròn vàng.
/// Khi đang chờ máy chủ, vòng ngoài thành vòng quay vàng, ba vạch trong mắt nhấp nhô.
class ShutterRing extends StatelessWidget {
  const ShutterRing({super.key, required this.busy});
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 108,
      height: 108,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (busy)
            const SizedBox.expand(child: CircularProgressIndicator(strokeWidth: 6, color: AppTheme.guide))
          else
            Container(
              decoration: BoxDecoration(
                color: AppTheme.ink.withValues(alpha: 0.35),
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.paper, width: 5),
              ),
            ),
          Container(
            width: 86,
            height: 86,
            decoration: const BoxDecoration(color: AppTheme.guide, shape: BoxShape.circle),
            child: Center(child: VoiceEye(active: busy, size: 60)),
          ),
        ],
      ),
    );
  }
}

/// Nhãn trạng thái giữa đáy vùng chụp.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.text, this.color = AppTheme.paper});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(color: AppTheme.ink.withValues(alpha: 0.86), borderRadius: BorderRadius.circular(999)),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}

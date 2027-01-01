import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../library/library_data.dart';
import 'theme.dart';

/// Hai màu bìa sách: sáng ở góc trên, đậm ở góc dưới.
List<Color> bookColors(String key) => switch (key) {
  'ask' => const [Color(0xFF4C96FF), Color(0xFF14318A)],
  'guide' => const [Color(0xFFFFA24A), Color(0xFF98300C)],
  _ => const [Color(0xFF38C793), Color(0xFF064B3B)],
};

/// Số lớp trong tên sách ("Tiếng Việt 4, tập 1" → "4").
String? bookGrade(String title) => RegExp(r'(?<!tập )\b(1[0-2]|[1-9])\b', caseSensitive: false).stringMatch(title);

enum _Art { plant, land, shapes, letters, waves }

_Art _artOf(String title) {
  final t = title.toLowerCase();
  bool has(List<String> words) => words.any(t.contains);
  if (has(['địa', 'lịch sử'])) return _Art.land;
  if (has(['tự nhiên', 'khoa học', 'sinh'])) return _Art.plant;
  if (has(['toán', 'hình học', 'tin học', 'vật l', 'hóa', 'hoá'])) return _Art.shapes;
  if (has(['tiếng', 'ngữ văn', 'tập đọc', 'đạo đức'])) return _Art.letters;
  return _Art.waves;
}

/// Bìa sách vẽ sẵn: màu chuyển, hình theo môn học, tên sách và số lớp. Kho sách không có ảnh bìa
/// nên hình được vẽ bằng mã, không lấy từ bìa sách thật. Cao bao nhiêu thì rộng bằng ba phần tư.
class BookCover extends StatelessWidget {
  const BookCover({super.key, required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    final grade = bookGrade(book.title);
    final colors = bookColors(book.color);
    return AspectRatio(
      aspectRatio: 0.74,
      child: LayoutBuilder(
        builder: (context, box) {
          final h = box.maxHeight;
          final shape = BorderRadius.horizontal(left: Radius.circular(h * 0.03), right: Radius.circular(h * 0.08));
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: shape,
              boxShadow: [BoxShadow(color: const Color(0x80000000), blurRadius: h * 0.12, offset: Offset(0, h * 0.05))],
            ),
            child: ClipRRect(
              borderRadius: shape,
              child: CustomPaint(
                painter: _CoverPainter(_artOf(book.title), colors),
                // Bìa nhỏ (góc màn hình đọc sách) chỉ có hình, chữ sẽ không đọc nổi.
                child: h < 110
                    ? null
                    : Padding(
                        padding: EdgeInsets.fromLTRB(h * 0.11, h * 0.07, h * 0.06, h * 0.06),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (grade != null)
                              Text(
                                grade,
                                textScaler: TextScaler.noScaling,
                                style: TextStyle(
                                  fontFamily: AppTheme.display,
                                  fontSize: h * 0.24,
                                  height: 1,
                                  letterSpacing: -1,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            const Spacer(),
                            Text(
                              grade == null ? book.title : book.title.replaceFirst(' $grade', ''),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(
                                fontFamily: AppTheme.display,
                                fontSize: h * 0.076,
                                height: 1.2,
                                letterSpacing: -0.2,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Vẽ trong khung 100 × 135 rồi co giãn theo cỡ bìa.
class _CoverPainter extends CustomPainter {
  const _CoverPainter(this.art, this.colors);
  final _Art art;
  final List<Color> colors;

  static Paint _white(double a) => Paint()..color = Colors.white.withValues(alpha: a);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 135);
    const all = Rect.fromLTWH(0, 0, 100, 135);
    canvas.drawRect(
      all,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ).createShader(all),
    );
    switch (art) {
      case _Art.plant:
        _plant(canvas);
      case _Art.land:
        _land(canvas);
      case _Art.shapes:
        _shapes(canvas);
      case _Art.letters:
        _letters(canvas);
      case _Art.waves:
        _waves(canvas);
    }
    // Chân bìa đậm dần cho tên sách nổi rõ.
    const foot = Rect.fromLTRB(0, 74, 100, 135);
    canvas.drawRect(
      foot,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.55, 1],
          colors: [colors.last.withValues(alpha: 0), colors.last.withValues(alpha: 0.88), colors.last],
        ).createShader(foot),
    );
    // Vệt sáng, vệt tối dọc gáy và ánh sáng chéo mặt bìa.
    const spine = Rect.fromLTWH(0, 0, 11, 135);
    canvas
      ..drawRect(
        spine,
        Paint()
          ..shader = const LinearGradient(
            stops: [0, 0.3, 0.7, 1],
            colors: [Color(0x33000000), Color(0x66FFFFFF), Color(0x40000000), Color(0x00000000)],
          ).createShader(spine),
      )
      ..drawRect(
        all,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: [0, 0.35, 0.36, 1],
            colors: [Color(0x33FFFFFF), Color(0x0DFFFFFF), Color(0x00FFFFFF), Color(0x00FFFFFF)],
          ).createShader(all),
      );
  }

  /// Mầm cây hai lá dưới mặt trời.
  void _plant(Canvas c) {
    c
      ..drawCircle(const Offset(74, 30), 13, _white(0.92))
      ..drawCircle(const Offset(74, 30), 20, _white(0.16))
      ..drawCircle(const Offset(74, 30), 28, _white(0.10));
    final stem = Path()
      ..moveTo(55, 112)
      ..cubicTo(53, 96, 54, 84, 56, 66);
    c.drawPath(
      stem,
      _white(0.95)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3.6,
    );
    Path leaf(Offset from, double angle, double length) {
      final p = Path()
        ..moveTo(0, 0)
        ..cubicTo(length * 0.25, -length * 0.42, length * 0.8, -length * 0.34, length, 0)
        ..cubicTo(length * 0.7, length * 0.22, length * 0.25, length * 0.2, 0, 0)
        ..close();
      return p.transform(
        (Matrix4.identity()
              ..translateByDouble(from.dx, from.dy, 0, 1)
              ..rotateZ(angle))
            .storage,
      );
    }

    c
      ..drawPath(leaf(const Offset(56, 70), -0.55, 34), _white(0.95))
      ..drawPath(leaf(const Offset(55, 80), math.pi + 0.45, 34), _white(0.72));
    c.drawPath(
      Path()
        ..moveTo(0, 104)
        ..quadraticBezierTo(52, 88, 100, 106)
        ..lineTo(100, 135)
        ..lineTo(0, 135)
        ..close(),
      _white(0.14),
    );
  }

  /// Ba lớp núi, mặt trời và dòng sông.
  void _land(Canvas c) {
    c
      ..drawCircle(const Offset(68, 36), 13, _white(0.92))
      ..drawCircle(const Offset(68, 36), 21, _white(0.14));
    void hill(List<double> p, double a) => c.drawPath(
      Path()
        ..moveTo(0, 135)
        ..lineTo(0, p[0])
        ..cubicTo(18, p[1], 30, p[1], 44, p[2])
        ..cubicTo(60, p[3], 76, p[3], 100, p[4])
        ..lineTo(100, 135)
        ..close(),
      _white(a),
    );
    hill(const [72, 42, 66, 84, 50], 0.22);
    hill(const [88, 70, 82, 66, 78], 0.34);
    hill(const [98, 96, 88, 84, 98], 0.5);
    c.drawPath(
      Path()
        ..moveTo(56, 88)
        ..cubicTo(40, 98, 70, 104, 50, 120),
      _white(0.85)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3.4,
    );
  }

  /// Hình tròn, tam giác, hình vuông chồng lên nhau.
  void _shapes(Canvas c) {
    c
      ..drawCircle(const Offset(64, 44), 22, _white(0.9))
      ..drawPath(Path()..addPolygon(const [Offset(20, 92), Offset(46, 48), Offset(72, 92)], true), _white(0.55))
      ..drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(58, 60, 32, 32), const Radius.circular(5)), _white(0.34));
  }

  /// Hai bong bóng lời nói.
  void _letters(Canvas c) {
    void bubble(Rect r, double a, {required bool left}) {
      final x = left ? r.left + 10 : r.right - 10;
      c.drawPath(
        Path.combine(
          PathOperation.union,
          Path()..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(13))),
          Path()..addPolygon([
            Offset(x - 6, r.bottom - 3),
            Offset(x + 6, r.bottom - 3),
            Offset(left ? x - 5 : x + 5, r.bottom + 10),
          ], true),
        ),
        _white(a),
      );
    }

    bubble(const Rect.fromLTWH(42, 24, 48, 32), 0.92, left: false);
    bubble(const Rect.fromLTWH(18, 60, 46, 28), 0.5, left: true);
    for (final (i, w) in const [26.0, 16.0].indexed) {
      c.drawLine(
        Offset(53, 35.0 + i * 10),
        Offset(53 + w, 35.0 + i * 10),
        Paint()
          ..color = colors.last
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 3.4,
      );
    }
  }

  /// Các vạch âm thanh.
  void _waves(Canvas c) {
    const h = [14.0, 30.0, 22.0, 42.0, 26.0, 34.0, 12.0];
    for (final (i, v) in h.indexed) {
      c.drawLine(
        Offset(22 + i * 10.5, 62 - v / 2),
        Offset(22 + i * 10.5, 62 + v / 2),
        _white(i.isEven ? 0.92 : 0.6)
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 5,
      );
    }
  }

  @override
  bool shouldRepaint(_CoverPainter old) => old.art != art || old.colors != colors;
}

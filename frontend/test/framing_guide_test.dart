// Hướng dẫn căn chỉnh khi ngắm: đo khung, đo nghiêng, phân loại, chống lặp lời nhắc.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tnp_vision/reader/framing_guide.dart';
import 'package:tnp_vision/strings.dart';

/// Khung Y giả: [pixel] trả về độ sáng tại (x, y). [pad] thêm byte thừa cuối mỗi hàng như camera thật.
LumaFrame frame(int w, int h, int Function(int x, int y) pixel, {int pad = 0}) {
  final stride = w + pad;
  final b = Uint8List(stride * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      b[y * stride + x] = pixel(x, y);
    }
  }
  return LumaFrame(bytes: b, width: w, height: h, rowStride: stride);
}

/// Trang sách giả: giấy sáng, dòng chữ tối dày 8 điểm ảnh, cách nhau 16.
LumaFrame page({int paper = 200, int ink = 40}) =>
    frame(640, 480, (x, y) => (y ~/ 8).isEven && (x ~/ 8).isEven ? ink : paper, pad: 64);

void main() {
  group('đo khung', () {
    test('trang có chữ: sáng và nét', () {
      final m = page().measure();
      expect(m.brightness, greaterThan(100));
      expect(m.sharpness, greaterThan(FramingThresholds.blurSharpness));
      expect(classifyFrame(m), FramingState.ready);
    });

    test('khung tối đen: quá tối', () {
      final m = frame(640, 480, (_, _) => 12).measure();
      expect(m.brightness, closeTo(12, 0.01));
      expect(classifyFrame(m), FramingState.dark);
    });

    test('khung đều màu (mờ hẳn): phương sai Laplace gần 0', () {
      final m = frame(640, 480, (_, _) => 150).measure();
      expect(m.sharpness, closeTo(0, 0.01));
      expect(classifyFrame(m), FramingState.blurry);
    });

    test('chuyển sáng tối rất từ từ (nhòe): vẫn là mờ', () {
      final m = frame(640, 480, (x, _) => 60 + x * 100 ~/ 640).measure();
      expect(classifyFrame(m), FramingState.blurry);
    });

    test('khung quá nhỏ không làm lỗi', () {
      final m = frame(2, 2, (_, _) => 200).measure();
      expect(m.sharpness, 0);
    });
  });

  group('nghiêng và rung', () {
    test('nằm ngang màn hình hướng lên: 0 độ; dựng đứng: 90 độ', () {
      final t = MotionTracker();
      expect(t.tiltDegrees, isNull, reason: 'chưa có số đo');
      for (var i = 0; i < 5; i++) {
        t.add(0, 0, 9.81);
      }
      expect(t.tiltDegrees, closeTo(0, 0.5));
      t.reset();
      for (var i = 0; i < 5; i++) {
        t.add(0, 9.81, 0);
      }
      expect(t.tiltDegrees, closeTo(90, 0.5));
    });

    test('nghiêng 30 độ thì nhắc, 10 độ thì không', () {
      final m = page().measure();
      expect(classifyFrame(m, tiltDegrees: 30), FramingState.tilted);
      expect(classifyFrame(m, tiltDegrees: 10), FramingState.ready);
    });

    test('cầm máy dựng lên để chụp đồ vật, cảnh vật: không nhắc đặt song song mặt bàn', () {
      for (final goc in const [50.0, 75.0, 90.0, 110.0]) {
        expect(classifyFrame(page().measure(), tiltDegrees: goc), FramingState.ready, reason: '$goc độ');
      }
    });

    test('gia tốc dao động mạnh: đang rung; cầm yên: không', () {
      final t = MotionTracker();
      for (var i = 0; i < 8; i++) {
        t.add(0, 0, 9.81 + (i.isEven ? 0.2 : -0.2));
      }
      expect(t.shaking, isFalse);
      for (var i = 0; i < 8; i++) {
        t.add(0, 0, 9.81 + (i.isEven ? 2 : -2));
      }
      expect(t.shaking, isTrue);
      expect(classifyFrame(page().measure(), shaking: true), FramingState.blurry);
    });

    test('ưu tiên: tối trước, rồi nghiêng, rồi rung', () {
      final dark = frame(640, 480, (_, _) => 10).measure();
      expect(classifyFrame(dark, tiltDegrees: 40, shaking: true), FramingState.dark);
      expect(classifyFrame(page().measure(), tiltDegrees: 40, shaking: true), FramingState.tilted);
    });
  });

  group('chống lặp lời nhắc', () {
    final t0 = DateTime(2026, 11, 29, 9);
    DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

    test('mỗi trạng thái có câu riêng trong strings.dart; sẵn sàng không nói', () {
      expect(FramingState.dark.prompt, S.framingDark);
      expect(FramingState.blurry.prompt, S.framingBlurry);
      expect(FramingState.tilted.prompt, S.framingTilted);
      expect(FramingState.ready.prompt, isNull);
    });

    test('phải ổn định hai khung mới báo, rồi không báo lại khi vẫn vậy', () {
      final g = FramingGuide();
      expect(g.update(FramingState.dark, at(0), canSpeak: true), isNull);
      expect(g.update(FramingState.dark, at(300), canSpeak: true), FramingState.dark);
      expect(g.update(FramingState.dark, at(600), canSpeak: true), isNull);
      expect(g.update(FramingState.dark, at(3000), canSpeak: true), isNull);
    });

    test('một khung lẻ chen giữa không làm đổi trạng thái', () {
      final g = FramingGuide();
      g.update(FramingState.ready, at(0), canSpeak: true);
      expect(g.update(FramingState.ready, at(300), canSpeak: true), FramingState.ready);
      expect(g.update(FramingState.blurry, at(600), canSpeak: true), isNull);
      expect(g.update(FramingState.ready, at(900), canSpeak: true), isNull);
      expect(g.current, FramingState.ready);
    });

    test('vẫn chưa sửa thì nhắc lại sau 8 giây; sẵn sàng thì không nhắc lại', () {
      final g = FramingGuide();
      g.update(FramingState.tilted, at(0), canSpeak: true);
      expect(g.update(FramingState.tilted, at(300), canSpeak: true), FramingState.tilted);
      expect(g.update(FramingState.tilted, at(8000), canSpeak: true), isNull);
      expect(g.update(FramingState.tilted, at(8400), canSpeak: true), FramingState.tilted);

      final r = FramingGuide();
      r.update(FramingState.ready, at(0), canSpeak: true);
      expect(r.update(FramingState.ready, at(300), canSpeak: true), FramingState.ready);
      expect(r.update(FramingState.ready, at(20000), canSpeak: true), isNull);
    });

    test('tối → sẵn sàng → tối trong vòng 4 giây: không nói lại "tối quá"', () {
      final g = FramingGuide();
      g.update(FramingState.dark, at(0), canSpeak: true);
      expect(g.update(FramingState.dark, at(300), canSpeak: true), FramingState.dark);
      g.update(FramingState.ready, at(600), canSpeak: true);
      expect(g.update(FramingState.ready, at(900), canSpeak: true), FramingState.ready);
      g.update(FramingState.dark, at(1200), canSpeak: true);
      expect(g.update(FramingState.dark, at(1500), canSpeak: true), isNull, reason: 'mới nói 1,2 giây trước');
      // Sau 8 giây kể từ lần nói trước, vẫn tối thì nhắc lại.
      expect(g.update(FramingState.dark, at(8400), canSpeak: true), FramingState.dark);
    });

    test('đang không được nói (app đang đọc): hoãn, được nói thì báo ngay', () {
      final g = FramingGuide();
      g.update(FramingState.dark, at(0), canSpeak: false);
      expect(g.update(FramingState.dark, at(300), canSpeak: false), isNull);
      expect(g.update(FramingState.dark, at(600), canSpeak: false), isNull);
      expect(g.update(FramingState.dark, at(900), canSpeak: true), FramingState.dark);
    });

    test('reset (rời camera rồi quay lại ngay): không nhắc lặp trong 4 giây', () {
      final g = FramingGuide();
      g.update(FramingState.ready, at(0), canSpeak: true);
      expect(g.update(FramingState.ready, at(300), canSpeak: true), FramingState.ready);
      g.reset();
      expect(g.current, isNull);
      g.update(FramingState.ready, at(1000), canSpeak: true);
      expect(g.update(FramingState.ready, at(1300), canSpeak: true), isNull);
      g.reset();
      g.update(FramingState.ready, at(6000), canSpeak: true);
      expect(g.update(FramingState.ready, at(6300), canSpeak: true), FramingState.ready);
    });
  });
}

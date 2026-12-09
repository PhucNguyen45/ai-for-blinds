import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sgbe/capture/capture_coach.dart';
import 'package:sgbe/capture/frame_quality.dart';
import 'package:sgbe/capture/live_guide.dart';
import 'package:sgbe/services/motion_sensor.dart';

void main() {
  group('MotionTracker', () {
    test('máy nằm ngang màn hình hướng lên: nghiêng gần 0 độ', () {
      final t = MotionTracker();
      for (var i = 0; i < 10; i++) {
        t.add(0, 0, 9.8);
      }
      expect(t.tiltDegrees, isNotNull);
      expect(t.tiltDegrees!, lessThan(5));
    });

    test('máy dựng đứng: nghiêng gần 90 độ', () {
      final t = MotionTracker();
      for (var i = 0; i < 10; i++) {
        t.add(0, 9.8, 0);
      }
      expect(t.tiltDegrees, isNotNull);
      expect(t.tiltDegrees!, greaterThan(80));
    });

    test('nghiêng vừa phải vượt ngưỡng 15 độ', () {
      final t = MotionTracker();
      // ~45 độ
      for (var i = 0; i < 10; i++) {
        t.add(0, 6.93, 6.93);
      }
      expect(t.tiltDegrees!, greaterThan(tiltThresholdDegrees));
    });

    test('chưa có mẫu thì không có góc', () {
      final t = MotionTracker();
      expect(t.tiltDegrees, isNull);
    });

    test('reset xóa trạng thái', () {
      final t = MotionTracker();
      t.add(0, 0, 9.8);
      expect(t.tiltDegrees, isNotNull);
      t.reset();
      expect(t.tiltDegrees, isNull);
    });
  });

  group('CaptureCoach + tilt', () {
    test('khung ổn nhưng máy nghiêng: nhắc nghiêng', () {
      final signals = <GuideSignal>[];
      final coach = CaptureCoach(
        aiming: () => true,
        mayInterrupt: () => true,
        isTilted: () => true,
        onSignal: signals.add,
      );
      final good = _sharp();
      for (var i = 0; i < 5; i++) {
        coach.onFrame(good);
      }
      expect(signals, isNotEmpty);
      expect(signals.last.issue, CaptureIssue.tilt);
    });

    test('tối thì ưu tiên nhắc tối trước nghiêng', () {
      final signals = <GuideSignal>[];
      final coach = CaptureCoach(
        aiming: () => true,
        mayInterrupt: () => true,
        isTilted: () => true,
        onSignal: signals.add,
      );
      final dark = GrayImage(Uint8List(64 * 48)..fillRange(0, 64 * 48, 8), 64, 48);
      for (var i = 0; i < 5; i++) {
        coach.onFrame(dark);
      }
      expect(signals, isNotEmpty);
      expect(signals.last.issue, CaptureIssue.dark);
    });

    test('không nghiêng và khung ổn: báo sẵn sàng', () {
      final signals = <GuideSignal>[];
      final coach = CaptureCoach(
        aiming: () => true,
        mayInterrupt: () => true,
        isTilted: () => false,
        onSignal: signals.add,
      );
      final good = _sharp();
      for (var i = 0; i < 5; i++) {
        coach.onFrame(good);
      }
      expect(signals, isNotEmpty);
      expect(signals.last.isReady, isTrue);
    });
  });
}

GrayImage _sharp() {
  final px = Uint8List(64 * 48);
  for (var y = 0; y < 48; y++) {
    for (var x = 0; x < 64; x++) {
      px[y * 64 + x] = ((x ~/ 4 + y ~/ 4) % 2 == 0) ? 30 : 220;
    }
  }
  return GrayImage(px, 64, 48);
}

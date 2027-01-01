import 'package:flutter/foundation.dart';

import 'library/library_data.dart';
import 'reader/reader_controller.dart';
import 'services/capture_source.dart';
import 'services/earcons.dart';
import 'services/motion_sensor.dart';
import 'services/platform_bridge.dart';
import 'services/settings_store.dart';
import 'services/speech.dart';
import 'services/speech_input.dart';
import 'ui/explore.dart';

/// Mọi dịch vụ các màn hình cần, gom một chỗ để truyền đi và thay bằng đồ giả khi test.
///
/// Cũng là phản hồi của lớp thao tác: chạm một lần thì tách + rung nhẹ + đọc tên nút,
/// chạm hai lần thì âm xác nhận + rung.
class AppServices implements ExploreFeedback {
  AppServices({
    required this.controller,
    required this.settings,
    required this.speaker,
    required this.capture,
    required this.bridge,
    required this.earcons,
    required this.haptics,
    this.library = const AssetLibrarySource(),
    SpeechInput? speechInput,
    MotionSensor? motion,
  }) : speechInput = speechInput ?? AndroidSpeechInput(trenMay: () => settings.sttOnDevice),
       motion = motion ?? DeviceMotionSensor();

  final ReaderController controller;
  final SettingsStore settings;
  final CaptionedSpeaker speaker;
  final CaptureSource capture;
  final PlatformBridge bridge;
  final EarconPlayer earcons;
  final Haptics haptics;
  final LibrarySource library;

  /// Nhận giọng nói tiếng Việt (màn hình Hỏi).
  final SpeechInput speechInput;

  /// Gia tốc kế cho hướng dẫn căn chỉnh (máy có song song mặt bàn không).
  final MotionSensor motion;

  /// Câu app đang nói, cho phụ đề.
  ValueListenable<Caption> get caption => speaker.caption;

  /// Đã đọc tới chữ thứ mấy của câu đang nói (-1: giọng đọc của máy không báo).
  ValueListenable<int> get progress => speaker.progress;

  @override
  void onFocus(String spoken) {
    earcons.play(Earcon.focus);
    haptics.focus();
    controller.announce(spoken);
  }

  @override
  void onActivate() {
    earcons.play(Earcon.activate);
    haptics.activate();
  }
}

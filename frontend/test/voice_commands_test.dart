import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tnp_vision/reader/voice_commands.dart';
import 'package:tnp_vision/strings.dart';

void main() {
  test('lệnh nói: nhận cả khi có lời đệm và dấu câu', () {
    for (final (cau, lenh) in const [
      ('Đọc lại.', VoiceCommand.repeat),
      ('Bạn ơi, đọc lại giúp mình nhé.', VoiceCommand.repeat),
      ('Đọc chậm lại giúp mình.', VoiceCommand.slower),
      ('nhanh hơn đi', VoiceCommand.faster),
      ('Thôi.', VoiceCommand.stop),
      ('Quay lại', VoiceCommand.back),
      ('Chụp ảnh mới', VoiceCommand.back),
      ('Chụp lại đi.', VoiceCommand.back),
      ('Hướng dẫn', VoiceCommand.help),
    ]) {
      expect(parseVoiceCommand(cau), lenh, reason: cau);
    }
  });

  test('câu hỏi về trang không bị nhầm thành lệnh', () {
    for (final cau in const [
      'Đọc lại câu hỏi số hai giúp mình.',
      'Hướng dẫn mình giải bài ba.',
      'Vì sao thuyền quay lại?',
      'Xe nào chạy nhanh hơn?',
      'Hình vẽ có mấy phần?',
    ]) {
      expect(parseVoiceCommand(cau), VoiceCommand.none, reason: cau);
      expect(isFiller(cau), isFalse, reason: cau);
    }
    expect(isFiller('Ừm.'), isTrue);
  });

  test('số phiên bản hiện trong app khớp pubspec.yaml', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('\nversion: ${S.appVersion}+'));
  });
}

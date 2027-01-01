/// Lệnh nói ngắn ở màn hình Hỏi, làm ngay trên máy, không gửi lên máy chủ.
enum VoiceCommand { repeat, slower, faster, help, stop, back, none }

/// Nhận ra lệnh khi CẢ câu là lệnh. Câu dài hơn ("đọc lại câu số hai") là câu hỏi, để máy chủ trả lời.
VoiceCommand parseVoiceCommand(String text) {
  var t = _normalize(text);
  // Bỏ lời đệm hai đầu: "bạn ơi đọc lại giúp mình nhé" -> "đọc lại"
  t = t.replaceFirst(RegExp(r'^(bạn ơi|ơi|hãy|làm ơn|cho mình|cho em|cho tôi) '), '');
  for (var truoc = ''; truoc != t;) {
    truoc = t;
    t = t.replaceFirst(RegExp(r' (nhé|nha|đi|với|ạ|giúp mình|giúp em|giúp tôi|cho mình|cho em|cho tôi)$'), '');
  }
  return switch (t) {
    'đọc lại' || 'nhắc lại' || 'nói lại' || 'nghe lại' || 'đọc lại câu trả lời' => VoiceCommand.repeat,
    'đọc chậm lại' || 'nói chậm lại' || 'chậm lại' || 'đọc chậm hơn' || 'chậm hơn' => VoiceCommand.slower,
    'đọc nhanh lên' || 'nói nhanh lên' || 'nhanh lên' || 'đọc nhanh hơn' || 'nhanh hơn' => VoiceCommand.faster,
    'trợ giúp' || 'hướng dẫn' || 'giúp mình' => VoiceCommand.help,
    'dừng' || 'dừng lại' || 'thôi' || 'im lặng' => VoiceCommand.stop,
    'quay lại' ||
    'thoát' ||
    'thoát ra' ||
    'về màn hình chụp' ||
    'chụp trang mới' ||
    'chụp ảnh mới' ||
    'chụp ảnh khác' ||
    'chụp lại' => VoiceCommand.back,
    _ => VoiceCommand.none,
  };
}

/// Chỉ là tiếng ậm ừ (mô hình hay nghe ra khi có tiếng ồn), không phải câu hỏi.
bool isFiller(String text) =>
    const {'', 'ừ', 'ừm', 'à', 'ờ', 'ơ', 'ạ', 'ừ ừ', 'à à', 'hả', 'ha', 'hử'}.contains(_normalize(text));

String _normalize(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[.,!?…:;"“”]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

import 'dart:async';

import 'package:flutter/services.dart';

/// Cầu nối sang mã Android (MainActivity.kt):
/// - nhận sự kiện nút âm lượng để chụp,
/// - mở trang cài đặt giọng đọc của hệ thống.
class PlatformBridge {
  static const _keys = EventChannel('vn.nckh.tnpvision/volume_keys');
  static const _methods = MethodChannel('vn.nckh.tnpvision/system');

  Stream<String>? _volume;

  /// Mỗi lần bấm nút âm lượng phát ra `"up"` hoặc `"down"`.
  /// Chỉ khi màn hình chính đang lắng nghe thì nút âm lượng mới bị app giữ lại;
  /// ở màn hình khác nút vẫn chỉnh âm lượng bình thường.
  Stream<String> get volumeKeys =>
      _volume ??= _keys.receiveBroadcastStream().map((e) => e.toString()).handleError((_) {});

  /// Giữ màn hình sáng khi app đang chờ máy chủ hoặc đang đọc: người dùng không chạm màn hình lúc này,
  /// màn hình tự tắt thì camera và nút âm lượng cũng ngừng theo.
  Future<void> keepAwake(bool on) => _call('keepAwake', on);

  Future<void> openTtsSettings() => _call('openTtsSettings');

  Future<void> _call(String method, [Object? arg]) async {
    try {
      await _methods.invokeMethod<void>(method, arg);
    } on PlatformException {
      // Máy không có trang này: bỏ qua, người dùng tự mở Cài đặt.
    } on MissingPluginException {
      // Đang chạy test hoặc không phải Android.
    }
  }
}

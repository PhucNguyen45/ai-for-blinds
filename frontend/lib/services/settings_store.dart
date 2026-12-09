import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../api/demo_api.dart';
import '../library/library_data.dart';
import '../reader/reader_controller.dart';

/// Một mức tốc độ đọc chọn nhanh trong Cài đặt (thang của flutter_tts: 0,5 là bình thường).
@immutable
class RatePreset {
  const RatePreset(this.value, this.name);
  final double value;
  final String name;
}

/// Cài đặt lưu trên máy. Đổi địa chỉ máy chủ không phải build lại app.
class SettingsStore extends ChangeNotifier implements LibraryCache, HintCounter {
  SettingsStore(this._prefs);

  static Future<SettingsStore> load() async => SettingsStore(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  /// Mặc định là máy chủ HPC của nhóm (https, không cần chỉnh gì khi cài mới).
  /// Đổi lúc build: `--dart-define=SGBE_SERVER=<url>` (hoặc `tool\kiem_va_build.ps1 -MayChu <url>`).
  /// Chạy với laptop: máy ảo dùng http://10.0.2.2:8000, điện thoại thật nhập IP LAN của laptop trong Cài đặt.
  /// Máy đã cài bản cũ vẫn giữ địa chỉ đã lưu.
  static const defaultServer = String.fromEnvironment('SGBE_SERVER', defaultValue: 'https://chickgroup-ai2.hpda.vn');
  static const defaultRate = 0.5;

  /// Bốn mức chọn nhanh; chỉnh tinh từ 0,3 tới 1,0 ở phần cài đặt cho người hỗ trợ.
  static const ratePresets = [
    RatePreset(0.35, 'Chậm'),
    RatePreset(0.5, 'Bình thường'),
    RatePreset(0.65, 'Nhanh'),
    RatePreset(0.8, 'Rất nhanh'),
  ];

  String get serverUrl => _prefs.getString('server_url') ?? defaultServer;
  double get speechRate => _prefs.getDouble('speech_rate') ?? defaultRate;
  bool get demoMode => _prefs.getBool('demo_mode') ?? false;
  String get pageType => _prefs.getString('page_type') ?? 'auto';
  bool get soundOn => _prefs.getBool('sound_on') ?? true;
  bool get vibrateOn => _prefs.getBool('vibrate_on') ?? true;

  /// Nhắc người dùng khi ngắm máy và giữ lại ảnh hỏng rõ.
  bool get captureGuideOn => _prefs.getBool('capture_guide_on') ?? true;

  /// Số đếm sự kiện chụp trên máy này (không lưu ảnh).
  Map<String, int> get captureStats {
    final raw = _prefs.getString('capture_stats');
    if (raw == null) return const {};
    try {
      return {for (final e in (jsonDecode(raw) as Map<String, dynamic>).entries) e.key: (e.value as num).toInt()};
    } catch (_) {
      return const {};
    }
  }

  /// Cộng một vào bộ đếm. Không báo đổi cài đặt.
  Future<void> countCapture(String event) {
    final stats = Map<String, int>.of(captureStats);
    stats[event] = (stats[event] ?? 0) + 1;
    return _prefs.setString('capture_stats', jsonEncode(stats));
  }

  /// Đã nghe gợi ý "chạm hai lần nút Hỏi" sau mô tả trang bao nhiêu lần.
  @override
  int get askHintCount => _prefs.getInt('ask_hint_count') ?? 0;

  /// Đã nghe lời hướng dẫn lần đầu chưa.
  bool get tutorialDone => _prefs.getBool('tutorial_done') ?? false;

  /// Mức gần nhất với tốc độ đang đặt (tốc độ có thể đã chỉnh tinh).
  RatePreset get ratePreset {
    var best = ratePresets.first;
    for (final p in ratePresets) {
      if ((p.value - speechRate).abs() < (best.value - speechRate).abs()) best = p;
    }
    return best;
  }

  /// Mức tốc độ tiếp theo (vòng lại từ đầu), dùng khi chạm hai lần vào "Tốc độ đọc".
  RatePreset get nextRatePreset {
    final i = ratePresets.indexOf(ratePreset);
    return ratePresets[(i + 1) % ratePresets.length];
  }

  Future<void> setServerUrl(String v) => _set(() => _prefs.setString('server_url', ApiClient.normalizeBaseUrl(v)));
  Future<void> setSpeechRate(double v) => _set(() => _prefs.setDouble('speech_rate', v));
  Future<void> setDemoMode(bool v) => _set(() => _prefs.setBool('demo_mode', v));
  Future<void> setPageType(String v) => _set(() => _prefs.setString('page_type', v));
  Future<void> setSoundOn(bool v) => _set(() => _prefs.setBool('sound_on', v));
  Future<void> setVibrateOn(bool v) => _set(() => _prefs.setBool('vibrate_on', v));
  Future<void> setCaptureGuideOn(bool v) => _set(() => _prefs.setBool('capture_guide_on', v));

  /// Không báo đổi cài đặt (không cần dựng lại giao diện).
  @override
  Future<void> setAskHintCount(int v) => _prefs.setInt('ask_hint_count', v);

  Future<void> setTutorialDone(bool v) => _set(() => _prefs.setBool('tutorial_done', v));

  /// Bản thư viện tải lần trước (JSON), để nghe khi mất mạng. Không báo đổi cài đặt.
  @override
  String? get libraryCache => _prefs.getString('library_cache');

  @override
  Future<void> setLibraryCache(String json) => _prefs.setString('library_cache', json);

  Future<void> _set(Future<bool> Function() write) async {
    await write();
    _api = null;
    notifyListeners();
  }

  SgbeApi? _api;

  /// API đang dùng, theo cài đặt hiện tại (máy chủ thật hoặc demo).
  SgbeApi get api => _api ??= demoMode ? DemoApi() : ApiClient(serverUrl);
}

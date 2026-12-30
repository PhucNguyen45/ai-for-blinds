import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tnp_vision/services/settings_store.dart';
import 'package:tnp_vision/services/speech_input.dart';
import 'package:tnp_vision/strings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const kenh = MethodChannel('vn.nckh.tnpvision/stt');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(kenh, null));

  test('mặc định nhận giọng ngay trên máy; tắt trong Cài đặt thì lần nghe sau dùng Google', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsStore.load();
    final goi = <MethodCall>[];
    messenger.setMockMethodCallHandler(kenh, (c) async {
      goi.add(c);
      return c.method == 'available' ? true : ' Hình vẽ có mấy phần. ';
    });
    final stt = AndroidSpeechInput(trenMay: () => settings.sttOnDevice);

    expect(await stt.available(), isTrue);
    final r = await stt.listen();
    expect((r as SttText).text, 'Hình vẽ có mấy phần.');
    expect(goi.map((c) => c.arguments['trenMay']), [true, true]);

    await settings.setSttOnDevice(false);
    await stt.listen();
    expect(goi.last.arguments['trenMay'], isFalse);
  });

  test('im lặng (chữ rỗng) và micro bận: báo đúng câu tiếng Việt; huỷ thì không báo gì', () async {
    Object? tra = '';
    messenger.setMockMethodCallHandler(kenh, (c) async {
      final t = tra;
      if (t is PlatformException) throw t;
      return t;
    });
    final stt = AndroidSpeechInput();
    expect((await stt.listen() as SttFail).message, S.sttNoMatch);
    tra = PlatformException(code: 'BUSY');
    expect((await stt.listen() as SttFail).message, S.sttBusy);
    tra = null;
    expect(await stt.listen(), isA<SttCancelled>());
  });
}

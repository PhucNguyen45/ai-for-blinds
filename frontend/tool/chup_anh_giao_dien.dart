// Chụp lại ảnh giao diện trong docs/anh-giao-dien, không cần điện thoại hay máy ảo.
// Chạy từ thư mục frontend:  flutter test tool/chup_anh_giao_dien.dart
// ignore_for_file: invalid_use_of_visible_for_testing_member
// Hình camera là trang sách vẽ sẵn; phông và biểu tượng là phông thật của app.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tnp_vision/api/demo_api.dart';
import 'package:tnp_vision/app_services.dart';
import 'package:tnp_vision/main.dart';
import 'package:tnp_vision/reader/reader_controller.dart';
import 'package:tnp_vision/services/earcons.dart';
import 'package:tnp_vision/services/settings_store.dart';
import 'package:tnp_vision/services/speech.dart';
import 'package:tnp_vision/services/speech_input.dart';
import 'package:tnp_vision/strings.dart';

import '../test/fakes.dart';

class _TrangSach extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF6B4F3A));
    final trang = Rect.fromLTWH(s.width * .07, s.height * .1, s.width * .86, s.height * .72);
    c.drawRect(trang, Paint()..color = const Color(0xFFF7F2E4));
    final chu = Paint()..color = const Color(0xFF55524A);
    for (var i = 0; i < 6; i++) {
      c.drawRect(Rect.fromLTWH(trang.left + 24, trang.top + 70 + i * 17, trang.width - (i == 5 ? 150 : 48), 6), chu);
    }
    final g = Offset(trang.center.dx, trang.top + trang.height * .55);
    c.drawRect(
      Rect.fromCenter(center: g.translate(0, 45), width: 20, height: 90),
      Paint()..color = const Color(0xFF7A5230),
    );
    c.drawCircle(g.translate(0, -30), 58, Paint()..color = const Color(0xFF4E9A4A));
    c.drawLine(
      Offset(trang.left + 40, g.dy + 90),
      Offset(trang.right - 40, g.dy + 90),
      Paint()
        ..color = const Color(0xFF7A5230)
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_) => false;
}

class _Camera extends FakeCapture {
  _Camera(this.anh);
  final Uint8List anh;

  @override
  Widget preview() => CustomPaint(painter: _TrangSach(), size: Size.infinite);

  @override
  Future<Uint8List?> takePicture() async => anh;
}

void main() {
  testWidgets('chụp ảnh giao diện', (tester) async {
    final khung = GlobalKey();
    late Uint8List anh;
    await tester.runAsync(() async {
      Future<void> nap(String ho, List<String> tep) async {
        final l = FontLoader(ho);
        for (final t in tep) {
          l.addFont(File(t).readAsBytes().then((b) => ByteData.view(b.buffer)));
        }
        await l.load();
      }

      final goc = Platform.environment['FLUTTER_ROOT']!;
      await nap('MaterialIcons', ['$goc/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
      await nap('BeVietnamPro', [
        for (final k in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/BeVietnamPro-$k.ttf',
      ]);
      final r = ui.PictureRecorder();
      _TrangSach().paint(Canvas(r)..scale(2), const Size(360, 780));
      final hinh = await r.endRecording().toImage(720, 1560);
      anh = (await hinh.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    });

    SharedPreferences.setMockInitialValues({'tutorial_done': true, 'demo_mode': true});
    final settings = await SettingsStore.load();
    final speaker = FakeSpeaker();
    final phuDe = CaptionedSpeaker(speaker);
    final am = FakeEarcons();
    final api = DemoApi(delay: const Duration(seconds: 3));
    final controller = ReaderController(api: () => api, speaker: phuDe, earcons: am);
    final stt = FakeSpeechInput()..results.add(SttText(S.askSuggestions[1]));
    final services = AppServices(
      controller: controller,
      settings: settings,
      speaker: phuDe,
      capture: _Camera(anh),
      bridge: FakeBridge(),
      earcons: am,
      haptics: Haptics(),
      speechInput: stt,
      motion: FakeMotion(),
    );
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: khung,
        child: TnpVisionApp(services: services, voiceReady: true),
      ),
    );

    Future<void> cho([int ms = 600]) async {
      // Ảnh (Image.memory) và tệp sách giải mã ngoài đồng hồ giả của test
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      for (var i = 0; i < 6; i++) {
        await tester.pump(Duration(milliseconds: ms ~/ 6));
      }
    }

    Future<void> chup(String ten) async {
      await cho();
      final o = khung.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final h = await o.toImage(pixelRatio: 1.5);
        final b = await h.toByteData(format: ui.ImageByteFormat.png);
        File('docs/anh-giao-dien/$ten.png').writeAsBytesSync(b!.buffer.asUint8List());
      });
    }

    Future<void> bam(String nhan) async {
      final f = find.bySemanticsLabel(nhan).first;
      await tester.tap(f);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(f);
      await cho();
    }

    await controller.announce(S.greeting);
    await chup('1-man-hinh-chinh');
    await tester.tap(find.bySemanticsLabel(S.ask));
    await chup('2-cham-mot-lan');
    await tester.pump(const Duration(seconds: 1));
    await bam(S.captureLabel);
    await chup('3-dang-doc-trang');
    await cho(3000);
    await chup('4-ket-qua');
    await bam(S.ask);
    final nghe = Completer<SttResult>();
    stt.gate = nghe;
    await bam(S.mic);
    stt.partialCtl.add(S.askSuggestions[1]);
    await chup('9-dang-nghe');
    stt.gate = null;
    nghe.complete(SttText(S.askSuggestions[1]));
    await cho(3600);
    await chup('5-hoi');
    await bam(S.back);
    await bam(S.library);
    await cho(1200);
    await chup('6-thu-vien');
    await tester.tapAt(const Offset(180, 160));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(const Offset(180, 160));
    await cho(1200);
    await chup('7-doc-sach');
    await bam(S.back);
    await bam(S.back);
    await bam(S.settings);
    await chup('8-cai-dat');
  });
}

// Chụp lại ảnh giao diện trong docs/anh-giao-dien, không cần điện thoại hay máy ảo.
// Chạy từ thư mục frontend:  flutter test tool/chup_anh_giao_dien.dart
// ignore_for_file: invalid_use_of_visible_for_testing_member
// Hình camera là trang sách vẽ sẵn; phông và biểu tượng là phông thật của app.
import 'dart:async';
import 'dart:convert';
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

/// Trang sách mẫu tự vẽ (không chép sách giáo khoa) nằm trên mặt bàn gỗ.
class _TrangSach extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final ban = Offset.zero & s;
    c.drawRect(
      ban,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF9A6B45), Color(0xFF5E3D26)],
        ).createShader(ban),
    );
    for (var i = 0; i < 16; i++) {
      final y = s.height * i / 15;
      final van = Path()..moveTo(0, y);
      van.cubicTo(s.width * .3, y + 14, s.width * .6, y - 12, s.width, y + 6);
      c.drawPath(
        van,
        Paint()
          ..color = const Color(0x22000000)
          ..style = PaintingStyle.stroke
          ..strokeWidth = i % 3 == 0 ? 2.5 : 1,
      );
    }
    c.save();
    c.translate(s.width / 2, s.height * .45);
    c.rotate(-0.025);
    final trang = Rect.fromCenter(center: Offset.zero, width: s.width * .88, height: s.height * .7);
    c.drawRect(
      trang.shift(const Offset(4, 12)),
      Paint()
        ..color = const Color(0x80000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    c.drawRect(
      trang,
      Paint()
        ..shader = const LinearGradient(
          stops: [0, .1, 1],
          colors: [Color(0xFFD6CDB8), Color(0xFFF8F3E6), Color(0xFFEFE8D6)],
        ).createShader(trang),
    );
    void chu(
      String t,
      Offset o,
      double co, {
      bool dam = false,
      double rong = 260,
      Color mau = const Color(0xFF2B2A27),
    }) {
      TextPainter(
          text: TextSpan(
            text: t,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: co,
              height: 1.5,
              color: mau,
              fontWeight: dam ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
          textDirection: TextDirection.ltr,
        )
        ..layout(maxWidth: rong)
        ..paint(c, o);
    }

    final l = trang.left + 28, t = trang.top;
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(l, t + 30, 62, 24), const Radius.circular(12)),
      Paint()..color = const Color(0xFF2E8B57),
    );
    chu('Bài 12', Offset(l + 12, t + 33), 12, dam: true, mau: Colors.white);
    chu('Các bộ phận của cây', Offset(l, t + 62), 22, dam: true, mau: const Color(0xFF1E5E3A));
    chu(
      'Cây xanh có rễ, thân và lá. Rễ hút nước từ đất. Thân đưa nước lên cao. '
      'Lá hứng ánh nắng để nuôi cây.',
      Offset(l, t + 104),
      14,
    );
    // Cái cây
    final g = Offset(0, t + 400);
    final nau = Paint()..color = const Color(0xFF7A4E2D);
    c.drawRect(Rect.fromLTRB(l, g.dy, trang.right - 28, g.dy + 62), Paint()..color = const Color(0xFFD9B98C));
    final than = Path()
      ..moveTo(-11, g.dy - 110)
      ..quadraticBezierTo(-8, g.dy - 30, -24, g.dy + 2)
      ..lineTo(24, g.dy + 2)
      ..quadraticBezierTo(8, g.dy - 30, 11, g.dy - 110)
      ..close();
    c.drawPath(than, nau);
    for (final (dx, dy) in const [(-62.0, 36.0), (-30.0, 52.0), (4.0, 56.0), (36.0, 50.0), (66.0, 32.0)]) {
      c.drawPath(
        Path()
          ..moveTo(dx * .2, g.dy)
          ..quadraticBezierTo(dx * .35, g.dy + dy * .7, dx, g.dy + dy),
        Paint()
          ..color = nau.color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 5,
      );
    }
    for (final (dx, dy, r, m) in const [
      (-46.0, -124.0, 38.0, 0xFF3C8F4A),
      (46.0, -126.0, 38.0, 0xFF3C8F4A),
      (0.0, -112.0, 40.0, 0xFF347F42),
      (-26.0, -164.0, 38.0, 0xFF4FA65C),
      (28.0, -166.0, 36.0, 0xFF4FA65C),
      (0.0, -146.0, 40.0, 0xFF5DB469),
    ]) {
      c.drawCircle(g.translate(dx, dy), r, Paint()..color = Color(m));
    }
    final chi = Paint()
      ..color = const Color(0xFF55524A)
      ..strokeWidth = 1.2;
    for (final (ten, y, x) in const [('Lá', -150.0, 62.0), ('Thân', -50.0, 14.0), ('Rễ', 28.0, 56.0)]) {
      c.drawLine(g.translate(x, y), g.translate(100, y), chi);
      chu(ten, g.translate(105, y - 11), 14, dam: true);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_) => false;
}

class _Camera extends FakeCapture {
  _Camera(this.anh);
  final Uint8List anh;

  @override
  Widget preview() => Image.memory(anh, fit: BoxFit.cover, gaplessPlayback: true);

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
      await nap('Inter', [
        for (final k in ['Regular', 'Medium', 'SemiBold', 'Bold']) 'assets/fonts/Inter-$k.otf',
      ]);
      await nap('InterDisplay', [
        for (final k in ['SemiBold', 'Bold']) 'assets/fonts/InterDisplay-$k.otf',
      ]);
      final icon = Uri.parse(
        (jsonDecode(File('.dart_tool/package_config.json').readAsStringSync())['packages'] as List).firstWhere(
              (p) => p['name'] == 'cupertino_icons',
            )['rootUri']
            as String,
      ).toFilePath();
      await nap('packages/cupertino_icons/CupertinoIcons', ['$icon/assets/CupertinoIcons.ttf']);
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
      await tester.tap(f, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(f, warnIfMissed: false);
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
    speaker.hold = Completer<void>();
    await bam(S.detail);
    await chup('4-ket-qua');
    speaker.hold?.complete();
    speaker.hold = null;
    await cho();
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
    await cho(1200);
    await bam(S.library);
    await cho(1200);
    await chup('6-thu-vien');
    await bam('Tự nhiên và Xã hội 3');
    await cho(1200);
    await chup('7-doc-sach');
    await bam(S.back);
    await cho(1200);
    await bam(S.back);
    await cho(1200);
    await bam(S.settings);
    await cho(1200);
    await chup('8-cai-dat');
    await bam(S.advanced);
    await cho(1200);
    await chup('10-nguoi-ho-tro');
  });
}

// Chụp lại ảnh giao diện trong docs/anh-giao-dien, không cần điện thoại hay máy ảo.
// Chạy từ thư mục frontend:  flutter test tool/chup_anh_giao_dien.dart
// ignore_for_file: invalid_use_of_visible_for_testing_member
// Hình camera là trang sách vẽ sẵn; phông và biểu tượng là phông thật của app.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tnp_vision/api/demo_api.dart';
import 'package:tnp_vision/api/models.dart';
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
    c.translate(s.width / 2, s.height * .372);
    c.rotate(-0.025);
    c.scale(.7);
    final trang = Rect.fromCenter(center: Offset.zero, width: s.width * .95, height: s.height * .605);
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

/// Camera giả: trang sách mẫu, hơi đung đưa như đang cầm máy trên tay (chỉ khi quay video).
class _Camera extends FakeCapture {
  _Camera(this.anh) : super(streams: true);
  final Uint8List anh;
  final lac = ValueNotifier(0.0);

  @override
  Widget preview() => ValueListenableBuilder(
    valueListenable: lac,
    builder: (_, t, child) => Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..translateByDouble(5 * math.sin(t * 1.3), 6 * math.sin(t * 0.9 + 1), 0, 1)
        ..rotateZ(0.007 * math.sin(t * 0.7))
        ..scaleByDouble(1.05, 1.05, 1, 1),
      child: child,
    ),
    child: Image.memory(anh, fit: BoxFit.cover, gaplessPlayback: true),
  );

  @override
  Future<Uint8List?> takePicture() async => anh;
}

/// Trả lời mẫu viết sẵn cho đúng trang vẽ ở trên (không phải kết quả của mô hình).
class _ApiMau extends DemoApi {
  _ApiMau() : super(delay: const Duration(milliseconds: 3400));

  @override
  Future<ApiResult<DescribeResult>> describe(Uint8List image, {String pageType = 'auto'}) async {
    await Future<void>.delayed(delay);
    return const ApiOk(
      DescribeResult(
        imageId: 'mau',
        description:
            'Trang có một đoạn văn ngắn và một hình vẽ cái cây. Đoạn văn nói cây xanh có rễ, thân và lá. '
            'Trong hình, rễ nằm dưới đất, thân ở giữa, lá ở trên cùng.',
        summary: 'Bài 12, Các bộ phận của cây. Trang có một hình vẽ cái cây.',
        pageType: 'mixed',
        unreadable: false,
        model: 'mau',
        promptVersion: 'mau',
        latencyMs: 3400,
        cached: false,
      ),
    );
  }
}

/// Giọng đọc giả có nhịp: khoảng 14 chữ cái một giây, báo tiến độ từng từ như giọng đọc của Android.
class _GiongCoNhip extends FakeSpeaker {
  CaptionedSpeaker? phuDe;
  int _luot = 0;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
    final luot = ++_luot;
    await Future<void>.delayed(const Duration(milliseconds: 120));
    for (final m in RegExp(r'\S+').allMatches(text)) {
      if (luot != _luot) return;
      phuDe?.reached(text, m.end);
      final nghi = RegExp(r'[.,:!?]$').hasMatch(m[0]!) ? 190 : 0;
      await Future<void>.delayed(Duration(milliseconds: 70 * (m[0]!.length + 1) + nghi));
    }
  }

  @override
  Future<void> stop() async => _luot++;
}

/// Mọi thứ cần để dựng app trong test.
class _Bo {
  _Bo(this.tester, this.camera, this.stt, this.motion, this.controller, this.services, this.speaker);
  final WidgetTester tester;
  final _Camera camera;
  final FakeSpeechInput stt;
  final FakeMotion motion;
  final ReaderController controller;
  final AppServices services;
  final FakeSpeaker speaker;
  final khung = GlobalKey();

  /// Chỗ ngón tay đang chạm, để vẽ chấm tròn trong video.
  final ngon = ValueNotifier<Offset?>(null);

  Future<void> mo({bool intro = false}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 114, bottom: 36);
    tester.view.viewPadding = const FakeViewPadding(top: 114, bottom: 36);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: khung,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              TnpVisionApp(services: services, voiceReady: true, intro: intro),
              const Positioned(top: 0, left: 0, right: 0, height: 38, child: IgnorePointer(child: _ThanhTrangThai())),
              Positioned.fill(
                child: IgnorePointer(
                  child: ValueListenableBuilder(
                    valueListenable: ngon,
                    builder: (_, o, _) => CustomPaint(painter: _ChamTron(o)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<ui.Image> anh(double tiLe) =>
      (khung.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: tiLe);
}

/// Giờ và pin ở mép trên: trên điện thoại thật là của Android vẽ, không phải của app.
class _ThanhTrangThai extends StatelessWidget {
  const _ThanhTrangThai();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(34, 13, 30, 0),
    child: DefaultTextStyle(
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: 15,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: Colors.white,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('9:41'),
          Spacer(),
          Icon(CupertinoIcons.wifi, size: 18, color: Colors.white),
          SizedBox(width: 6),
          Icon(CupertinoIcons.battery_full, size: 24, color: Colors.white),
        ],
      ),
    ),
  );
}

class _ChamTron extends CustomPainter {
  const _ChamTron(this.o);
  final Offset? o;

  @override
  void paint(Canvas canvas, Size size) {
    final p = o;
    if (p == null) return;
    canvas
      ..drawCircle(p, 25, Paint()..color = const Color(0x8CFFFFFF))
      ..drawCircle(
        p,
        25,
        Paint()
          ..color = const Color(0x66000000)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
  }

  @override
  bool shouldRepaint(_ChamTron old) => old.o != o;
}

Future<_Bo> _dung(WidgetTester tester, FakeSpeaker speaker) async {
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
    _TrangSach().paint(Canvas(r)..scale(3), const Size(360, 780));
    final hinh = await r.endRecording().toImage(1080, 2340);
    anh = (await hinh.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  });

  SharedPreferences.setMockInitialValues({'tutorial_done': true, 'demo_mode': true});
  final settings = await SettingsStore.load();
  final phuDe = CaptionedSpeaker(speaker);
  if (speaker is _GiongCoNhip) speaker.phuDe = phuDe;
  final am = FakeEarcons();
  final api = _ApiMau();
  final controller = ReaderController(api: () => api, speaker: phuDe, earcons: am);
  final stt = FakeSpeechInput();
  final motion = FakeMotion();
  final camera = _Camera(anh);
  final services = AppServices(
    controller: controller,
    settings: settings,
    speaker: phuDe,
    capture: camera,
    bridge: FakeBridge(),
    earcons: am,
    haptics: Haptics(),
    speechInput: stt,
    motion: motion,
  );
  return _Bo(tester, camera, stt, motion, controller, services, speaker);
}

void main() {
  final quay = Platform.environment['QUAY_VIDEO'];

  testWidgets('chụp ảnh giao diện', skip: quay != null, (tester) async {
    debugDisableShadows = false; // bóng đổ thật, như trên máy
    final speaker = FakeSpeaker();
    final b = await _dung(tester, speaker);
    await b.mo();

    Future<void> cho([int ms = 600]) async {
      // Ảnh (Image.memory), nền và tệp sách giải mã ngoài đồng hồ giả của test
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      for (var i = 0; i < 12; i++) {
        await tester.pump(Duration(milliseconds: ms ~/ 12));
      }
    }

    Future<void> chup(String ten) async {
      await cho();
      await tester.runAsync(() async {
        final h = await b.anh(2);
        final d = await h.toByteData(format: ui.ImageByteFormat.png);
        File('docs/anh-giao-dien/$ten.png').writeAsBytesSync(d!.buffer.asUint8List());
      });
    }

    Future<void> bam(String nhan) async {
      final f = find.bySemanticsLabel(nhan).first;
      await tester.tap(f, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(f, warnIfMissed: false);
      await cho();
    }

    await b.controller.announce(S.greeting);
    b.motion.flat();
    await cho(200);
    b.camera.emit(pageFrame());
    b.camera.emit(pageFrame());
    await chup('1-man-hinh-chinh');
    await tester.tap(find.bySemanticsLabel(S.ask));
    await chup('2-cham-mot-lan');
    await tester.pump(const Duration(seconds: 1));
    await bam(S.captureLabel);
    await chup('3-dang-doc-trang');
    await cho(3600);
    speaker.hold = Completer<void>();
    await bam(S.detail);
    b.services.speaker.reached(b.controller.pageSentences.first, 'Trang có một đoạn văn'.length);
    await chup('4-ket-qua');
    speaker.hold?.complete();
    speaker.hold = null;
    await cho();
    await bam(S.ask);
    await chup('11-hoi-trong');
    final nghe = Completer<SttResult>();
    b.stt.gate = nghe;
    await bam(S.mic);
    b.stt.partialCtl.add(S.askSuggestions[1]);
    b.stt.levelCtl.add(0.8);
    await chup('9-dang-nghe');
    b.stt.gate = null;
    nghe.complete(SttText(S.askSuggestions[1]));
    await cho(1200);
    await chup('12-dang-hoi');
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
    debugDisableShadows = true;
  });

  // QUAY_VIDEO=ra.mp4 flutter test tool/chup_anh_giao_dien.dart   (cần ffmpeg; không có tiếng)
  testWidgets('quay video', skip: quay == null, timeout: const Timeout(Duration(minutes: 15)), (tester) async {
    debugDisableShadows = false;
    final b = await _dung(tester, _GiongCoNhip());
    await b.mo(intro: true);
    const fps = 30, tiLe = 2.0;
    final ff = (await tester.runAsync(
      () => Process.start('ffmpeg', [
        ...['-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', '720x1560', '-r', '$fps'],
        ...['-i', '-', '-c:v', 'libx264', '-crf', '16', '-preset', 'veryfast', '-pix_fmt', 'yuv420p', quay!],
      ]),
    ))!;
    var khungHinh = 0;

    /// Chạy app [ms] mili giây, ghi từng khung hình.
    Future<void> chay(int ms) async {
      for (var i = 0; i < ms * fps ~/ 1000; i++) {
        b.camera.lac.value = khungHinh / fps;
        await tester.pump(const Duration(microseconds: 1000000 ~/ fps));
        khungHinh++;
        await tester.runAsync(() async {
          final h = await b.anh(tiLe);
          final d = await h.toByteData();
          h.dispose();
          ff.stdin.add(d!.buffer.asUint8List());
          await ff.stdin.flush();
        });
      }
    }

    Future<void> cham(Finder f, {int giu = 130}) async {
      final o = tester.getCenter(f);
      b.ngon.value = o;
      final g = await tester.startGesture(o);
      await chay(giu);
      await g.up();
      b.ngon.value = null;
      await chay(100);
    }

    Future<void> chamHai(String nhan) async {
      final f = find.bySemanticsLabel(nhan).first;
      await cham(f);
      await cham(f);
    }

    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await chay(1100);
    unawaited(b.controller.announce(S.greeting));
    b.motion.flat();
    await chay(2600);
    b.camera.emit(pageFrame());
    b.camera.emit(pageFrame());
    await chay(3900);
    await cham(find.bySemanticsLabel(S.ask));
    await chay(1100);
    await cham(find.bySemanticsLabel(S.library));
    await chay(1200);
    await chamHai(S.captureLabel);
    await chay(8200);
    await chamHai(S.detail);
    await chay(10200);
    await chamHai(S.ask);
    await chay(1900);
    final nghe = Completer<SttResult>();
    b.stt.gate = nghe;
    await chamHai(S.mic);
    await chay(1500);
    var nghePhan = '';
    for (final w in S.askSuggestions[1].split(' ')) {
      nghePhan = nghePhan.isEmpty ? w : '$nghePhan $w';
      b.stt.partialCtl.add(nghePhan);
      for (final l in const [0.5, 0.95, 0.7, 0.35]) {
        b.stt.levelCtl.add(l);
        await chay(100);
      }
    }
    b.stt.levelCtl.add(0);
    await chay(700);
    nghe.complete(SttText(S.askSuggestions[1]));
    await chay(11600);
    await chamHai(S.back);
    await chay(1100);
    await chamHai(S.library);
    await chay(2400);
    await chamHai('Tự nhiên và Xã hội 3');
    await chay(9800);
    await chamHai(S.nextPage);
    await chay(3000);
    await chamHai(S.back);
    await chay(900);
    await chamHai(S.back);
    await chay(900);
    await chamHai(S.settings);
    await chay(1700);
    await chamHai('${S.speechRate}: Bình thường');
    await chay(1800);
    await chamHai(S.back);
    await chay(1800);
    final loi = await tester.runAsync(() async {
      await ff.stdin.close();
      final t = await ff.stderr.transform(utf8.decoder).join();
      return await ff.exitCode == 0 ? null : t;
    });
    expect(loi, isNull);
    await b.controller.stopSpeaking();
    await tester.pump(const Duration(seconds: 2));
    debugDisableShadows = true;
  });
}

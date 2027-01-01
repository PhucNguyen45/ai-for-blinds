// Kiểm tra giao diện theo yêu cầu UI-xx (docs/YEU_CAU_GIAO_DIEN.md) và checklist trợ năng:
// nhãn TalkBack, vùng chạm, tương phản (bộ kiểm tra có sẵn của Flutter), cách thao tác
// "chạm để nghe, chạm hai lần để dùng", và không tràn chữ khi phóng chữ hoặc màn hình nhỏ.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tnp_vision/app_services.dart';
import 'package:tnp_vision/library/library_data.dart';
import 'package:tnp_vision/main.dart';
import 'package:tnp_vision/reader/framing_guide.dart';
import 'package:tnp_vision/reader/reader_controller.dart';
import 'package:tnp_vision/services/capture_source.dart';
import 'package:tnp_vision/services/earcons.dart';
import 'package:tnp_vision/services/settings_store.dart';
import 'package:tnp_vision/services/speech.dart';
import 'package:tnp_vision/services/speech_input.dart';
import 'package:tnp_vision/strings.dart';
import 'package:tnp_vision/ui/ask_screen.dart';
import 'package:tnp_vision/ui/effects.dart';
import 'package:tnp_vision/ui/theme.dart';
import 'package:tnp_vision/ui/widgets.dart';

import 'fakes.dart';

void main() {
  late FakeApi api;
  late FakeSpeaker speaker;
  late FakeCapture capture;
  late FakeBridge bridge;
  late FakeEarcons earcons;
  late SettingsStore settings;
  late ReaderController controller;
  late FakeSpeechInput stt;
  late FakeMotion motion;
  late CaptionedSpeaker captioned;

  Future<void> pumpApp(
    WidgetTester tester, {
    bool voiceReady = true,
    bool sttOk = true,
    Size size = const Size(1080, 2340),
    double ratio = 3,
    LibrarySource library = const FakeLibrary(),
    bool streams = false,
    bool framingGuide = true,
  }) async {
    SharedPreferences.setMockInitialValues({'tutorial_done': true, 'framing_guide': framingGuide});
    settings = await SettingsStore.load();
    api = FakeApi();
    speaker = FakeSpeaker();
    capture = FakeCapture(streams: streams);
    motion = FakeMotion();
    bridge = FakeBridge();
    earcons = FakeEarcons();
    stt = FakeSpeechInput(ok: sttOk);
    captioned = CaptionedSpeaker(speaker);
    controller = ReaderController(api: () => api, speaker: captioned, earcons: earcons);
    final services = AppServices(
      controller: controller,
      settings: settings,
      speaker: captioned,
      capture: capture,
      bridge: bridge,
      earcons: earcons,
      haptics: Haptics(),
      library: library,
      speechInput: stt,
      motion: motion,
    );
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = ratio;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(TnpVisionApp(services: services, voiceReady: voiceReady));
    await tester.pump();
  }

  /// Hai lần chạm liền (TestGesture mặc định cùng mốc thời gian, nên luôn trong khoảng chạm hai lần).
  Future<void> doubleTap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(f);
    await tester.pump();
  }

  Finder label(String l) => find.bySemanticsLabel(l);
  Finder inReading(Finder f) => find.descendant(of: find.byType(ReadingText), matching: f);

  Future<void> captureOnce(WidgetTester tester) async {
    await doubleTap(tester, label(S.captureLabel));
    await tester.pumpAndSettle();
  }

  Future<void> checkGuidelines(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }

  group('màn hình chính', () {
    testWidgets('UI-20: vùng chụp, 3 nút mép dưới, 2 nút góc trên đều có nhãn TalkBack', (tester) async {
      await pumpApp(tester);
      for (final l in [S.captureLabel, S.repeat, S.ask, S.library, S.settings, S.helpLabel]) {
        expect(label(l), findsOneWidget, reason: l);
      }
    });

    testWidgets('UI-21, UI-22: đạt chuẩn vùng chạm, nhãn và tương phản', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);
      await checkGuidelines(tester);
      handle.dispose();
    });

    testWidgets('UI-21: mọi nút cao ít nhất 80, vùng chụp chiếm phần lớn màn hình', (tester) async {
      await pumpApp(tester);
      for (final l in [S.repeat, S.ask, S.library, S.settings, S.helpLabel]) {
        expect(tester.getSize(label(l)).height, greaterThanOrEqualTo(80), reason: l);
      }
      final stage = tester.getSize(label(S.captureLabel));
      expect(stage.height, greaterThan(780 * 0.4), reason: 'vùng chụp phải là vùng lớn nhất');
    });

    testWidgets('ba nút mép dưới nằm sát đáy, theo thứ tự Đọc lại, Hỏi, Thư viện', (tester) async {
      await pumpApp(tester);
      final r = tester.getRect(label(S.repeat)), a = tester.getRect(label(S.ask)), l = tester.getRect(label(S.library));
      expect(r.left < a.left && a.left < l.left, isTrue);
      expect(780 - r.bottom, lessThan(40));
      expect(tester.getRect(label(S.settings)).left, lessThan(tester.getRect(label(S.helpLabel)).left));
    });
  });

  group('màu và chuyển động', () {
    test('UI-22: chữ và nền đạt tương phản 7:1', () {
      double ratio(Color a, Color b) {
        final x = a.computeLuminance(), y = b.computeLuminance();
        return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
      }

      for (final c in [AppTheme.guide, AppTheme.danger, AppTheme.paper]) {
        expect(ratio(AppTheme.ink, c), greaterThan(7), reason: '$c');
      }
      for (final nen in [AppTheme.ink, AppTheme.surface, AppTheme.surfaceHigh]) {
        expect(ratio(AppTheme.paper, nen), greaterThan(7));
        expect(ratio(AppTheme.mute, nen), greaterThan(7));
      }
    });

    test('UI-22: nền lấy màu từ trang sách vẫn đủ tối để chữ đạt 7:1', () {
      for (var h = 0.0; h < 360; h += 15) {
        final nen = deepen(HSVColor.fromAHSV(1, h, 0.82, 1).toColor()).computeLuminance();
        for (final chu in [AppTheme.paper, AppTheme.soft, AppTheme.guide]) {
          expect((chu.computeLuminance() + 0.05) / (nen + 0.05), greaterThan(7), reason: 'sắc $h, chữ $chu');
        }
      }
      // Kính mờ trên trang giấy trắng tinh: lớp phủ đen 74%.
      final kinh = Color.alphaBlend(const Color(0xBD000000), Colors.white).computeLuminance();
      expect((AppTheme.soft.computeLuminance() + 0.05) / (kinh + 0.05), greaterThan(7));
      expect((AppTheme.paper.computeLuminance() + 0.05) / (kinh + 0.05), greaterThan(7));
    });

    test('sắc chính của ảnh: bỏ qua mặt bàn gỗ, trang đen trắng thì dùng màu mặc định', () {
      Uint8List anh(List<Color> mau) => Uint8List.fromList([
        for (final c in mau) ...[(c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round(), 255],
      ]);
      const go = Color(0xFF9A6B45), la = Color(0xFF3C8F4A);
      expect(dominantHue(anh([...List.filled(80, go), ...List.filled(20, la)])), closeTo(135, 15));
      expect(dominantHue(anh([...List.filled(50, Colors.white), ...List.filled(50, Colors.black)])), 228);
    });

    testWidgets('màn mở đầu không chặn chạm và tự biến mất', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: LaunchEye()));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(EyeMark), findsOneWidget);
      expect(find.byType(LaunchEye).hitTestable(), findsNothing);
      await tester.pumpAndSettle();
      expect(find.byType(EyeMark), findsNothing);
    });

    testWidgets('máy tắt hiệu ứng chuyển động: con mắt đứng yên', (tester) async {
      Widget mat({required bool tat}) => MediaQuery(
        data: MediaQueryData(disableAnimations: tat),
        child: const Center(child: VoiceEye(active: true, size: 60)),
      );
      await tester.pumpWidget(mat(tat: true));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(mat(tat: false));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.hasRunningAnimations, isTrue);
    });
  });

  group('chạm để nghe, chạm hai lần để dùng', () {
    testWidgets('chạm một lần vùng chụp: chỉ đọc tên, có tiếng tách, không chụp', (tester) async {
      await pumpApp(tester);
      await tester.tap(label(S.captureLabel));
      await tester.pumpAndSettle();
      expect(capture.pictures, 0);
      expect(speaker.spoken.last, S.captureSay);
      expect(earcons.played, contains(Earcon.focus));
    });

    testWidgets('UI-01: chạm hai lần vùng chụp: chụp, gửi, đọc và hiện kết quả trong vùng chụp', (tester) async {
      await pumpApp(tester);
      await captureOnce(tester);
      expect(capture.pictures, 1);
      expect(api.describeCalls, 1);
      expect(speaker.spoken.last, 'Trang có một lược đồ.');
      expect(label(S.resultLabel), findsOneWidget);
      expect(inReading(find.textContaining('lược đồ', findRichText: true)), findsOneWidget, reason: 'UI-24');
      expect(earcons.played, containsAllInOrder([Earcon.activate, Earcon.shutter, Earcon.done]));
    });

    testWidgets('hai lần chạm cách nhau quá nửa giây: không chụp', (tester) async {
      await pumpApp(tester);
      final c = tester.getCenter(label(S.captureLabel));
      final g = await tester.createGesture();
      await g.down(c, timeStamp: Duration.zero);
      await g.up(timeStamp: const Duration(milliseconds: 50));
      await tester.pump();
      await g.down(c, timeStamp: const Duration(milliseconds: 900));
      await g.up(timeStamp: const Duration(milliseconds: 950));
      await tester.pumpAndSettle();
      expect(capture.pictures, 0);
      expect(speaker.spoken.where((s) => s == S.captureSay).length, 2);
    });

    testWidgets('chạm Đọc lại rồi chạm Hỏi (khác nút): chỉ nghe tên hai nút', (tester) async {
      await pumpApp(tester);
      await tester.tap(label(S.repeat));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(label(S.ask));
      await tester.pumpAndSettle();
      expect(speaker.spoken, containsAllInOrder([S.repeatSay, S.askSay]));
      expect(find.text(S.askTitle), findsNothing);
    });

    testWidgets('rê ngón tay qua ba nút mép dưới: nghe lần lượt tên từng nút, không dùng nút nào', (tester) async {
      await pumpApp(tester);
      final g = await tester.startGesture(tester.getCenter(label(S.repeat)));
      await g.moveTo(tester.getCenter(label(S.ask)));
      await g.moveTo(tester.getCenter(label(S.library)));
      await g.up();
      await tester.pumpAndSettle();
      expect(speaker.spoken, containsAllInOrder([S.repeatSay, S.askSay, S.librarySay]));
      expect(capture.pictures, 0);
      expect(find.text(S.library), findsOneWidget, reason: 'vẫn ở màn hình chính');
    });

    testWidgets('UI-03: đang đọc kết quả mà chạm bất kỳ: dừng đọc, nghe tên chỗ vừa chạm', (tester) async {
      await pumpApp(tester);
      speaker.hold = Completer<void>(); // mọi câu nói bị giữ lại: giả lập mô tả dài đang đọc
      await doubleTap(tester, label(S.captureLabel));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(controller.status, ReaderStatus.speaking);
      await tester.tap(label(S.repeat));
      await tester.pump();
      expect(controller.status, ReaderStatus.idle);
      expect(speaker.spoken.last, S.repeatSay);
      speaker.hold?.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('chữ chạy theo giọng đọc: phần đã đọc màu vàng, phần sắp đọc màu trắng; các nút không xê dịch', (
      tester,
    ) async {
      await pumpApp(tester);
      await captureOnce(tester);
      final nut = tester.getRect(label(S.ask));
      speaker.hold = Completer<void>();
      await doubleTap(tester, label(S.repeat));
      await tester.pump(const Duration(milliseconds: 400));
      const cau = 'Trang có một lược đồ.';
      captioned.reached(cau, 'Trang có'.length);
      await tester.pump();
      final chu = tester.widget<Text>(inReading(find.text(cau))).textSpan! as TextSpan;
      expect((chu.children![0] as TextSpan).text, 'Trang có');
      expect(chu.children![0].style?.color, isNull, reason: 'màu vàng lấy từ kiểu chữ của câu đang đọc');
      expect(chu.children![1].style?.color, AppTheme.paper);
      captioned.reached('câu cũ', 3);
      expect(captioned.progress.value, 'Trang có'.length, reason: 'báo muộn của câu cũ thì bỏ qua');
      expect(tester.getRect(label(S.ask)), nut);
      speaker.hold?.complete();
      speaker.hold = null;
      await tester.pumpAndSettle();
    });

    test('phụ đề câu dài chạy theo giọng đọc', () {
      expect(captionWindow('Câu ngắn.', 0), 'Câu ngắn.');
      final dau = captionWindow(S.sttNetwork, 0), cuoi = captionWindow(S.sttNetwork, S.sttNetwork.length);
      expect(S.sttNetwork, startsWith(dau.replaceAll('…', '')));
      expect(S.sttNetwork, endsWith(cuoi));
      expect(dau, isNot(cuoi));
    });

    testWidgets('trang có tóm tắt: đọc tóm tắt, nút trái thành "Nghe chi tiết", nghe xong trở lại "Đọc lại"', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);
      api.next = FakeApi.ok(
        summary: 'Trang có một lược đồ.',
        description: 'Lược đồ có ba vùng. Vùng một ở phía bắc. Vùng hai ở giữa. Vùng ba ở phía nam, giáp biển.',
      );
      await captureOnce(tester);
      expect(speaker.spoken.last, 'Trang có một lược đồ.');
      expect(inReading(find.textContaining('Trang có một lược đồ.', findRichText: true)), findsOneWidget);
      expect(label(S.detail), findsOneWidget);
      expect(label(S.repeat), findsNothing);
      await checkGuidelines(tester);
      final r = tester.getRect(label(S.detail)), a = tester.getRect(label(S.ask));
      expect(r.left < a.left, isTrue, reason: 'cùng chỗ nút Đọc lại');

      await doubleTap(tester, label(S.detail));
      await tester.pumpAndSettle();
      expect(speaker.spoken.last, 'Vùng ba ở phía nam, giáp biển.');
      expect(inReading(find.textContaining('Vùng một ở phía bắc.', findRichText: true)), findsOneWidget);
      expect(label(S.repeat), findsOneWidget);
      expect(label(S.detail), findsNothing);
      handle.dispose();
    });

    testWidgets('kết quả: chạm hai lần vùng kết quả thì về camera', (tester) async {
      await pumpApp(tester);
      await captureOnce(tester);
      await doubleTap(tester, label(S.resultLabel));
      await tester.pumpAndSettle();
      expect(label(S.captureLabel), findsOneWidget);
      expect(speaker.spoken.last, S.cameraReady);
    });

    testWidgets('UI-16: TalkBack bật thì app nhường: chạm (TalkBack chạm hai lần) là dùng, app không tự đọc tên', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        accessibleNavigation: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await pumpApp(tester);
      await tester.tap(label(S.captureLabel));
      await tester.pumpAndSettle();
      expect(capture.pictures, 1);
      expect(speaker.spoken, isNot(contains(S.captureSay)));
      expect(earcons.played, isNot(contains(Earcon.focus)));
    });
  });

  group('chụp và lỗi', () {
    testWidgets('bấm nút âm lượng: chụp ngay, không cần chạm hai lần', (tester) async {
      await pumpApp(tester);
      bridge.keys.add('down');
      await tester.pumpAndSettle();
      expect(capture.pictures, 1);
      expect(api.describeCalls, 1);
    });

    testWidgets('camera bị từ chối quyền: báo bằng giọng nói, hiện thẻ lỗi, không gửi gì', (tester) async {
      await pumpApp(tester);
      capture.cameraState = CameraState.denied;
      await tester.pump();
      await doubleTap(tester, label(S.captureLabel));
      await tester.pumpAndSettle();
      expect(api.describeCalls, 0);
      expect(speaker.spoken.last, S.cameraDenied);
      expect(label(S.stateError), findsOneWidget);
    });

    testWidgets('UI-34: thiếu giọng tiếng Việt: hiện cảnh báo và nút mở cài đặt giọng đọc', (tester) async {
      await pumpApp(tester, voiceReady: false);
      expect(find.text(S.voiceMissingShown), findsOneWidget);
      await doubleTap(tester, label(S.openTtsSettings).first);
      await tester.pump();
      expect(bridge.ttsSettingsOpened, 1);
    });

    testWidgets('Đọc lại khi chưa chụp: âm lỗi và nhắc chụp trước', (tester) async {
      await pumpApp(tester);
      await doubleTap(tester, label(S.repeat));
      await tester.pumpAndSettle();
      expect(speaker.spoken.last, S.nothingToRepeat);
      expect(earcons.played.last, Earcon.error);
    });
  });

  group('Hỏi', () {
    testWidgets('chưa chụp thì chưa mở màn hình Hỏi', (tester) async {
      await pumpApp(tester);
      await doubleTap(tester, label(S.ask));
      await tester.pumpAndSettle();
      expect(speaker.spoken.last, S.askNeedPage);
      expect(find.text(S.askTitle), findsNothing);
    });

    Future<void> moHoi(WidgetTester tester) async {
      await captureOnce(tester);
      await doubleTap(tester, label(S.ask));
      await tester.pumpAndSettle();
    }

    testWidgets('UI-43: nói câu hỏi bằng giọng: gửi chữ nghe được + image_id, đọc câu trả lời; đạt chuẩn trợ năng', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);
      await moHoi(tester);
      expect(find.text(S.askTitle), findsOneWidget);
      expect(speaker.spoken.last, S.askOpen);
      expect(label(S.askSuggestions[0]), findsNothing, reason: 'có nhận giọng nói thì không hiện câu gợi ý');
      await checkGuidelines(tester);

      await doubleTap(tester, label(S.mic));
      await tester.pumpAndSettle();
      expect(stt.listens, 1);
      expect(speaker.spoken, contains(S.sttPrompt), reason: 'mời nói trước khi mở micro');
      expect(api.lastQuestion, FakeSpeechInput.macDinh);
      expect(api.lastAskImageId, 'b9b1d4985e464bbb');
      expect(
        speaker.spoken.sublist(speaker.spoken.length - 2),
        ['Trả lời.', S.askFollowUp],
        reason: 'câu trả lời đầu: nhắc cách hỏi tiếp ngay tại màn hình này',
      );
      expect(inReading(find.textContaining('Trả lời.', findRichText: true)), findsOneWidget);
      expect(find.text(FakeSpeechInput.macDinh), findsOneWidget, reason: 'câu hỏi hiện thành bong bóng');

      // Nút âm lượng cũng bật nghe; lượt hỏi sau gửi kèm lịch sử
      stt.results.add(const SttText('Còn gì nữa không?'));
      bridge.keys.add('down');
      await tester.pumpAndSettle();
      expect(stt.listens, 2);
      expect(api.lastQuestion, 'Còn gì nữa không?');
      expect(api.lastHistory.single.question, FakeSpeechInput.macDinh, reason: 'gửi kèm lượt hỏi trước');
      expect(speaker.spoken.last, 'Trả lời.', reason: 'chỉ nhắc cách hỏi tiếp ở câu trả lời đầu');
      expect(speaker.spoken.where((t) => t == S.askFollowUp), hasLength(1));

      await doubleTap(tester, label(S.back));
      await tester.pumpAndSettle();
      expect(find.text(S.askTitle), findsNothing);
      expect(speaker.spoken.last, S.homeSay);
      handle.dispose();
    });

    testWidgets('không nghe rõ: báo bằng giọng nói, không gửi câu hỏi; thử lại ngay được', (tester) async {
      await pumpApp(tester);
      await moHoi(tester);
      stt.results.add(const SttFail('7', S.sttNoMatch));
      await doubleTap(tester, label(S.mic));
      await tester.pumpAndSettle();
      expect(api.lastQuestion, isNull);
      expect(speaker.spoken.last, S.sttNoMatch);
      expect(earcons.played.last, Earcon.error);

      // Thử lại bằng nút âm lượng như câu báo hướng dẫn, vẫn ở màn hình Hỏi
      bridge.keys.add('down');
      await tester.pumpAndSettle();
      expect(stt.listens, 2);
      expect(api.lastQuestion, FakeSpeechInput.macDinh);
      expect(find.text(S.askTitle), findsOneWidget);
    });

    testWidgets('đang nghe mà chạm bất kỳ: dừng nghe, app không đọc tên nút (để không lọt vào micro)', (tester) async {
      await pumpApp(tester);
      await moHoi(tester);
      stt.gate = Completer<SttResult>();
      await doubleTap(tester, label(S.mic));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(S.listeningShown), findsWidgets);
      final noiTruoc = speaker.spoken.length;
      await tester.tap(label(S.back));
      await tester.pumpAndSettle();
      expect(stt.stops, 1);
      expect(speaker.spoken.sublist(noiTruoc), isNot(contains(S.backSay)));
      expect(api.lastQuestion, FakeSpeechInput.macDinh, reason: 'dừng sớm vẫn lấy phần đã nghe');
    });

    testWidgets('dịch vụ nhận giọng không trả lời (mạng yếu): tự dừng, rồi huỷ và báo lỗi mạng, không treo', (
      tester,
    ) async {
      await pumpApp(tester);
      await moHoi(tester);
      stt.gate = Completer<SttResult>();
      await settings.setSttOnDevice(false); // chỉ dịch vụ của Google mới chờ mạng
      stt.stopsComplete = false; // giả lập: dừng thu nhưng không bao giờ có kết quả
      await doubleTap(tester, label(S.mic));
      await tester.pump(AskScreen.nghiToiDa + const Duration(seconds: 1));
      expect(stt.stops, 1, reason: 'quá thời gian nghe thì tự dừng thu âm');
      await tester.pump(AskScreen.choKetQua);
      await tester.pumpAndSettle();
      expect(stt.cancels, 1);
      expect(speaker.spoken.last, S.sttNetwork);
      expect(find.text(S.listeningShown), findsNothing, reason: 'không còn kẹt ở Đang nghe');
      expect(api.lastQuestion, isNull);
    });

    testWidgets('bấm nút âm lượng nhiều lần liền: chỉ mở micro một lần, chạm lúc mời nói thì không đọc tên nút', (
      tester,
    ) async {
      await pumpApp(tester);
      await moHoi(tester);
      stt.gate = Completer<SttResult>();
      speaker.hold = Completer<void>(); // app còn đang nói "Mời bạn nói."
      bridge.keys.add('down');
      await tester.pump();
      bridge.keys.add('down');
      await tester.pump();
      await tester.tap(label(S.back));
      await tester.pump();
      expect(stt.listens, 0);
      expect(speaker.spoken.last, S.sttPrompt);
      speaker.hold!.complete();
      speaker.hold = null;
      await tester.pump(const Duration(milliseconds: 100));
      expect(stt.listens, 1);
      await stt.cancel();
      await tester.pumpAndSettle();
    });

    testWidgets('lần đầu dùng micro: báo trước rồi mới xin quyền; từ chối thì hướng dẫn, cho phép thì mời nói', (
      tester,
    ) async {
      await pumpApp(tester);
      await moHoi(tester);
      stt.permissionAnswer = false;
      bridge.keys.add('down');
      await tester.pumpAndSettle();
      expect(speaker.spoken.sublist(speaker.spoken.length - 2), [S.sttAskPermission, S.sttPermission]);
      expect(stt.listens, 0);
      stt.permissionAnswer = true;
      bridge.keys.add('down');
      await tester.pumpAndSettle();
      expect(speaker.spoken, containsAllInOrder([S.sttAskPermission, S.sttPrompt]));
      expect(stt.listens, 1);
    });

    testWidgets('lệnh nói: đọc chậm lại, đọc lại, quay lại làm ngay, không gửi máy chủ; ậm ừ thì mời nói lại', (
      tester,
    ) async {
      await pumpApp(tester);
      await moHoi(tester);
      Future<void> noi(String cau) async {
        stt.results.add(SttText(cau));
        bridge.keys.add('down');
        await tester.pumpAndSettle();
      }

      await noi('Đọc chậm lại nhé.');
      expect(settings.ratePreset.name, 'Chậm');
      expect(speaker.rate, 0.35);
      await noi('Đọc chậm lại.');
      expect(speaker.spoken.last, S.rateSlowest);
      await noi('Ừ.');
      expect(speaker.spoken.last, S.sttNoMatch);
      await noi('Đọc lại.');
      expect(speaker.spoken.last, 'Trang có một lược đồ.', reason: 'chưa hỏi câu nào thì đọc lại mô tả trang');
      expect(api.lastQuestion, isNull);
      await noi('Quay lại.');
      expect(find.text(S.askTitle), findsNothing);
    });

    testWidgets('tắt màn hình lúc đang nghe: nhả micro', (tester) async {
      await pumpApp(tester);
      await moHoi(tester);
      stt.gate = Completer<SttResult>();
      bridge.keys.add('down');
      await tester.pump(const Duration(milliseconds: 100));
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(stt.cancels, 1);
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
    });

    testWidgets('máy không nhận được giọng nói: hiện ba câu gợi ý, hỏi bằng câu gợi ý', (tester) async {
      await pumpApp(tester, sttOk: false);
      await moHoi(tester);
      expect(speaker.spoken.last, S.askOpenNoStt);
      expect(label(S.mic), findsNothing);
      await doubleTap(tester, label(S.askSuggestions[1]));
      await tester.pumpAndSettle();
      expect(api.lastQuestion, S.askSuggestions[1]);
      expect(speaker.spoken.last, 'Trả lời.');
    });
  });

  group('căn chỉnh khi ngắm', () {
    testWidgets('app tạm dừng khi đang ở màn hình Hỏi (hộp thoại xin quyền): quay về vẫn ngắm lại được', (
      tester,
    ) async {
      await pumpApp(tester, streams: true);
      await doubleTap(tester, label(S.settings));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await doubleTap(tester, label(S.back));
      await tester.pumpAndSettle();
      expect(capture.sampling, isTrue);
    });

    testWidgets('đang chờ và đang đọc thì giữ màn hình sáng, xong thì thôi', (tester) async {
      await pumpApp(tester);
      await captureOnce(tester);
      expect(bridge.awake, [true, false]);
    });

    Future<void> frames(WidgetTester tester, LumaFrame Function() f, {int n = 2}) async {
      for (var i = 0; i < n; i++) {
        capture.emit(f());
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.pumpAndSettle();
    }

    testWidgets('tối quá: nhắc bật đèn; đủ sáng, nét, máy nằm ngang: âm báo sẵn sàng, không nói', (tester) async {
      await pumpApp(tester, streams: true);
      expect(capture.sampling, isTrue, reason: 'đang ngắm thì lấy mẫu khung xem trước');
      await frames(tester, darkFrame);
      expect(speaker.spoken.last, S.framingDark);
      await frames(tester, darkFrame);
      expect(speaker.spoken.where((t) => t == S.framingDark), hasLength(1), reason: 'không nhắc lặp ngay');

      motion.flat();
      await tester.pump();
      final noiTruoc = speaker.spoken.length;
      await frames(tester, pageFrame);
      expect(earcons.played.last, Earcon.ready);
      expect(speaker.spoken.length, noiTruoc, reason: 'sẵn sàng thì chỉ phát âm báo');
      expect(capture.pictures, 0, reason: 'không tự chụp');
    });

    testWidgets('máy nghiêng lưng chừng: nhắc đặt song song mặt bàn', (tester) async {
      await pumpApp(tester, streams: true);
      motion.leaning();
      await tester.pump();
      await frames(tester, pageFrame);
      expect(speaker.spoken.last, S.framingTilted);
    });

    testWidgets('máy cầm dựng đứng để chụp cảnh: không nhắc mặt bàn, báo sẵn sàng', (tester) async {
      await pumpApp(tester, streams: true);
      motion.upright();
      await tester.pump();
      await frames(tester, pageFrame);
      expect(speaker.spoken, isNot(contains(S.framingTilted)));
      expect(find.text(S.stateReady), findsOneWidget);
    });

    testWidgets('chụp khi chưa sẵn sàng vẫn chụp; xem kết quả thì ngừng ngắm, về camera thì ngắm lại', (tester) async {
      await pumpApp(tester, streams: true);
      await frames(tester, darkFrame);
      await captureOnce(tester);
      expect(capture.pictures, 1);
      expect(capture.sampling, isFalse);
      final noiTruoc = speaker.spoken.length;
      capture.emit(darkFrame());
      await tester.pumpAndSettle();
      expect(speaker.spoken.sublist(noiTruoc), isNot(contains(S.framingDark)));

      await doubleTap(tester, label(S.resultLabel));
      await tester.pumpAndSettle();
      expect(capture.sampling, isTrue);
    });

    testWidgets('mở màn hình khác thì tắt hẳn', (tester) async {
      await pumpApp(tester, streams: true);
      await doubleTap(tester, label(S.library));
      await tester.pumpAndSettle();
      expect(capture.sampling, isFalse);
    });

    testWidgets('TalkBack bật: không chen giọng, chỉ âm báo sẵn sàng', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        accessibleNavigation: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await pumpApp(tester, streams: true);
      await frames(tester, darkFrame);
      expect(speaker.spoken, isNot(contains(S.framingDark)));
      motion.flat();
      await tester.pump();
      await frames(tester, pageFrame);
      expect(earcons.played.last, Earcon.ready);
    });

    testWidgets('tắt trong Cài đặt: không lấy mẫu, không nhắc; bật lại được', (tester) async {
      await pumpApp(tester, streams: true, framingGuide: false);
      expect(capture.sampling, isFalse);
      await doubleTap(tester, label(S.settings));
      await tester.pumpAndSettle();
      await doubleTap(tester, label('${S.framingGuide}: ${S.off}'));
      await tester.pumpAndSettle();
      expect(settings.framingGuide, isTrue);
      expect(speaker.spoken.last, '${S.framingGuide}: ${S.on}.');
      await doubleTap(tester, label(S.back));
      await tester.pumpAndSettle();
      expect(capture.sampling, isTrue);
    });
  });

  group('Thư viện', () {
    testWidgets('nhiều sách trên màn hình nhỏ: chia nhóm, "Xem thêm sách" đi hết rồi vòng lại, không tràn', (
      tester,
    ) async {
      await pumpApp(tester, library: const NhieuSach(9), size: const Size(720, 1280), ratio: 2);
      await doubleTap(tester, label(S.library));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final thay = <String>{};
      for (var i = 0; i < 9; i++) {
        for (var n = 1; n <= 9; n++) {
          if (label('Sách $n').evaluate().isNotEmpty) thay.add('Sách $n');
        }
        await doubleTap(tester, label(S.moreBooks));
        await tester.pumpAndSettle();
      }
      expect(thay, hasLength(9));
    });

    testWidgets('mở sách, đọc trang đầu, sang trang sau, quay lại; đạt chuẩn trợ năng', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);
      await doubleTap(tester, label(S.library));
      await tester.pumpAndSettle();
      expect(find.text(S.sampleBadge), findsOneWidget, reason: 'phải ghi rõ là bản mẫu');
      expect(find.text('Sách A'), findsAtLeastNWidgets(1)); // tên bên cạnh bìa, và tên trên bìa
      await checkGuidelines(tester);

      await doubleTap(tester, label('Sách A'));
      await tester.pumpAndSettle();
      expect(
        speaker.spoken,
        containsAllInOrder(['Sách A. Trang 1. Trang một.', 'Nội dung trang một.', 'Câu thứ hai.']),
      );
      await checkGuidelines(tester);

      await doubleTap(tester, label(S.nextPage));
      await tester.pumpAndSettle();
      expect(speaker.spoken, containsAllInOrder(['Trang 2. Trang hai.', 'Nội dung trang hai.']));
      await doubleTap(tester, label(S.nextPage));
      await tester.pumpAndSettle();
      expect(speaker.spoken.last, S.lastPage);

      await doubleTap(tester, label(S.back));
      await tester.pumpAndSettle();
      expect(find.text('Sách B'), findsAtLeastNWidgets(1));
      await doubleTap(tester, label(S.back));
      await tester.pumpAndSettle();
      expect(label(S.captureLabel), findsOneWidget);
      handle.dispose();
    });

    testWidgets('sách tải từ máy chủ: ghi "Máy chủ", lời giới thiệu nói rõ nguồn', (tester) async {
      await pumpApp(tester, library: const FakeLibrary(LibraryOrigin.server));
      await doubleTap(tester, label(S.library));
      await tester.pumpAndSettle();
      expect(find.text(S.badgeServer), findsOneWidget);
      expect(find.text(S.sampleBadge), findsNothing);
      expect(speaker.spoken, contains('${S.libraryCount(2)} ${S.originServer} ${S.backAtBottom}'));
    });

    testWidgets('mất mạng, nghe bản đã lưu: ghi "Đã lưu"', (tester) async {
      await pumpApp(tester, library: const FakeLibrary(LibraryOrigin.cache));
      await doubleTap(tester, label(S.library));
      await tester.pumpAndSettle();
      expect(find.text(S.badgeCache), findsOneWidget);
      expect(speaker.spoken, contains('${S.libraryCount(2)} ${S.originCache} ${S.backAtBottom}'));
    });
  });

  group('Cài đặt', () {
    testWidgets('đổi tốc độ đọc, tắt âm báo; đạt chuẩn trợ năng', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);
      await doubleTap(tester, label(S.settings));
      await tester.pumpAndSettle();
      expect(speaker.spoken.last, S.settingsOpen);
      await checkGuidelines(tester);

      await doubleTap(tester, label('${S.speechRate}: Bình thường'));
      await tester.pumpAndSettle();
      expect(settings.speechRate, 0.65);
      expect(speaker.rate, 0.65);
      expect(speaker.spoken.last, startsWith('${S.speechRate}: Nhanh.'));

      await doubleTap(tester, label('${S.sound}: ${S.on}'));
      await tester.pumpAndSettle();
      expect(settings.soundOn, isFalse);
      expect(label('${S.sound}: ${S.off}'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('UI-06: "Đọc ảnh có sẵn" về màn hình chính và đọc ảnh đã chọn', (tester) async {
      await pumpApp(tester);
      await doubleTap(tester, label(S.settings));
      await tester.pumpAndSettle();
      await doubleTap(tester, find.bySemanticsLabel(RegExp('^${S.pickImage}')));
      await tester.pumpAndSettle();
      expect(api.describeCalls, 1);
      expect(label(S.resultLabel), findsOneWidget);
    });

    testWidgets('UI-30: cài đặt cho người hỗ trợ có địa chỉ máy chủ; đạt chuẩn vùng chạm và tương phản', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);
      await doubleTap(tester, label(S.settings));
      await tester.pumpAndSettle();
      await doubleTap(tester, find.bySemanticsLabel(RegExp('^${S.advanced}')));
      await tester.pumpAndSettle();
      expect(find.text(S.serverUrl), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  });

  group('UI-23: không tràn chữ', () {
    Future<void> walkAllScreens(WidgetTester tester) async {
      await captureOnce(tester);
      await doubleTap(tester, label(S.ask));
      await tester.pumpAndSettle();
      await doubleTap(tester, label(S.mic));
      await tester.pumpAndSettle();
      await doubleTap(tester, label(S.back));
      await tester.pumpAndSettle();
      await doubleTap(tester, label(S.library));
      await tester.pumpAndSettle();
      await doubleTap(tester, label('Sách A'));
      await tester.pumpAndSettle();
      await doubleTap(tester, label(S.back));
      await tester.pumpAndSettle();
      await doubleTap(tester, label(S.back));
      await tester.pumpAndSettle();
      await doubleTap(tester, label(S.settings));
      await tester.pumpAndSettle();
      await doubleTap(tester, find.bySemanticsLabel(RegExp('^${S.advanced}')));
      await tester.pumpAndSettle();
    }

    testWidgets('phóng chữ hệ thống 200% trên mọi màn hình', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(tester);
      await walkAllScreens(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('màn hình nhỏ 360×640 trên mọi màn hình', (tester) async {
      await pumpApp(tester, size: const Size(720, 1280), ratio: 2);
      await walkAllScreens(tester);
      expect(tester.takeException(), isNull);
    });
  });
}

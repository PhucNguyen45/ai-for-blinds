import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tnp_vision/api/api_client.dart';
import 'package:tnp_vision/api/models.dart';
import 'package:tnp_vision/library/library_data.dart';
import 'package:tnp_vision/reader/framing_guide.dart';
import 'package:tnp_vision/reader/reader_controller.dart';
import 'package:tnp_vision/services/capture_source.dart';
import 'package:tnp_vision/services/earcons.dart';
import 'package:tnp_vision/services/motion_sensor.dart';
import 'package:tnp_vision/services/platform_bridge.dart';
import 'package:tnp_vision/services/speech.dart';
import 'package:tnp_vision/services/speech_input.dart';

class FakeSpeaker implements Speaker {
  final spoken = <String>[];
  int stops = 0;
  double rate = 0.5;

  /// Khi đặt, câu nói chỉ "xong" khi completer này hoàn thành (giả lập câu dài).
  Completer<void>? hold;

  @override
  Future<bool> init({required double rate}) async => true;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
    final h = hold;
    if (h != null) await h.future;
  }

  @override
  Future<void> speakEnglish(String text) => speak(text);

  @override
  Future<void> stop() async {
    stops++;
    final h = hold;
    hold = null;
    if (h != null && !h.isCompleted) h.complete();
  }

  @override
  Future<void> setRate(double r) async => rate = r;
}

class FakeEarcons implements EarconPlayer {
  final played = <Earcon>[];

  @override
  Future<void> play(Earcon earcon) async => played.add(earcon);
}

class FakeApi implements TnpVisionApi {
  FakeApi({ApiResult<DescribeResult>? next}) : next = next ?? ok();

  ApiResult<DescribeResult> next;
  int describeCalls = 0;
  String? lastPageType;

  /// Khi đặt, `describe` chờ tới khi completer hoàn thành (giả lập máy chủ chậm).
  Completer<void>? gate;

  static ApiResult<DescribeResult> ok({
    String description = 'Trang có một lược đồ.',
    bool unreadable = false,
    String summary = '',
  }) => ApiOk(
    DescribeResult(
      imageId: 'b9b1d4985e464bbb',
      description: description,
      pageType: 'map',
      unreadable: unreadable,
      summary: summary,
      model: 'mock',
      promptVersion: 'v1',
      latencyMs: 10,
      cached: false,
    ),
  );

  @override
  Future<ApiResult<DescribeResult>> describe(Uint8List image, {String pageType = 'auto'}) async {
    describeCalls++;
    lastPageType = pageType;
    final g = gate;
    if (g != null) await g.future;
    return next;
  }

  ApiResult<AskResult>? nextAsk;
  String? lastAskImageId;
  String? lastQuestion;
  List<AskTurn> lastHistory = const [];

  @override
  Future<ApiResult<AskResult>> ask(String imageId, String question, {List<AskTurn> history = const []}) async {
    lastAskImageId = imageId;
    lastQuestion = question;
    lastHistory = history;
    return nextAsk ?? ApiOk(AskResult(imageId: imageId, answer: 'Trả lời.', latencyMs: 1));
  }

  @override
  Future<ApiResult<HealthInfo>> health() async =>
      const ApiOk(HealthInfo(status: 'ok', vlmMode: 'mock', model: 'mock', sttMode: 'mock'));

  /// Thư viện trên máy chủ giả; null = máy chủ không trả lời.
  List<LibraryBookPages>? serverBooks;
  int libraryCalls = 0;

  @override
  Future<ApiResult<List<LibraryBookInfo>>> library() async {
    libraryCalls++;
    final books = serverBooks;
    if (books == null) return const ApiFail('NETWORK', 'mất mạng');
    return ApiOk([for (final b in books) LibraryBookInfo(book: b.book, title: b.title, pageCount: b.pages.length)]);
  }

  @override
  Future<ApiResult<LibraryBookPages>> bookPages(String book) async {
    final found = serverBooks?.where((b) => b.book == book).firstOrNull;
    return found == null ? const ApiFail('BOOK_NOT_FOUND', 'không có') : ApiOk(found);
  }
}

class FakeCapture implements CaptureSource {
  FakeCapture({CameraState initial = CameraState.ready, this.streams = false}) : _state = ValueNotifier(initial);

  final ValueNotifier<CameraState> _state;
  int pictures = 0;

  /// false (mặc định): như máy không stream được khung xem trước, hướng dẫn căn chỉnh tự tắt.
  bool streams;
  void Function(LumaFrame frame)? _onFrame;

  /// Đang lấy mẫu khung xem trước không.
  bool get sampling => _onFrame != null;

  /// Đưa một khung giả vào hướng dẫn căn chỉnh (nếu đang lấy mẫu).
  void emit(LumaFrame frame) => _onFrame?.call(frame);

  @override
  bool startFrameSampling(void Function(LumaFrame frame) onFrame, {Duration? interval}) {
    if (!streams || _state.value != CameraState.ready) return false;
    _onFrame = onFrame;
    return true;
  }

  @override
  Future<void> stopFrameSampling() async => _onFrame = null;

  @override
  ValueListenable<CameraState> get state => _state;

  set cameraState(CameraState s) => _state.value = s;

  @override
  Future<void> open() async {}

  @override
  Future<void> close() async {
    _onFrame = null;
  }

  @override
  Widget preview() => const ColoredBox(color: Colors.black);

  @override
  Future<Uint8List?> takePicture() async {
    pictures++;
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<Uint8List?> pickFromGallery() async => Uint8List.fromList([4, 5, 6]);
}

class FakeBridge extends PlatformBridge {
  final keys = StreamController<String>.broadcast();
  int ttsSettingsOpened = 0;

  @override
  Stream<String> get volumeKeys => keys.stream;

  @override
  Future<void> openTtsSettings() async => ttsSettingsOpened++;

  final awake = <bool>[];

  @override
  Future<void> keepAwake(bool on) async => awake.add(on);
}

class FakeLibrary implements LibrarySource {
  const FakeLibrary([this.origin = LibraryOrigin.sample]);
  final LibraryOrigin origin;

  @override
  Future<LibraryData> load() async => LibraryData(const [
    Book(
      id: 'a',
      title: 'Sách A',
      subtitle: 'Lớp 3 · 2 trang mẫu',
      color: 'lib',
      pages: [
        BookPage(number: 1, title: 'Trang một', text: 'Nội dung trang một. Câu thứ hai.'),
        BookPage(number: 2, title: 'Trang hai', text: 'Nội dung trang hai.'),
      ],
    ),
    Book(
      id: 'b',
      title: 'Sách B',
      subtitle: 'Lớp 4 · 1 trang mẫu',
      color: 'ask',
      pages: [BookPage(number: 9, title: 'Trang chín', text: 'Nội dung trang chín.')],
    ),
  ], origin);
}

class NhieuSach implements LibrarySource {
  const NhieuSach(this.so);
  final int so;

  @override
  Future<LibraryData> load() async => LibraryData([
    for (var i = 1; i <= so; i++)
      Book(
        id: '$i',
        title: 'Sách $i',
        subtitle: '1 trang',
        color: 'lib',
        pages: const [BookPage(number: 1, title: 'Một', text: 'Nội dung.')],
      ),
  ], LibraryOrigin.server);
}

/// Nhận giọng nói giả: trả lần lượt [results]; hết thì trả câu mặc định.
class FakeSpeechInput implements SpeechInput {
  FakeSpeechInput({this.ok = true});

  bool ok;
  final results = <SttResult>[];
  int listens = 0;
  int stops = 0;
  int cancels = 0;
  final partialCtl = StreamController<String>.broadcast();
  final levelCtl = StreamController<double>.broadcast();

  @override
  Stream<double> get levels => levelCtl.stream;

  /// Khi đặt, listen() chờ tới khi stop()/cancel() (giả lập đang nghe).
  Completer<SttResult>? gate;

  /// false: stop() không đem lại kết quả (giả lập dịch vụ chờ mạng mãi).
  bool stopsComplete = true;

  static const macDinh = 'Hình vẽ có mấy phần?';

  SttResult _next() => results.isEmpty ? const SttText(macDinh) : results.removeAt(0);

  @override
  Future<bool> available() async => ok;

  /// Quyền micro: null là đã có sẵn, true/false là câu trả lời ở hộp thoại xin quyền.
  bool? permissionAnswer;

  @override
  Future<bool> ensurePermission({Future<void> Function()? beforeAsk}) async {
    final a = permissionAnswer;
    if (a == null) return true;
    await beforeAsk?.call();
    if (a) permissionAnswer = null;
    return a;
  }

  @override
  Future<SttResult> listen() async {
    listens++;
    final g = gate;
    if (g != null) return g.future;
    return _next();
  }

  @override
  Future<void> stop() async {
    stops++;
    if (!stopsComplete) return;
    final g = gate;
    gate = null;
    if (g != null && !g.isCompleted) g.complete(_next());
  }

  @override
  Future<void> cancel() async {
    cancels++;
    final g = gate;
    gate = null;
    if (g != null && !g.isCompleted) g.complete(const SttCancelled());
  }

  @override
  Stream<String> get partials => partialCtl.stream;
}

/// Nơi lưu thư viện trong bộ nhớ (thay SharedPreferences).
class MemoryLibraryCache implements LibraryCache {
  @override
  String? libraryCache;

  @override
  Future<void> setLibraryCache(String json) async => libraryCache = json;
}

/// Gia tốc kế giả: test đẩy mẫu vào [ctl].
class FakeMotion implements MotionSensor {
  final ctl = StreamController<AccelSample>.broadcast();

  /// Máy nằm ngang, màn hình hướng lên.
  void flat() => ctl.add(const AccelSample(0, 0, 9.81));

  /// Máy cầm dựng đứng.
  void upright() => ctl.add(const AccelSample(0, 9.81, 0));

  /// Máy nghiêng lưng chừng, khoảng 30 độ so với mặt bàn.
  void leaning() => ctl.add(const AccelSample(0, 4.9, 8.5));

  @override
  Stream<AccelSample> get accelerometer => ctl.stream;
}

/// Khung xem trước giả: trang sách sáng, có chữ (đủ nét).
LumaFrame pageFrame() => _lumaFrame((x, y) => (y ~/ 8).isEven && (x ~/ 8).isEven ? 40 : 200);

/// Khung xem trước giả: gần như đen.
LumaFrame darkFrame() => _lumaFrame((_, _) => 12);

LumaFrame _lumaFrame(int Function(int x, int y) pixel) {
  const w = 320, h = 240;
  final b = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      b[y * w + x] = pixel(x, y);
    }
  }
  return LumaFrame(bytes: b, width: w, height: h, rowStride: w);
}

/// Hint counter trong bộ nhớ.
class MemoryHints implements HintCounter {
  @override
  int askHintCount = 0;

  @override
  Future<void> setAskHintCount(int v) async => askHintCount = v;
}

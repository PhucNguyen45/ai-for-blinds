import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../app_services.dart';
import '../reader/reader_controller.dart';
import '../reader/voice_commands.dart';
import '../services/earcons.dart';
import '../services/settings_store.dart';
import '../services/speech_input.dart';
import '../strings.dart';
import 'effects.dart';
import 'explore.dart';
import 'theme.dart';
import 'widgets.dart';

/// Hỏi tiếp về trang vừa chụp BẰNG GIỌNG NÓI (học theo "Ask more" của Be My AI).
///
/// - Bấm nút âm lượng, hoặc chạm hai lần nút "Nói câu hỏi" (ngay trên Quay lại), rồi nói.
/// - Nhận giọng nói tiếng Việt ngay trên máy hoặc của Google (services/speech_input.dart).
/// - Câu ngắn như "đọc lại", "đọc chậm lại", "quay lại" là lệnh, làm ngay trên máy (reader/voice_commands.dart).
/// - Đang nghe mà chạm bất kỳ đâu: dừng nghe (app không đọc tên nút lúc này để giọng app không lọt vào micro).
/// - Máy không có dịch vụ nhận giọng nói: hiện ba câu hỏi gợi ý thay cho nút nói.
/// Câu hỏi gửi lên `/v1/ask` kèm lịch sử hỏi đáp, hoặc trả lời mẫu khi bật chế độ demo.
class AskScreen extends StatefulWidget {
  const AskScreen({super.key, required this.services});
  final AppServices services;

  /// Nghe tối đa bao lâu thì tự dừng thu âm (một câu hỏi thường dưới 10 giây).
  static const nghiToiDa = Duration(seconds: 12);

  /// Sau khi dừng thu, chờ kết quả thêm bao lâu thì bỏ (mạng yếu).
  static const choKetQua = Duration(seconds: 8);

  /// Lời mời nói dài tối đa bấy nhiêu: giọng đọc bị kẹt thì vẫn mở micro.
  static const choLoiMoi = Duration(seconds: 4);

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> with WidgetsBindingObserver implements ExploreFeedback {
  final _scope = GlobalKey<ExploreScopeState>();

  /// null: đang kiểm tra máy có nhận giọng nói không.
  bool? _sttOk;
  bool _listening = false;

  /// Đang mời nói, chưa mở micro: bấm thêm thì bỏ qua, chạm nút thì không đọc tên nút.
  bool _starting = false;
  String _partial = '';
  StreamSubscription<String>? _partialSub;
  StreamSubscription<String>? _volumeSub;
  StreamSubscription<double>? _levelSub;

  /// Độ to của giọng người dùng, cho quả cầu phồng lên theo.
  final ValueNotifier<double> _level = ValueNotifier(0);

  AppServices get _s => widget.services;
  ReaderController get _c => _s.controller;
  SpeechInput get _stt => _s.speechInput;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  Future<void> _init() async {
    final ok = await _stt.available();
    if (!mounted) return;
    setState(() => _sttOk = ok);
    if (ok) {
      _partialSub = _stt.partials.listen((t) {
        if (_listening && mounted) setState(() => _partial = t);
      });
      _levelSub = _stt.levels.listen((v) => _level.value = v);
      _volumeSub = _s.bridge.volumeKeys.listen((_) => _toggle());
    }
    await _c.announce(ok ? S.askOpen : S.askOpenNoStt);
  }

  /// Rời app (tắt màn hình, có cuộc gọi) lúc đang nghe: nhả micro ngay.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _listening) unawaited(_stt.cancel());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_partialSub?.cancel());
    unawaited(_volumeSub?.cancel()); // không await: lời gọi sang Android
    unawaited(_levelSub?.cancel());
    if (_listening) unawaited(_stt.cancel());
    _level.dispose();
    super.dispose();
  }

  // Phản hồi chạm của màn hình này: đang nghe thì chạm = dừng nghe, không nói gì.
  @override
  void onFocus(String spoken) {
    if (_listening) {
      _scope.currentState?.clearFocus();
      unawaited(_stt.stop());
      return;
    }
    if (_starting) return _scope.currentState?.clearFocus();
    _s.onFocus(spoken);
  }

  @override
  void onActivate() {
    if (!_listening && !_starting) _s.onActivate();
  }

  Future<void> _toggle() async {
    if (_listening) return _stt.stop();
    if (_starting) return;
    if (_c.busy) return _c.announce(S.working);
    _scope.currentState?.clearFocus();
    _starting = true;
    try {
      if (!await _stt.ensurePermission(beforeAsk: () => _c.announce(S.sttAskPermission))) {
        if (mounted) await _c.warn(S.sttPermission);
        return;
      }
      // Nói xong lời mời rồi mới mở micro, để micro không thu giọng của app.
      if (mounted) await _c.announce(S.sttPrompt).timeout(AskScreen.choLoiMoi, onTimeout: _c.stopSpeaking);
    } finally {
      _starting = false;
    }
    if (!mounted) return;
    unawaited(_s.earcons.play(Earcon.activate));
    unawaited(_s.haptics.activate());
    setState(() {
      _listening = true;
      _partial = '';
    });
    // Chốt chặn: dịch vụ nhận giọng có thể chờ mạng mãi không trả lời (đã gặp trên máy ảo).
    // Sau [nghiToiDa] tự dừng thu âm (vẫn lấy phần đã nghe); thêm [choKetQua] nữa thì huỷ hẳn và báo lỗi mạng.
    var hetGio = false;
    final dung = Timer(AskScreen.nghiToiDa, () {
      if (_listening) unawaited(_stt.stop());
    });
    final huy = Timer(AskScreen.nghiToiDa + AskScreen.choKetQua, () {
      if (_listening) {
        hetGio = true;
        unawaited(_stt.cancel());
      }
    });
    final r = await _stt.listen();
    dung.cancel();
    huy.cancel();
    if (!mounted) return;
    _level.value = 0;
    setState(() => _listening = false);
    switch (r) {
      case SttText(:final text) when isFiller(text):
        await _c.warn(S.sttNoMatch);
      case SttText(:final text) when parseVoiceCommand(text) != VoiceCommand.none:
        await _run(parseVoiceCommand(text));
      case SttText(:final text):
        final heard = await _c.ask(text);
        // Câu trả lời đầu tiên của trang: nhắc cách hỏi tiếp ngay tại đây, không phải thoát ra.
        if (heard && mounted && _c.turns.length == 1) await _c.announce(S.askFollowUp);
      case SttFail(:final message):
        await _c.warn(message);
      case SttCancelled():
        if (hetGio) await _c.warn(_s.settings.sttOnDevice ? S.sttOther : S.sttNetwork);
    }
  }

  Future<void> _run(VoiceCommand cmd) async {
    switch (cmd) {
      case VoiceCommand.repeat:
        await (_c.turns.isEmpty ? _c.repeat() : _c.repeatAnswer());
      case VoiceCommand.slower:
        await _changeRate(-1);
      case VoiceCommand.faster:
        await _changeRate(1);
      case VoiceCommand.help:
        await _c.announce(S.cmdHelp);
      case VoiceCommand.stop:
        await _c.announce(S.cmdStopped);
      case VoiceCommand.back:
        await _back();
      case VoiceCommand.none:
        break;
    }
  }

  Future<void> _changeRate(int delta) async {
    final settings = _s.settings;
    final i = SettingsStore.ratePresets.indexOf(settings.ratePreset) + delta;
    if (i < 0) return _c.announce(S.rateSlowest);
    if (i >= SettingsStore.ratePresets.length) return _c.announce(S.rateFastest);
    final next = SettingsStore.ratePresets[i];
    await settings.setSpeechRate(next.value);
    await _s.speaker.setRate(next.value);
    await _c.announce('${S.speechRate}: ${next.name}. ${S.tryVoiceSentence}');
  }

  Future<void> _back() async {
    if (_listening) await _stt.cancel();
    await _c.stopSpeaking();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final noStt = _sttOk == false;
    return Scaffold(
      body: ExploreScope(
        key: _scope,
        feedback: this,
        child: ListenableBuilder(
          listenable: _c,
          builder: (context, _) => ChildScreen(
            background: AmbientBackground(image: _c.lastImage, alive: _listening || _c.status == ReaderStatus.speaking),
            overlay: EdgeGlow(active: _listening || _c.pendingQuestion != null),
            children: [
              ScreenHeader(
                title: S.askTitle,
                intro: noStt ? S.askOpenNoStt : S.askOpen,
                onIntro: () => _c.announce(noStt ? S.askOpenNoStt : S.askOpen),
                trailing: _c.lastImage == null ? null : PageThumb(bytes: _c.lastImage),
              ),
              Expanded(child: _answerTarget(noStt)),
              const SizedBox(height: 4),
              if (noStt) ...[
                for (final (i, q) in S.askSuggestions.indexed)
                  SizedBox(
                    height: AppTheme.minTouch,
                    child: RowButton(
                      title: q,
                      spoken: '$q. Chạm hai lần để hỏi.',
                      icon: CupertinoIcons.chat_bubble_fill,
                      iconColor: const Color(0xFF0A84FF),
                      first: i == 0,
                      last: i == S.askSuggestions.length - 1,
                      onActivate: () => unawaited(_c.ask(q)),
                    ),
                  ),
                const SizedBox(height: 8),
              ] else
                _micTile(),
              BackBar(onActivate: _back),
            ],
          ),
        ),
      ),
    );
  }

  /// Nút chính của màn hình: viên trắng, việc quan trọng nhất nên sáng nhất.
  Widget _micTile() {
    final on = _listening;
    return ExploreTarget(
      label: on ? S.micStop : S.mic,
      spoken: on ? S.micStopSay : S.micSay,
      hint: on ? null : 'Có thể bấm nút âm lượng.',
      onActivate: () => unawaited(_toggle()),
      builder: (context, focused) => FocusFrame(
        focused: focused,
        radius: 42,
        child: Container(
          height: 84,
          decoration: const ShapeDecoration(color: AppTheme.paper, shape: StadiumBorder()),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(on ? CupertinoIcons.stop_fill : CupertinoIcons.mic_fill, size: 30, color: AppTheme.ink),
                const SizedBox(width: 12),
                Text(
                  on ? 'Chạm để dừng' : S.mic,
                  style: const TextStyle(
                    fontSize: 22,
                    letterSpacing: -0.4,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _answerTarget(bool noStt) {
    final turns = _c.turns;
    final spoken = turns.isEmpty ? (noStt ? S.askEmptyNoStt : S.askEmpty) : S.answerSay;
    return ExploreTarget(
      label: S.answerLabel,
      spoken: spoken,
      sinks: false,
      onActivate: _c.repeatAnswer,
      builder: (context, focused) => FocusFrame(
        focused: focused,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
          child: _listening ? _listeningBody() : _answerBody(noStt),
        ),
      ),
    );
  }

  /// Quả cầu giọng nói và một dòng chữ ở giữa (đang nghe, hoặc chưa hỏi gì).
  Widget _centered({required bool active, required String text, required TextStyle style}) => LayoutBuilder(
    builder: (context, box) {
      final size = (box.maxHeight * (active ? 0.56 : 0.46)).clamp(96.0, active ? 290.0 : 220.0);
      return Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              VoiceOrb(active: active, size: size, level: _level),
              SizedBox(height: active ? 10 : 2),
              Text(text, textAlign: TextAlign.center, style: style),
            ],
          ),
        ),
      );
    },
  );

  Widget _listeningBody() => _centered(
    active: true,
    text: _partial.isEmpty ? S.listeningShown : _partial,
    style: AppTheme.largeTitle.copyWith(fontSize: 29, height: 1.28, fontWeight: FontWeight.w700),
  );

  Widget _answerBody(bool noStt) {
    final pending = _c.pendingQuestion;
    final failed = _c.status == ReaderStatus.error && _c.errorScope == ReaderController.answerId;
    final turns = _c.turns;
    final question = pending ?? (turns.isEmpty ? null : turns.last.question);

    if (question == null && !failed) {
      return _centered(
        active: false,
        text: noStt ? S.askEmptyShownNoStt : S.askEmptyShown,
        style: const TextStyle(fontSize: 20, height: 1.45, letterSpacing: -0.3, color: AppTheme.paper),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (question != null)
          Flexible(
            child: Align(
              alignment: Alignment.topRight,
              heightFactor: 1,
              child: Container(
                clipBehavior: Clip.antiAlias,
                margin: const EdgeInsets.only(left: 48, bottom: 20),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: ShapeDecoration(
                  color: const Color(0x29FFFFFF),
                  shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(24)),
                ),
                child: Text(
                  question,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 19, height: 1.35, letterSpacing: -0.3, color: AppTheme.paper),
                ),
              ),
            ),
          ),
        Expanded(
          flex: 2,
          child: pending != null
              ? Semantics(
                  label: S.stateAsking,
                  child: const SingleChildScrollView(child: ThinkingLines()),
                )
              : failed
              ? SingleChildScrollView(
                  child: Text(
                    _c.errorText,
                    style: const TextStyle(fontSize: 21, height: 1.45, letterSpacing: -0.3, color: AppTheme.danger),
                  ),
                )
              : ReadingText(
                  sentences: splitSentences(turns.last.answer),
                  progress: _s.progress,
                  active: _c.readingId == ReaderController.answerId ? _c.sentenceIndex : -1,
                ),
        ),
      ],
    );
  }
}

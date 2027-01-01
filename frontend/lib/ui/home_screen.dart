import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart' show CameraException;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../app_services.dart';
import '../reader/framing_guide.dart';
import '../reader/reader_controller.dart';
import '../services/capture_source.dart';
import '../services/earcons.dart';
import '../services/motion_sensor.dart';
import '../strings.dart';
import 'ask_screen.dart';
import 'effects.dart';
import 'explore.dart';
import 'library_screen.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

enum _Stage { camera, busy, result, error }

/// Màn hình chính. Mở app là vào thẳng đây, camera tràn cả màn hình.
///
/// Ba vùng cố định, không bao giờ đổi chỗ:
/// - góc trên: Cài đặt (trái), Trợ giúp (phải);
/// - giữa: vùng chụp; sau khi chụp, kết quả hiện ngay trong vùng này;
/// - mép dưới: Đọc lại, Hỏi, Thư viện.
///
/// Thao tác: chạm một lần nghe tên, chạm hai lần dùng, rê ngón để dò (xem `explore.dart`).
/// Nút âm lượng: đang đọc thì dừng, còn lại thì chụp ngay.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.services, this.voiceReady = true, this.intro = false});

  final AppServices services;
  final bool voiceReady;

  /// Hiện con mắt mở ra lúc vừa mở app.
  final bool intro;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver, TickerProviderStateMixin {
  StreamSubscription<String>? _volumeSub;

  /// Người dùng đã rời kết quả để chụp trang mới.
  bool _showCamera = false;

  /// Hướng dẫn căn chỉnh khi ngắm (xem `reader/framing_guide.dart`).
  final FramingGuide _guide = FramingGuide();
  final MotionTracker _motion = MotionTracker();
  StreamSubscription<AccelSample>? _motionSub;
  bool _guiding = false;
  bool _capturing = false;

  /// Đang bấm máy (chưa có ảnh): bấm thêm lần nữa thì bỏ qua.
  bool _shooting = false;
  bool _awake = false;
  bool _foreground = true;

  final _scope = GlobalKey<ExploreScopeState>();

  /// Máy đang ở tư thế nào khi ngắm, để đổi màu bốn góc và viên trạng thái. null: không đo được.
  /// Chỉ đổi khi hai khung liền nhau giống nhau, để không nhấp nháy.
  final ValueNotifier<FramingState?> _framing = ValueNotifier(null);
  FramingState? _lastFrame;

  /// Ảnh vừa chụp thu từ cả màn hình về ảnh nhỏ cạnh kết quả, như chụp màn hình trên iPhone.
  late final AnimationController _shrink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
    value: 1,
  );
  BuildContext? _thumb;
  _Stage _shownStage = _Stage.camera;

  late final AnimationController _flash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    value: 1,
  );

  AppServices get _s => widget.services;
  ReaderController get _c => _s.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _c.addListener(_syncGuide);
    _c.addListener(_syncAwake);
    _c.addListener(_syncShrink);
    _s.capture.state.addListener(_syncGuide);
    _s.settings.addListener(_syncGuide);
    _s.capture.open();
    _listenVolumeKeys();
    // Camera có thể đã mở sẵn (không đổi trạng thái): vẫn bật hướng dẫn sau khung hình đầu.
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncGuide());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.removeListener(_syncGuide);
    _c.removeListener(_syncAwake);
    _c.removeListener(_syncShrink);
    _s.capture.state.removeListener(_syncGuide);
    _s.settings.removeListener(_syncGuide);
    _stopGuide();
    _volumeSub?.cancel();
    _s.capture.close();
    _flash.dispose();
    _shrink.dispose();
    _framing.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Camera phải nhả khi app chạy nền, mở lại khi quay về (chỉ khi màn hình này đang hiện).
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _foreground = false;
      _syncGuide();
      _s.capture.close();
    } else if (state == AppLifecycleState.resumed) {
      // Ghi nhận cả khi đang ở màn hình con, nếu không thì lúc quay về hướng dẫn căn chỉnh không chạy nữa.
      _foreground = true;
      if (ModalRoute.of(context)?.isCurrent ?? true) _s.capture.open();
    }
  }

  // ------------------------------------------------ hướng dẫn căn chỉnh khi ngắm

  /// Chỉ chạy khi đang ngắm thật: bật trong Cài đặt, camera mở, màn hình chính ở trước, chưa chụp.
  /// Màn hình con mở thì camera đóng nên hướng dẫn tự dừng.
  void _syncGuide() {
    final want =
        mounted &&
        _foreground &&
        !_capturing &&
        _s.settings.framingGuide &&
        _stage == _Stage.camera &&
        _s.capture.state.value == CameraState.ready &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    if (want == _guiding) return;
    if (!want) return _stopGuide();
    // Camera giả, hoặc máy không stream được khung xem trước: tắt êm, không nhắc gì.
    if (!_s.capture.startFrameSampling(_onFrame, interval: FramingThresholds.sampleInterval)) return;
    _guiding = true;
    _motionSub = _s.motion.accelerometer.listen((a) => _motion.add(a.x, a.y, a.z), onError: (_) {});
  }

  void _stopGuide() {
    if (!_guiding) return;
    _guiding = false;
    _framing.value = _lastFrame = null;
    _guide.reset();
    _motion.reset();
    unawaited(_motionSub?.cancel());
    _motionSub = null;
    unawaited(_s.capture.stopFrameSampling());
  }

  void _onFrame(LumaFrame frame) {
    if (!_guiding || !mounted) return;
    final state = classifyFrame(frame.measure(), tiltDegrees: _motion.tiltDegrees, shaking: _motion.shaking);
    if (state == _lastFrame) _framing.value = state;
    _lastFrame = state;
    // Không nói chồng: app đang nói (tên nút, lời chào, kết quả) hoặc đang chụp/gửi thì hoãn.
    final canSpeak = !_capturing && _c.status == ReaderStatus.idle && !_s.caption.value.speaking;
    final cue = _guide.update(state, DateTime.now(), canSpeak: canSpeak);
    if (cue == null) return;
    if (cue == FramingState.ready) {
      unawaited(_s.earcons.play(Earcon.ready));
      unawaited(_s.haptics.ready());
    } else if (!MediaQuery.accessibleNavigationOf(context)) {
      // TalkBack đang bật: không chen giọng của app vào giọng TalkBack, chỉ còn âm báo sẵn sàng.
      unawaited(_c.announce(cue.prompt!));
    }
  }

  /// Đang chờ máy chủ hoặc đang đọc thì giữ màn hình sáng (kể cả ở màn hình con).
  void _syncAwake() {
    final want = _c.status == ReaderStatus.sending || _c.status == ReaderStatus.speaking;
    if (want == _awake) return;
    _awake = want;
    unawaited(_s.bridge.keepAwake(want));
  }

  /// Vừa có kết quả: cho ảnh bay về chỗ ảnh nhỏ.
  void _syncShrink() {
    if (!mounted) return;
    final before = _shownStage;
    _shownStage = _stage;
    if (before == _Stage.busy && _shownStage == _Stage.result && !MediaQuery.disableAnimationsOf(context)) {
      _shrink.forward(from: 0);
    }
  }

  void _listenVolumeKeys() {
    _volumeSub ??= _s.bridge.volumeKeys.listen((_) => _primary());
  }

  void _stopVolumeKeys() {
    // Không await: lệnh huỷ là một lời gọi sang Android, không cần chờ nó xong.
    final sub = _volumeSub;
    _volumeSub = null;
    unawaited(sub?.cancel());
  }

  _Stage get _stage {
    if (_c.busy && _c.pendingQuestion == null) return _Stage.busy;
    if (_showCamera) return _Stage.camera;
    if (_c.status == ReaderStatus.error && _c.errorScope == ReaderController.pageId) return _Stage.error;
    if (_c.last != null) return _Stage.result;
    return _Stage.camera;
  }

  // ---------------------------------------------------------------- hành động

  Future<void> _primary() async {
    _scope.currentState?.clearFocus();
    _s.haptics.capture();
    if (!await _c.primaryAction() || _shooting) return;
    // Chụp được cả khi khung chưa sẵn sàng: hướng dẫn chỉ nhắc, không chặn.
    _capturing = true;
    _syncGuide();
    try {
      await _captureAndDescribe();
    } finally {
      _capturing = false;
      _syncGuide();
    }
  }

  Future<void> _captureAndDescribe() async {
    switch (_s.capture.state.value) {
      case CameraState.denied:
        return _c.fail(S.cameraDenied);
      case CameraState.missing:
        return _c.fail(S.noCamera);
      case CameraState.loading:
        return _c.announce(S.cameraNotReady);
      case CameraState.failed:
        unawaited(_s.capture.open()); // app khác vừa nhả camera: mở lại để lần bấm sau chụp được
        return _c.announce(S.cameraNotReady);
      case CameraState.ready:
        break;
    }
    try {
      _shooting = true;
      final bytes = await _s.capture.takePicture().whenComplete(() => _shooting = false);
      if (bytes == null) return _c.announce(S.cameraNotReady);
      if (mounted && !MediaQuery.disableAnimationsOf(context)) _flash.forward(from: 0);
      await _describe(bytes);
    } on CameraException {
      await _c.fail(S.cameraNotReady);
    }
  }

  Future<void> _describe(Uint8List bytes) async {
    if (mounted) setState(() => _showCamera = false);
    _syncGuide();
    await _c.describe(bytes);
  }

  Future<void> _stageActivate() async {
    switch (_stage) {
      case _Stage.camera:
        await _primary();
      case _Stage.busy:
        await _c.announce(S.working);
      case _Stage.result:
      case _Stage.error:
        setState(() => _showCamera = true);
        _c.clearError();
        _syncGuide();
        await _c.announce(S.cameraReady);
    }
  }

  Future<void> _pickImage() async {
    if (_c.busy) return _c.announce(S.working);
    final bytes = await _s.capture.pickFromGallery();
    if (bytes == null) return _c.announce(S.pickCancelled);
    await _describe(bytes);
  }

  /// Mở màn hình con: dừng đọc, nhả camera và nút âm lượng (ở màn hình con nút âm lượng chỉnh âm lượng).
  Future<T?> _push<T>(Widget page) async {
    _scope.currentState?.clearFocus();
    await _c.stopSpeaking();
    _stopVolumeKeys();
    _stopGuide();
    await _s.capture.close();
    if (!mounted) return null;
    final result = await Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));
    if (!mounted) return result;
    await _s.capture.open();
    _listenVolumeKeys();
    _syncGuide();
    return result;
  }

  Future<void> _openAsk() async {
    final last = _c.last;
    if (last == null) return _c.warn(S.askNeedPage);
    if (!last.canAsk) return _c.warn(S.askCannot);
    await _push<void>(AskScreen(services: _s));
    if (mounted) await _c.announce(S.homeSay);
  }

  Future<void> _openLibrary() async {
    await _push<void>(LibraryScreen(services: _s));
    if (mounted) await _c.announce(S.homeSay);
  }

  Future<void> _openSettings() async {
    final r = await _push<String>(SettingsScreen(services: _s));
    if (!mounted) return;
    if (r == SettingsScreen.pickImage) {
      await _pickImage();
    } else {
      await _c.announce(S.homeSay);
    }
  }

  // ---------------------------------------------------------------- giao diện

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.ink,
      body: ExploreScope(
        key: _scope,
        feedback: _s,
        child: BackdropGroup(
          child: ListenableBuilder(
            listenable: _c,
            builder: (context, _) {
              final stage = _stage;
              return Stack(
                fit: StackFit.expand,
                children: [
                  _backdrop(stage),
                  if (stage == _Stage.camera || stage == _Stage.busy) const _TopScrim(),
                  if (stage == _Stage.busy) ScanSweep(active: stage == _Stage.busy),
                  EdgeGlow(active: stage == _Stage.busy),
                  IgnorePointer(
                    child: FadeTransition(
                      opacity: _flash.drive(Tween(begin: 0.85, end: 0.0)),
                      child: const ColoredBox(color: Colors.white),
                    ),
                  ),
                  _flyingPhoto(),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _topBar(stage),
                          if (!widget.voiceReady) _VoiceMissing(onOpen: _s.bridge.openTtsSettings),
                          Expanded(child: _stageTarget(stage)),
                          const SizedBox(height: 8),
                          _bottomBar(stage),
                        ],
                      ),
                    ),
                  ),
                  if (widget.intro) const LaunchEye(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  static bool _dark(_Stage stage) => stage == _Stage.result || stage == _Stage.error;

  Widget _bottomBar(_Stage stage) => GlassBar(
    onDark: _dark(stage),
    header: CaptionLine(
      caption: _s.caption,
      progress: _s.progress,
      // Lời đọc trang đã chạy chữ lớn ở giữa: chỗ này nhắc cách dừng thay vì lặp lại.
      instead: (c) =>
          c.speaking && stage == _Stage.result && _c.readingId == ReaderController.pageId && _c.sentenceIndex >= 0
          ? S.stopHint
          : null,
    ),
    children: [
      BarItem(
        // Trang vừa có tóm tắt: cùng chỗ, đổi thành "Nghe chi tiết" (bản đầy đủ).
        label: _c.hasDetail ? S.detail : S.repeat,
        spoken: _c.hasDetail ? S.detailSay : S.repeatSay,
        icon: _c.hasDetail ? CupertinoIcons.text_alignleft : CupertinoIcons.arrow_counterclockwise,
        highlight: _c.hasDetail,
        onActivate: _c.repeat,
      ),
      BarItem(label: S.ask, spoken: S.askSay, icon: CupertinoIcons.bubble_left_bubble_right_fill, onActivate: _openAsk),
      BarItem(label: S.library, spoken: S.librarySay, icon: CupertinoIcons.book_fill, onActivate: _openLibrary),
    ],
  );

  /// Ảnh bay về chỗ ảnh nhỏ. Hết bay thì không còn gì trên màn hình.
  Widget _flyingPhoto() => IgnorePointer(
    child: AnimatedBuilder(
      animation: _shrink,
      builder: (context, _) {
        final img = _c.lastImage;
        final screen = context.findRenderObject();
        final thumb = (_thumb?.mounted ?? false) ? _thumb!.findRenderObject() : null;
        if (!_shrink.isAnimating || img == null || screen is! RenderBox || !screen.hasSize) {
          return const SizedBox.shrink();
        }
        final full = Offset.zero & screen.size;
        final end = thumb is RenderBox && thumb.hasSize && thumb.attached
            ? thumb.localToGlobal(Offset.zero, ancestor: screen) & thumb.size
            : full;
        final k = Curves.easeInOutCubicEmphasized.transform(_shrink.value);
        final at = Rect.lerp(full, end, k)!;
        return CustomSingleChildLayout(
          delegate: _At(at),
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(44 + (PageThumb.radiusFor(end.width) - 44) * k),
            child: Image.memory(img, fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: 1080),
          ),
        );
      },
    ),
  );

  Widget _topBar(_Stage stage) => Stack(
    alignment: Alignment.center,
    children: [
      Row(
        children: [
          Expanded(
            child: CornerButton(
              label: S.settings,
              spoken: S.settingsSay,
              icon: CupertinoIcons.gear_alt_fill,
              alignment: Alignment.centerLeft,
              onDark: _dark(stage),
              onActivate: _openSettings,
            ),
          ),
          Expanded(
            child: CornerButton(
              label: S.helpLabel,
              spoken: S.helpSay,
              icon: CupertinoIcons.question,
              alignment: Alignment.centerRight,
              onDark: _dark(stage),
              onActivate: () => _c.readText(S.help, id: 'help'),
            ),
          ),
        ],
      ),
      IgnorePointer(
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 72),
            child: ListenableBuilder(
              listenable: Listenable.merge([_s.caption, _framing]),
              builder: (_, _) {
                final busy = stage == _Stage.busy, speaking = _s.caption.value.speaking;
                final framing = stage == _Stage.camera ? _framing.value : null;
                return StatusIsland(
                  text: busy
                      ? S.stateSending
                      : speaking
                      ? S.stateSpeaking
                      : switch (framing) {
                          FramingState.ready => S.stateReady,
                          FramingState.dark => S.stateDark,
                          FramingState.blurry => S.stateBlurry,
                          FramingState.tilted => S.stateTilted,
                          null => S.appName,
                        },
                  active: busy || speaking,
                  lit: busy || speaking || framing == FramingState.ready,
                );
              },
            ),
          ),
        ),
      ),
    ],
  );

  /// Nền: hình camera trực tiếp, hoặc ảnh vừa chụp khi đang chờ và khi xem kết quả.
  Widget _backdrop(_Stage stage) {
    final img = _c.lastImage;
    if (stage == _Stage.result || stage == _Stage.error) {
      return AmbientBackground(image: img, alive: _c.status == ReaderStatus.speaking);
    }
    if (img != null && stage != _Stage.camera) {
      return Image.memory(
        img,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: 1080,
        errorBuilder: (_, _, _) => const ColoredBox(color: AppTheme.ink),
      );
    }
    return ValueListenableBuilder<CameraState>(
      valueListenable: _s.capture.state,
      builder: (_, state, _) =>
          state == CameraState.ready ? _s.capture.preview() : const ColoredBox(color: AppTheme.ink),
    );
  }

  Widget _stageTarget(_Stage stage) {
    final (label, spoken, hint) = switch (stage) {
      _Stage.camera => (S.captureLabel, S.captureSay, 'Chụp trang sách. Có thể bấm nút âm lượng.'),
      _Stage.busy => (S.captureLabel, S.busySay, null),
      _Stage.result => (S.resultLabel, S.resultSay, 'Quay lại camera để chụp trang mới.'),
      _Stage.error => (S.stateError, S.errorSay, 'Quay lại camera.'),
    };
    final reduce = MediaQuery.disableAnimationsOf(context);
    return ExploreTarget(
      label: label,
      spoken: spoken,
      hint: hint,
      sinks: false,
      onActivate: _stageActivate,
      builder: (context, focused) => FocusFrame(
        focused: focused,
        radius: 28,
        child: AnimatedSwitcher(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 280),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: anim.drive(Tween(begin: const Offset(0, 0.04), end: Offset.zero)),
              child: child,
            ),
          ),
          child: KeyedSubtree(
            key: ValueKey(stage),
            child: switch (stage) {
              _Stage.camera || _Stage.busy => _cameraStage(busy: stage == _Stage.busy, focused: focused),
              _Stage.result => _resultCard(),
              _Stage.error => _errorCard(),
            },
          ),
        ),
      ),
    );
  }

  Widget _cameraStage({required bool busy, required bool focused}) {
    // Đang đọc trang: để nguyên ảnh vừa chụp, quầng sáng, vệt quét và viên trên cùng nói thay.
    if (busy) return const SizedBox.expand();
    return ValueListenableBuilder<FramingState?>(
      valueListenable: _framing,
      builder: (_, framing, _) {
        final ready = framing == FramingState.ready;
        return Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 16),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PageBrackets(ready: ready),
                    ValueListenableBuilder<CameraState>(
                      valueListenable: _s.capture.state,
                      builder: (_, state, _) => state == CameraState.ready
                          ? const SizedBox.shrink()
                          : Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 8),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 270),
                                    child: Text(
                                      switch (state) {
                                        CameraState.denied => S.cameraDenied,
                                        CameraState.missing => S.noCamera,
                                        CameraState.loading => S.cameraOpening,
                                        _ => S.cameraNotReady,
                                      },
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        height: 1.4,
                                        letterSpacing: -0.3,
                                        fontWeight: FontWeight.w500,
                                        color: AppTheme.paper,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
            ShutterRing(ready: ready, pressed: focused),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }

  Widget _hint(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: const TextStyle(fontSize: 16, letterSpacing: -0.2, fontWeight: FontWeight.w500, color: AppTheme.soft),
  );

  Widget _resultCard() {
    final last = _c.last!;
    final kind = S.kindName(last.pageType);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Builder(
                builder: (context) {
                  _thumb = context;
                  return PageThumb(bytes: _c.lastImage, size: 64);
                },
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      S.resultTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        height: 1.3,
                        letterSpacing: -0.4,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.paper,
                      ),
                    ),
                    if (kind != null)
                      Text(
                        kind,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, height: 1.35, letterSpacing: -0.2, color: AppTheme.soft),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Expanded(
            child: ReadingText(
              sentences: _c.pageSentences,
              fontSize: 29,
              progress: _s.progress,
              active: _c.readingId == ReaderController.pageId ? _c.sentenceIndex : -1,
            ),
          ),
          const SizedBox(height: 6),
          // Đang đọc thì nhường chỗ nhìn cho lời đọc.
          Opacity(opacity: _c.status == ReaderStatus.speaking ? 0 : 1, child: _hint(S.newPageHint)),
        ],
      ),
    );
  }

  Widget _errorCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(
            alignment: Alignment.centerLeft,
            child: Icon(CupertinoIcons.exclamationmark_triangle_fill, size: 44, color: AppTheme.danger),
          ),
          const SizedBox(height: 14),
          const Text(S.stateError, style: AppTheme.largeTitle),
          const SizedBox(height: 10),
          Expanded(
            child: SingleChildScrollView(
              child: Text(
                _c.errorText,
                style: const TextStyle(fontSize: 22, height: 1.45, letterSpacing: -0.3, color: AppTheme.paper),
              ),
            ),
          ),
          const SizedBox(height: 6),
          _hint(S.retryHint),
        ],
      ),
    );
  }
}

/// Đặt con đúng vào một khung cho trước.
class _At extends SingleChildLayoutDelegate {
  const _At(this.rect);
  final Rect rect;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints _) => BoxConstraints.tight(rect.size);

  @override
  Offset getPositionForChild(Size _, Size _) => rect.topLeft;

  @override
  bool shouldRelayout(_At old) => old.rect != rect;
}

/// Lớp tối mỏng ở mép trên để giờ, pin và hai nút góc luôn rõ trên hình camera.
class _TopScrim extends StatelessWidget {
  const _TopScrim();

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        height: 170,
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, 0.4, 1],
              colors: [Color(0xB3000000), Color(0x66000000), Color(0x00000000)],
            ),
          ),
        ),
      ),
    ),
  );
}

class _VoiceMissing extends StatelessWidget {
  const _VoiceMissing({required this.onOpen});
  final Future<void> Function() onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 8),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: const ShapeDecoration(
            color: AppTheme.surface,
            shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
          ),
          child: const Text(
            S.voiceMissingShown,
            style: TextStyle(fontSize: 17, height: 1.35, letterSpacing: -0.2, color: AppTheme.danger),
          ),
        ),
        SizedBox(
          height: AppTheme.minTouch,
          child: RowButton(
            title: S.openTtsSettings,
            spoken: S.openTtsSettings,
            icon: CupertinoIcons.speaker_2_fill,
            iconColor: const Color(0xFFD70015),
            first: false,
            onActivate: onOpen,
          ),
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoSwitch;
import 'package:flutter/material.dart';

import '../api/models.dart';
import '../app_services.dart';
import '../reader/reader_controller.dart';
import '../services/settings_store.dart';
import '../strings.dart';
import 'explore.dart';
import 'theme.dart';
import 'widgets.dart';

/// Cài đặt cho học sinh: sáu mục lớn, dùng bằng chạm nghe / chạm hai lần, không cần cuộn.
/// Mục nào đổi giá trị thì đọc ngay giá trị mới (tốc độ đọc thì nghe thử luôn ở tốc độ mới).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.services});
  final AppServices services;

  /// Kết quả trả về màn hình chính khi chọn "Đọc ảnh có sẵn".
  static const pickImage = 'pick';

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  SettingsStore get _s => widget.services.settings;
  ReaderController get _c => widget.services.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _c.announce(S.settingsOpen));
  }

  String _onOff(bool v) => v ? S.on : S.off;

  Future<void> _cycleRate() async {
    final next = _s.nextRatePreset;
    await _s.setSpeechRate(next.value);
    await widget.services.speaker.setRate(next.value);
    await _c.announce('${S.speechRate}: ${next.name}. ${S.tryVoiceSentence}');
  }

  Future<void> _toggleSound() async {
    await _s.setSoundOn(!_s.soundOn);
    await _c.announce('${S.sound}: ${_onOff(_s.soundOn)}.');
  }

  Future<void> _toggleVibrate() async {
    await _s.setVibrateOn(!_s.vibrateOn);
    await widget.services.haptics.activate();
    await _c.announce('${S.vibrate}: ${_onOff(_s.vibrateOn)}.');
  }

  Future<void> _toggleFramingGuide() async {
    await _s.setFramingGuide(!_s.framingGuide);
    await _c.announce('${S.framingGuide}: ${_onOff(_s.framingGuide)}.');
  }

  Future<void> _openAdvanced() async {
    await _c.stopSpeaking();
    if (!mounted) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => AdvancedSettingsScreen(services: widget.services)));
    if (mounted) await _c.announce(S.settingsOpen);
  }

  Future<void> _back([String? result]) async {
    await _c.stopSpeaking();
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ExploreScope(
        feedback: widget.services,
        child: ListenableBuilder(
          listenable: _s,
          builder: (context, _) => ChildScreen(
            children: [
              ScreenHeader(title: S.settings, intro: S.settingsOpen, onIntro: () => _c.announce(S.settingsOpen)),
              const SizedBox(height: 4),
              // Sáu hàng chia đều chiều cao, không cần cuộn (cuộn khó khi không nhìn). Xếp thành hai nhóm.
              Expanded(
                child: Column(
                  children: [
                    for (final r in _feedbackRows()) _row(r),
                    const SizedBox(height: 14),
                    for (final r in _moreRows()) _row(r),
                    const Spacer(flex: 1),
                  ],
                ),
              ),
              BackBar(onActivate: () => unawaited(_back())),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(Widget child) => Flexible(
    flex: 100,
    child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 88), child: child),
  );

  List<Widget> _feedbackRows() => [
    RowButton(
      title: S.speechRate,
      value: _s.ratePreset.name,
      spoken: '${S.speechRate}: ${_s.ratePreset.name}. ${S.changeHint}',
      icon: CupertinoIcons.speedometer,
      iconColor: const Color(0xFF0A84FF),
      last: false,
      onActivate: () => unawaited(_cycleRate()),
    ),
    RowButton(
      title: S.sound,
      isOn: _s.soundOn,
      spoken: '${S.sound}: ${_onOff(_s.soundOn)}. ${S.changeHint}',
      icon: CupertinoIcons.speaker_2_fill,
      iconColor: const Color(0xFFFF375F),
      first: false,
      last: false,
      onActivate: () => unawaited(_toggleSound()),
    ),
    RowButton(
      title: S.vibrate,
      isOn: _s.vibrateOn,
      spoken: '${S.vibrate}: ${_onOff(_s.vibrateOn)}. ${S.changeHint}',
      icon: CupertinoIcons.device_phone_portrait,
      iconColor: const Color(0xFFE8730C),
      first: false,
      last: false,
      onActivate: () => unawaited(_toggleVibrate()),
    ),
    RowButton(
      title: S.framingGuide,
      isOn: _s.framingGuide,
      spoken: '${S.framingGuide}: ${_onOff(_s.framingGuide)}. ${S.framingGuideSub}. ${S.changeHint}',
      icon: CupertinoIcons.viewfinder,
      iconColor: const Color(0xFF5E5CE6),
      first: false,
      onActivate: () => unawaited(_toggleFramingGuide()),
    ),
  ];

  List<Widget> _moreRows() => [
    RowButton(
      title: S.pickImage,
      subtitle: S.pickImageSub,
      spoken: '${S.pickImage}. ${S.pickImageSub}. ${S.openHint}',
      icon: CupertinoIcons.photo_fill_on_rectangle_fill,
      iconColor: const Color(0xFF1F9D4D),
      last: false,
      onActivate: () => unawaited(_back(SettingsScreen.pickImage)),
    ),
    RowButton(
      title: S.advanced,
      subtitle: S.advancedSub,
      spoken: '${S.advanced}. ${S.advancedSub}. ${S.openHint}',
      icon: CupertinoIcons.person_2_fill,
      first: false,
      onActivate: () => unawaited(_openAdvanced()),
    ),
  ];
}

/// Cài đặt cho người hỗ trợ (giáo viên, phụ huynh, nhóm thử nghiệm): biểu mẫu thường,
/// dùng bằng mắt hoặc với TalkBack. Riêng dải Quay lại vẫn chạm nghe / chạm hai lần như mọi màn hình.
class AdvancedSettingsScreen extends StatefulWidget {
  const AdvancedSettingsScreen({super.key, required this.services});
  final AppServices services;

  @override
  State<AdvancedSettingsScreen> createState() => _AdvancedSettingsScreenState();
}

class _AdvancedSettingsScreenState extends State<AdvancedSettingsScreen> {
  late final TextEditingController _url = TextEditingController(text: _s.serverUrl);
  late double _rate = _s.speechRate.clamp(0.3, 1.0);
  bool _checking = false;

  SettingsStore get _s => widget.services.settings;
  ReaderController get _c => widget.services.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _c.announce(S.advancedOpen));
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _saveUrl() async {
    if (_url.text.trim() != _s.serverUrl) await _s.setServerUrl(_url.text);
    _url.text = _s.serverUrl;
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    await _saveUrl();
    final result = await _s.api.health();
    if (!mounted) return;
    setState(() => _checking = false);
    final spoken = switch (result) {
      ApiOk(:final value) when value.isMock => '${S.serverOkPrefix} ${S.serverModeMock}',
      ApiOk(:final value) when value.aiModule => '${S.serverOkPrefix} ${S.serverAiModule}',
      ApiOk() => S.serverOkPrefix,
      ApiFail(:final message) => message,
    };
    await _c.announce(spoken);
  }

  Future<void> _rateChanged(double v) async {
    await _s.setSpeechRate(v);
    await widget.services.speaker.setRate(v);
    await _c.announce(S.tryVoiceSentence);
  }

  Future<void> _back() async {
    await _saveUrl();
    await _c.stopSpeaking();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ExploreScope(
        feedback: widget.services,
        child: ChildScreen(
          children: [
            ScreenHeader(title: S.advancedTitle, intro: S.advancedOpen, onIntro: () => _c.announce(S.advancedOpen)),
            Expanded(
              child: ListenableBuilder(
                listenable: _s,
                builder: (context, _) => ListView(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
                  children: [
                    _label(S.serverUrl),
                    TextField(
                      controller: _url,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      enabled: !_s.demoMode,
                      style: const TextStyle(fontSize: 20),
                      decoration: const InputDecoration(
                        helperText: S.serverUrlHint,
                        helperMaxLines: 3,
                        helperStyle: TextStyle(fontSize: 15, color: AppTheme.mute),
                      ),
                      onSubmitted: (_) => _saveUrl(),
                    ),
                    const SizedBox(height: 10),
                    _button(
                      _checking ? 'Đang kiểm tra…' : S.checkServer,
                      CupertinoIcons.wifi,
                      _checking ? null : _check,
                    ),
                    const SizedBox(height: 24),
                    _label('${S.speechRateFine}: ${(_rate * 100).round()}'),
                    Semantics(
                      label: S.speechRateFine,
                      child: Slider(
                        value: _rate,
                        min: 0.3,
                        max: 1.0,
                        divisions: 14,
                        label: '${(_rate * 100).round()}',
                        onChanged: (v) => setState(() => _rate = v),
                        onChangeEnd: _rateChanged,
                      ),
                    ),
                    _button(S.tryVoice, CupertinoIcons.speaker_2_fill, () => _c.announce(S.tryVoiceSentence)),
                    const SizedBox(height: 24),
                    _label(S.pageType),
                    DropdownButtonFormField<String>(
                      initialValue: _s.pageType,
                      isExpanded: true,
                      itemHeight: AppTheme.minTouch,
                      style: const TextStyle(fontFamily: AppTheme.font, fontSize: 20, color: AppTheme.paper),
                      dropdownColor: AppTheme.surfaceHigh,
                      borderRadius: BorderRadius.circular(20),
                      icon: const Icon(CupertinoIcons.chevron_down, size: 20, color: AppTheme.mute),
                      items: [
                        for (final e in S.pageTypes.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) async {
                        if (v == null) return;
                        await _s.setPageType(v);
                        await _c.announce('${S.pageType}: ${S.pageTypes[v]}. ${S.saved}');
                      },
                    ),
                    const SizedBox(height: 20),
                    _switch(
                      S.sttOnDevice,
                      S.sttOnDeviceHint,
                      _s.sttOnDevice,
                      first: true,
                      onChanged: (v) async {
                        await _s.setSttOnDevice(v);
                        await _c.announce('${S.sttOnDevice} ${v ? 'bật' : 'tắt'}.');
                      },
                    ),
                    _switch(
                      S.demoMode,
                      S.demoModeHint,
                      _s.demoMode,
                      first: false,
                      onChanged: (v) async {
                        await _s.setDemoMode(v);
                        await _c.announce('${S.demoMode} ${v ? 'bật' : 'tắt'}.');
                      },
                    ),
                    const SizedBox(height: 16),
                    _button(S.openTtsSettings, CupertinoIcons.waveform, widget.services.bridge.openTtsSettings),
                    const SizedBox(height: 10),
                    _button(
                      S.replayTutorial,
                      CupertinoIcons.question_circle,
                      () => _c.readText(S.tutorial, id: 'help'),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      '${S.appName} ${S.appVersion}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: AppTheme.mute),
                    ),
                  ],
                ),
              ),
            ),
            BackBar(onActivate: () => unawaited(_back())),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Text(text, style: const TextStyle(fontSize: 16, letterSpacing: -0.2, color: AppTheme.mute)),
  );

  /// Công tắc trong nhóm hai hàng; cả hàng bấm được.
  Widget _switch(String title, String hint, bool value, {required bool first, required ValueChanged<bool> onChanged}) {
    const r = Radius.circular(24);
    return MergeSemantics(
      child: Semantics(
        toggled: value,
        child: InkWell(
          onTap: () => onChanged(!value),
          child: Container(
            constraints: const BoxConstraints(minHeight: AppTheme.minTouch),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: ShapeDecoration(
              color: AppTheme.surface,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.vertical(top: first ? r : Radius.zero, bottom: first ? Radius.zero : r),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontSize: 19, letterSpacing: -0.3, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 3),
                      Text(hint, style: const TextStyle(fontSize: 15, height: 1.35, color: AppTheme.mute)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ExcludeSemantics(
                  child: IgnorePointer(
                    child: CupertinoSwitch(value: value, activeTrackColor: const Color(0xFF30D158), onChanged: (_) {}),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Nút thường (chạm là dùng): màn hình này dành cho người nhìn được hoặc dùng TalkBack.
  Widget _button(String label, IconData icon, VoidCallback? onPressed) => SizedBox(
    height: AppTheme.minTouch,
    child: FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 24),
      label: Text(label, style: const TextStyle(fontSize: 19, letterSpacing: -0.3, fontWeight: FontWeight.w500)),
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.surface,
        foregroundColor: AppTheme.paper,
        disabledBackgroundColor: AppTheme.surface,
        shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(24)),
      ),
    ),
  );
}

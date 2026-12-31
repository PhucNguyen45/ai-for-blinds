import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../reader/framing_guide.dart';

/// Kết quả mở camera.
enum CameraState { loading, ready, denied, missing, failed }

/// Nguồn ảnh của màn hình chính. Bản thật dùng camera trong app (chụp ngay,
/// không qua bước xác nhận của app camera hệ thống, vốn khó dùng khi không nhìn).
abstract class CaptureSource {
  ValueListenable<CameraState> get state;
  Future<void> open();
  Future<void> close();
  Widget preview();

  /// Chụp một ảnh. Trả về `null` nếu camera chưa sẵn sàng.
  Future<Uint8List?> takePicture();

  /// Chọn ảnh có sẵn trong máy. Trả về `null` nếu người dùng huỷ.
  Future<Uint8List?> pickFromGallery();

  /// Lấy mẫu thưa khung xem trước (mặt phẳng Y) cho hướng dẫn căn chỉnh, khoảng mỗi [interval] một khung.
  /// Trả về `false` nếu không làm được (camera chưa mở, máy không stream được, camera giả):
  /// khi đó hướng dẫn căn chỉnh tự tắt.
  bool startFrameSampling(void Function(LumaFrame frame) onFrame, {Duration interval});

  Future<void> stopFrameSampling();
}

class DeviceCaptureSource implements CaptureSource {
  /// 1920×1080: đủ nét cho chữ SGK, ảnh thường dưới 10 MB (giới hạn của máy chủ).
  static const resolution = ResolutionPreset.veryHigh;

  final ValueNotifier<CameraState> _state = ValueNotifier(CameraState.loading);
  CameraController? _controller;

  /// Màn hình còn cần camera không. Mở camera mất vài trăm ms và lần đầu còn chờ hộp thoại xin quyền;
  /// trong lúc đó app có thể đã đóng rồi mở lại (hộp thoại làm app tạm dừng).
  bool _wanted = false;
  Future<void>? _opening;

  @override
  ValueListenable<CameraState> get state => _state;

  /// Gọi nhiều lần liền cũng chỉ mở một camera.
  @override
  Future<void> open() {
    _wanted = true;
    if (_controller?.value.isInitialized ?? false) return Future.value();
    return _opening ??= _openCamera().whenComplete(() => _opening = null);
  }

  Future<void> _openCamera() async {
    _state.value = CameraState.loading;
    CameraController? controller;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        _state.value = CameraState.missing;
        return;
      }
      final back = cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cameras.first);
      controller = CameraController(
        back,
        resolution,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      try {
        await controller.setFlashMode(FlashMode.auto);
      } on CameraException {
        // Máy không có đèn flash: vẫn chụp được.
      }
      if (!_wanted) {
        await controller.dispose();
        return;
      }
      _controller = controller;
      _state.value = CameraState.ready;
    } on CameraException catch (e) {
      await controller?.dispose();
      _state.value = e.code.contains('Denied') ? CameraState.denied : CameraState.failed;
    }
  }

  @override
  Future<void> close() async {
    _wanted = false;
    await stopFrameSampling();
    final c = _controller;
    _controller = null;
    _state.value = CameraState.loading;
    await c?.dispose();
  }

  @override
  Widget preview() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return const ColoredBox(color: Colors.black);
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: c.value.previewSize?.height ?? 1080,
        height: c.value.previewSize?.width ?? 1920,
        child: CameraPreview(c),
      ),
    );
  }

  @override
  Future<Uint8List?> takePicture() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || c.value.isTakingPicture) return null;
    // Chụp thì ngừng lấy mẫu khung xem trước (màn hình chính bật lại khi quay về camera).
    await stopFrameSampling();
    final file = await c.takePicture();
    final bytes = await file.readAsBytes();
    // Không để ảnh đã chụp dồn lại trong bộ nhớ tạm của app.
    unawaited(File(file.path).delete().then<void>((_) {}, onError: (_) {}));
    return bytes;
  }

  @override
  Future<Uint8List?> pickFromGallery() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2400, imageQuality: 90);
    return file?.readAsBytes();
  }

  // ------------------------------------------------ lấy mẫu khung xem trước

  void Function(LumaFrame frame)? _onFrame;
  Duration _interval = FramingThresholds.sampleInterval;
  Timer? _sampleTimer;

  /// Mỗi lần lấy mẫu: mở image stream, nhận MỘT khung, đóng lại, hẹn lần sau.
  /// Không để stream chạy liên tục: mỗi khung 1080p chép sang Dart vài MB, nặng máy học sinh.
  @override
  bool startFrameSampling(
    void Function(LumaFrame frame) onFrame, {
    Duration interval = FramingThresholds.sampleInterval,
  }) {
    final c = _controller;
    if (c == null || !c.value.isInitialized || !c.supportsImageStreaming()) return false;
    _onFrame = onFrame;
    _interval = interval;
    _schedule(Duration.zero);
    return true;
  }

  void _schedule(Duration d) {
    _sampleTimer?.cancel();
    _sampleTimer = Timer(d, _sampleOnce);
  }

  Future<void> _sampleOnce() async {
    final c = _controller;
    if (_onFrame == null || c == null || !c.value.isInitialized) return;
    if (c.value.isTakingPicture || c.value.isStreamingImages) return _schedule(_interval);
    var got = false;
    try {
      await c.startImageStream((img) {
        if (got) return;
        got = true;
        final y = img.planes.isEmpty ? null : img.planes.first;
        final frame = y == null
            ? null
            : LumaFrame(bytes: y.bytes, width: img.width, height: img.height, rowStride: y.bytesPerRow);
        unawaited(_endSample(c, frame));
      });
    } on CameraException {
      _onFrame = null; // máy không stream được: tắt hướng dẫn, không thử lại
    }
  }

  Future<void> _endSample(CameraController c, LumaFrame? frame) async {
    try {
      if (c.value.isStreamingImages) await c.stopImageStream();
    } on CameraException {
      // đã dừng
    }
    final cb = _onFrame;
    if (cb == null || !identical(_controller, c)) return;
    if (frame != null) cb(frame);
    if (_onFrame != null) _schedule(_interval);
  }

  @override
  Future<void> stopFrameSampling() async {
    _onFrame = null;
    _sampleTimer?.cancel();
    _sampleTimer = null;
    final c = _controller;
    try {
      if (c != null && c.value.isInitialized && c.value.isStreamingImages) await c.stopImageStream();
    } on CameraException {
      // đã dừng
    }
  }
}

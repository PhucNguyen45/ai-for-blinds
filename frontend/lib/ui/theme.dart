import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Màu, chữ và chuyển cảnh của TNP Vision, theo ngôn ngữ thiết kế của iOS.
///
/// - Nền đen, bề mặt xám của iOS, chữ trắng; MỘT màu nhấn là vàng của logo, chỉ dùng cho thứ đang diễn ra
///   (đang nói, câu đang đọc, việc nên làm tiếp). Ảnh trang sách và bìa sách là nơi có màu.
/// - Bề mặt nổi là kính mờ viền sáng mảnh (`Glass`), góc bo liền kiểu iOS.
/// - Chữ trên nền đạt tương phản trên 7:1 (WCAG AAA).
/// - Phông Inter (đóng gói sẵn, chạy không cần mạng), gần với phông của iPhone, đủ dấu tiếng Việt.
class AppTheme {
  AppTheme._();

  static const font = 'Inter';
  static const display = 'InterDisplay';

  static const ink = Color(0xFF000000); // nền
  static const surface = Color(0xFF1C1C1E); // thẻ, nhóm cài đặt
  static const surfaceHigh = Color(0xFF2C2C2E); // ô nhập, bong bóng
  static const line = Color(0xFF38383A);
  static const paper = Color(0xFFFFFFFF); // chữ chính
  static const mute = Color(0xFFBDBDC4); // chữ phụ
  static const soft = Color(0xFFDADADF); // chữ phụ nằm trên kính hoặc trên nền có màu
  static const guide = Color(0xFFFFD60A); // màu nhấn duy nhất
  static const danger = Color(0xFFFF7A70);

  /// Dải màu của quầng sáng, chỉ dùng khi app đang nghe hoặc đang đọc trang.
  static const glow = [
    Color(0xFFFFD60A),
    Color(0xFFFF7A45),
    Color(0xFFFF4F9A),
    Color(0xFF9A6BFF),
    Color(0xFF4DA3FF),
    Color(0xFF5BE3C2),
    Color(0xFFFFD60A),
  ];

  // Tên cũ, giữ cho mã đang dùng.
  static const background = ink;
  static const foreground = paper;
  static const accent = guide;

  /// Vùng chạm tối thiểu theo yêu cầu UI-21.
  static const minTouch = 80.0;
  static const tileHeight = 100.0;
  static const radius = 28.0;

  /// Tiêu đề lớn đầu màn hình.
  static const largeTitle = TextStyle(
    fontFamily: display,
    fontSize: 34,
    height: 1.15,
    letterSpacing: -0.5,
    fontWeight: FontWeight.w700,
    color: paper,
  );

  static ThemeData build() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: font,
      scaffoldBackgroundColor: ink,
      colorScheme: const ColorScheme.dark(
        primary: guide,
        onPrimary: ink,
        secondary: paper,
        onSecondary: ink,
        surface: ink,
        onSurface: paper,
        surfaceContainer: surface,
        surfaceContainerHigh: surfaceHigh,
        outline: line,
        error: danger,
        onError: ink,
      ),
    );
    return base.copyWith(
      splashFactory: NoSplash.splashFactory,
      textTheme: base.textTheme
          .apply(bodyColor: paper, displayColor: paper, fontFamily: font)
          .copyWith(
            bodyLarge: const TextStyle(fontFamily: font, fontSize: 20, height: 1.4, letterSpacing: -0.2, color: paper),
            bodyMedium: const TextStyle(fontFamily: font, fontSize: 18, height: 1.4, letterSpacing: -0.2, color: paper),
            bodySmall: const TextStyle(fontFamily: font, fontSize: 15, height: 1.4, letterSpacing: -0.1, color: mute),
            labelLarge: const TextStyle(fontFamily: font, fontSize: 18, fontWeight: FontWeight.w600),
          ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHigh,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: guide, width: 2),
        ),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 6,
        tickMarkShape: SliderTickMarkShape.noTickMark,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 15),
        activeTrackColor: guide,
        thumbColor: paper,
        inactiveTrackColor: line,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: _SlideTransitions()}),
    );
  }
}

/// Chuyển cảnh trượt ngang của iOS, bỏ cử chỉ vuốt mép để quay lại: vuốt ở app này là để dò nút.
class _SlideTransitions extends PageTransitionsBuilder {
  const _SlideTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => CupertinoPageTransition(
    primaryRouteAnimation: animation,
    secondaryRouteAnimation: secondaryAnimation,
    linearTransition: false,
    child: child,
  );
}

import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'so_text.dart';
import 'so_tokens.dart';

/// Độ dày của kính (docs/DESIGN.md bản 3 "Kính"): trắng trong α 60–72%,
/// blur σ 20–24.
enum SoGlassLevel {
  /// AppBar khi cuộn, toast. σ 20, trắng α 60%.
  thin(20),

  /// Thanh tab nổi, shop switcher. σ 22, trắng α 66%.
  regular(22),

  /// Bottom sheet. σ 24, trắng α 72%.
  thick(24);

  const SoGlassLevel(this.sigma);
  final double sigma;
}

/// Công tắc kính của người dùng (gallery bản dev, sau này ở cài đặt).
/// Mặc định bật. Gốc app chuyển giá trị này xuống qua [SoGlassScope].
class GlassEnabledNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void set(bool value) => state = value;
}

final glassEnabledProvider = NotifierProvider<GlassEnabledNotifier, bool>(
  GlassEnabledNotifier.new,
);

/// Đưa công tắc kính xuống cây widget để các widget `So…` không phụ thuộc
/// Riverpod (dùng được cả trong test không có `ProviderScope`).
class SoGlassScope extends InheritedWidget {
  const SoGlassScope({super.key, required this.enabled, required super.child});

  final bool enabled;

  /// Kính có được vẽ không: công tắc bật và không ở chế độ tương phản cao.
  static bool enabledOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SoGlassScope>();
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    return (scope?.enabled ?? true) && !highContrast;
  }

  @override
  bool updateShouldNotify(SoGlassScope oldWidget) =>
      enabled != oldWidget.enabled;
}

/// Tấm kính: cắt squircle + làm mờ nền + màu `glass*` + viền trong
/// `glassStroke` 1px + viền ngoài mảnh `border` + bóng kính.
///
/// Chỉ dùng cho khung (thanh tab, AppBar khi cuộn, sheet, shop switcher,
/// toast). Dữ liệu (thẻ, danh sách, bảng, ô nhập) luôn trên nền trắng đặc.
/// Không đặt kính lên kính.
///
/// Khi kính tắt ([SoGlassScope.enabledOf] = false), vẽ nền `surface` đặc,
/// giữ nguyên bóng và bo góc.
///
/// Dùng `BackdropFilter.grouped`: nếu có `BackdropGroup` phía trên (AppBar
/// và thanh tab dùng chung) thì chia sẻ một lần chụp nền.
class SoGlass extends StatelessWidget {
  const SoGlass({
    super.key,
    this.level = SoGlassLevel.regular,
    this.borderRadius = SoRadius.lgAll,
    this.padding,
    this.shadow = true,
    required this.child,
  });

  final SoGlassLevel level;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;

  /// Tắt bóng khi tấm kính dính sát mép màn (vd. AppBar).
  final bool shadow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final enabled = SoGlassScope.enabledOf(context);
    final tint = switch (level) {
      SoGlassLevel.thin => c.glassThin,
      SoGlassLevel.regular => c.glassRegular,
      SoGlassLevel.thick => c.glassThick,
    };

    Widget content = DecoratedBox(
      decoration: ShapeDecoration(
        color: enabled ? tint : c.surface,
        shape: RoundedSuperellipseBorder(
          borderRadius: borderRadius,
          side: enabled
              ? BorderSide(
                  color: c.glassStroke,
                  strokeAlign: BorderSide.strokeAlignInside,
                )
              : BorderSide.none,
        ),
      ),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );

    content = ClipRSuperellipse(
      borderRadius: borderRadius,
      child: enabled
          ? BackdropFilter.grouped(
              filter: ImageFilter.blur(
                sigmaX: level.sigma,
                sigmaY: level.sigma,
              ),
              child: content,
            )
          : content,
    );

    // Viền ngoài mảnh `border`, vẽ đè lên mép ngoài của tấm kính.
    content = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(
          borderRadius: borderRadius,
          side: BorderSide(
            color: c.border,
            width: 0.5,
            strokeAlign: BorderSide.strokeAlignOutside,
          ),
        ),
      ),
      child: content,
    );

    if (!shadow) return content;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(borderRadius: borderRadius),
        shadows: SoShadow.glass(c.shadowTint),
      ),
      child: content,
    );
  }
}

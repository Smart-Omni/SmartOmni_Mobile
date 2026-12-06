import 'package:flutter/widgets.dart';

import 'so_text.dart';

/// Nền màn (bản 3 – Mono + Glass): `ground` trắng ngà rất nhạt + **một** vệt
/// sáng xám rất nhẹ ở góc trên phải. Đây là chỗ **duy nhất** được dùng
/// gradient, để kính phía trên có cái mà nhìn xuyên qua.
///
/// Cố định, không cuộn theo nội dung, không chạy hiệu ứng động, đặt trong
/// [RepaintBoundary] để kính phía trên không làm vẽ lại nền.
///
/// [accent] (tùy chọn) thay màu vệt sáng, vd. màu thương hiệu cửa hàng.
class SoAmbientBackground extends StatelessWidget {
  const SoAmbientBackground({super.key, this.accent, required this.child});

  final Color? accent;
  final Widget child;

  /// Key của lớp màu `ground` đặc (để test tìm được).
  static const groundKey = Key('so_ambient_ground');

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final glow = accent ?? c.ambientGlow;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Lớp dưới: màu `ground` đặc. Không gộp vào BoxDecoration cùng
        // gradient: khi có gradient, Flutter bỏ qua `color` và nền thành
        // trong suốt (màn có Scaffold trong suốt sẽ thấy nền đen).
        RepaintBoundary(
          child: ColoredBox(
            key: groundKey,
            color: c.ground,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.9, -1.0),
                  radius: 1.1,
                  colors: [
                    glow.withValues(alpha: 0.6),
                    glow.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

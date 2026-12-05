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

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final glow = accent ?? c.ambientGlow;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.ground,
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
        child,
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'so_text.dart';

/// Logo SmartOmni từ `assets/brand/` (bản 3: đen trắng như web).
///
/// Mặc định là logo chữ `smartomni-wordmark.png` (chữ đen, ảnh của web; không
/// nhúng font Brolink). [height] là chiều cao của logo chữ.
class SoLogo extends StatelessWidget {
  const SoLogo({super.key, this.height = 24, this.showWordmark = true});

  /// Chỉ hình mark, không chữ.
  const SoLogo.mark({super.key, this.height = 32}) : showWordmark = false;

  final double height;
  final bool showWordmark;

  static const markAsset = 'assets/brand/smartomni-mark.svg';
  static const wordmarkAsset = 'assets/brand/smartomni-wordmark.png';

  /// Tỉ lệ rộng/cao của ảnh logo chữ (1699 × 188).
  static const _wordmarkRatio = 1699 / 188;

  @override
  Widget build(BuildContext context) {
    if (!showWordmark) {
      // viewBox của mark là 100×80.
      return SvgPicture.asset(
        markAsset,
        height: height,
        width: height * 100 / 80,
        semanticsLabel: 'SmartOmni',
      );
    }
    return Semantics(
      label: 'SmartOmni',
      image: true,
      excludeSemantics: true,
      child: Image.asset(
        wordmarkAsset,
        height: height,
        width: height * _wordmarkRatio,
        fit: BoxFit.contain,
        // Ảnh lỗi/thiếu: hiện chữ "SmartOmni" Inter đậm.
        errorBuilder: (context, _, _) => Text(
          'SmartOmni',
          style: context.textTheme.titleLarge?.copyWith(
            color: context.soColors.ink,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

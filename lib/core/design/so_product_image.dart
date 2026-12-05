import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'so_text.dart';
import 'so_tokens.dart';

/// Ảnh sản phẩm trong khung cố định (không giật layout khi ảnh tải xong).
///
/// - Giải mã đúng cỡ ô (`cacheWidth`) để không tốn bộ nhớ; ảnh đã tải nằm
///   trong `ImageCache` của Flutter, cuộn lại không tải lại.
/// - Không có ảnh hoặc tải lỗi: ô `fill` + icon ảnh.
/// - [url] bắt đầu bằng `assets/` là ảnh trong app (dữ liệu mẫu).
///
/// Không truyền [size] thì ảnh vuông theo bề rộng được cấp.
class SoProductImage extends StatelessWidget {
  const SoProductImage({
    super.key,
    required this.url,
    this.size,
    this.borderRadius = SoRadius.smAll,
    this.iconSize = SoSize.iconSmall,
    this.semanticLabel,
  });

  final String? url;
  final double? size;
  final BorderRadius borderRadius;
  final double iconSize;

  /// Mô tả ảnh cho trình đọc màn hình (thường là tên sản phẩm).
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final placeholder = ColoredBox(
      color: c.fill,
      child: Center(
        child: Icon(LucideIcons.image, size: iconSize, color: c.muted),
      ),
    );
    final image = LayoutBuilder(
      builder: (context, box) {
        final u = url;
        if (u == null) return placeholder;
        final px = (box.maxWidth * MediaQuery.devicePixelRatioOf(context))
            .round();
        final cacheWidth = px > 0 ? px : null;
        Widget onError(BuildContext _, Object _, StackTrace? _) => placeholder;
        return u.startsWith('assets/')
            ? Image.asset(
                u,
                fit: BoxFit.cover,
                cacheWidth: cacheWidth,
                semanticLabel: semanticLabel,
                errorBuilder: onError,
              )
            : Image.network(
                u,
                fit: BoxFit.cover,
                cacheWidth: cacheWidth,
                semanticLabel: semanticLabel,
                errorBuilder: onError,
                // Đang tải: giữ ô fill, ảnh hiện khi xong (khung đã cố định).
                frameBuilder: (_, child, frame, sync) =>
                    sync || frame != null ? child : ColoredBox(color: c.fill),
              );
      },
    );
    final clipped = ClipRSuperellipse(borderRadius: borderRadius, child: image);
    final s = size;
    return s == null
        ? AspectRatio(aspectRatio: 1, child: clipped)
        : SizedBox.square(dimension: s, child: clipped);
  }
}

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/pdf_tools.dart';
import '../domain/order.dart';
import '../domain/shipping_label_repository.dart';
import 'orders_providers.dart';
import '../../../l10n/l10n.dart';

enum _Action { share, print }

/// M-22 In vận đơn: xem trước tem PDF do sàn tạo, Chia sẻ PDF / In bằng hộp
/// thoại của hệ điều hành. Không chọn khổ giấy (tem của sàn có khổ cố định).
///
/// Mở từ M-21 khi đơn đã "Chuẩn bị hàng": đơn hợp nhất (tem mẫu, [mock])
/// hoặc đơn Shopee của Trung tâm đơn hàng (PDF thật `shipping-document`).
class ShippingLabelScreen extends ConsumerStatefulWidget {
  const ShippingLabelScreen({
    super.key,
    required this.orderCode,
    required this.label,
    this.mock = false,
  });

  /// M-21 đơn hợp nhất: tem mẫu.
  ShippingLabelScreen.legacy({Key? key, required Order order})
    : this(
        key: key,
        orderCode: order.platformOrderId,
        label: shippingLabelProvider(order.id),
        mock: true,
      );

  final String orderCode;
  final FutureProvider<ShippingLabel> label;

  /// Hiện `SoMockBanner` (tem mẫu).
  final bool mock;

  @override
  ConsumerState<ShippingLabelScreen> createState() =>
      _ShippingLabelScreenState();
}

class _ShippingLabelScreenState extends ConsumerState<ShippingLabelScreen> {
  _Action? _busy;

  /// Đang phóng to tem: khóa cuộn trang để kéo được tem theo mọi hướng.
  bool _zoomed = false;

  Future<void> _run(_Action action, Uint8List pdf) async {
    setState(() => _busy = action);
    final tools = ref.read(pdfToolsProvider);
    final code = widget.orderCode;
    try {
      switch (action) {
        case _Action.share:
          await tools.share(pdf, 'van-don-$code.pdf');
        case _Action.print:
          await tools.printPdf(pdf, context.l10n.labelShareSubject(code));
      }
    } catch (_) {
      if (mounted) {
        showSoToast(
          context,
          action == _Action.share
              ? context.l10n.labelShareFailed
              : context.l10n.labelPrintFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.orderCode;
    final provider = widget.label;
    final label = ref.watch(provider);
    final pdf = label.value?.pdf;

    VoidCallback? onTap(_Action action) =>
        pdf == null || _busy != null ? null : () => _run(action, pdf);

    return SoScaffold(
      scrollable: !_zoomed,
      appBar: SoAppBar(title: context.l10n.orderPrintLabel, subtitle: code),
      bottomBar: SoActionBar(
        secondary: SoButton.secondary(
          key: const Key('label_share'),
          label: context.l10n.labelSharePdf,
          loading: _busy == _Action.share,
          onPressed: onTap(_Action.share),
        ),
        primary: SoButton(
          key: const Key('label_print'),
          label: context.l10n.labelPrint,
          icon: LucideIcons.printer,
          loading: _busy == _Action.print,
          onPressed: onTap(_Action.print),
        ),
      ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (widget.mock) ...[
                SoMockBanner(message: context.l10n.labelMockNote),
                const SizedBox(height: SoSpace.s16),
              ],
              switch (label) {
                AsyncData(:final value) => _Preview(
                  pages: value.pages,
                  orderCode: code,
                  onZoomChanged: (z) {
                    if (z != _zoomed) setState(() => _zoomed = z);
                  },
                ),
                AsyncError(error: LabelNotReadyException()) => SoEmptyState(
                  key: const Key('label_not_ready'),
                  icon: LucideIcons.fileClock,
                  title: context.l10n.labelNotReady,
                  message: context.l10n.labelNotReadyHint,
                  actionLabel: context.l10n.retry,
                  onAction: () => ref.invalidate(provider),
                ),
                AsyncError() => SoEmptyState.error(
                  key: const Key('label_error'),
                  title: context.l10n.labelLoadFailed,
                  message: context.l10n.errCheckConnection,
                  onAction: () => ref.invalidate(provider),
                ),
                _ => const _Frame(
                  child: AspectRatio(
                    aspectRatio: 2 / 3,
                    child: SoSkeleton(height: double.infinity),
                  ),
                ),
              },
            ],
          ),
        ),
      ],
    );
  }
}

/// Thẻ trắng chứa các trang tem; mỗi trang có viền mảnh để thấy mép tem.
class _Frame extends StatelessWidget {
  const _Frame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('label_preview'),
    padding: SoSpace.card,
    decoration: SoShape.card(context.soColors),
    child: child,
  );
}

class _Preview extends StatefulWidget {
  const _Preview({
    required this.pages,
    required this.orderCode,
    required this.onZoomChanged,
  });

  final List<PdfPageImage> pages;
  final String orderCode;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  late final _controllers = [
    for (final _ in widget.pages) TransformationController(),
  ];

  @override
  void initState() {
    super.initState();
    for (final c in _controllers) {
      c.addListener(_reportZoom);
    }
  }

  void _reportZoom() => widget.onZoomChanged(
    _controllers.any((c) => c.value.getMaxScaleOnAxis() > 1.01),
  );

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final pages = widget.pages;
    return _Frame(
      child: Column(
        children: [
          for (final (i, page) in pages.indexed) ...[
            if (i > 0) const SizedBox(height: SoSpace.s12),
            AspectRatio(
              aspectRatio: page.width / page.height,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: ShapeDecoration(
                  shape: SoShape.squircle(
                    SoRadius.smAll,
                  ).copyWith(side: BorderSide(color: c.fillStrong)),
                ),
                child: ClipRSuperellipse(
                  borderRadius: SoRadius.smAll,
                  child: InteractiveViewer(
                    transformationController: _controllers[i],
                    maxScale: 4,
                    child: Image.memory(
                      page.png,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      semanticLabel: pages.length == 1
                          ? context.l10n.labelPreviewSemantics(widget.orderCode)
                          : context.l10n.labelPreviewPageSemantics(
                              widget.orderCode,
                              i + 1,
                              pages.length,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/order.dart';
import '../domain/order_rules.dart';
import 'order_ui.dart';
import 'orders_providers.dart';
import 'return_sheet.dart';

/// M-21 Chi tiết đơn.
///
/// Đơn được truyền từ màn danh sách và hiện ngay. Khi nối BE thật, sản phẩm
/// của đơn tải thêm ở `GET /api/v1/orders/{id}`; đang tải / lỗi thì phần còn
/// lại vẫn hiện từ dữ liệu danh sách.
/// Nhân viên chỉ được chuyển PENDING -> TO_SHIP ("Chuẩn bị hàng"); các trạng
/// thái sau do sàn tự cập nhật nên không có nút.
class OrderDetailScreen extends ConsumerStatefulWidget {
  const OrderDetailScreen({super.key, required this.order});

  final Order order;

  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  late Order _order = widget.order;
  bool _busy = false;

  Future<void> _prepare(OrderStatus next) async {
    setState(() => _busy = true);
    try {
      final updated = await ref
          .read(ordersRepositoryProvider)
          .updateStatus(_order.id, next);
      ref
        ..invalidate(ordersPageProvider)
        ..invalidate(orderDetailProvider(_order.id));
      if (!mounted) return;
      setState(() => _order = updated);
      showSoToast(context, context.l10n.orderMovedTo(next.label));
    } catch (e) {
      if (mounted) showSoToast(context, AsyncValueView.errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recordReturn() async {
    final ok = await showReturnSheet(context, _order);
    if (ok && mounted) showSoToast(context, context.l10n.orderReturnRecorded);
  }

  @override
  Widget build(BuildContext context) {
    final o = _order;
    final remote = ref.watch(ordersUseRemoteProvider);
    final next = o.status.manualTransitions.firstOrNull;
    final canReturn = canRecordReturn(o.status);

    return SoScaffold(
      appBar: SoAppBar(
        title: context.l10n.orderDetailTitle,
        subtitle: o.platformOrderId,
      ),
      bottomBar: next == null && !canReturn
          ? null
          : SoActionBar(
              secondary: canReturn
                  ? SoButton.secondary(
                      key: const Key('order_return'),
                      label: context.l10n.orderReturnAction,
                      onPressed: _busy ? null : _recordReturn,
                    )
                  : null,
              primary: next == null
                  ? null
                  : SoButton(
                      key: const Key('order_prepare'),
                      label: context.l10n.orderPrepare,
                      loading: _busy,
                      onPressed: () => _prepare(next),
                    ),
            ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (!remote) ...[
                SoMockBanner(
                  key: const Key('order_mock_banner'),
                  message: context.l10n.orderDetailMockNote,
                ),
                const SizedBox(height: SoSpace.s16),
              ],
              if (o.status == OrderStatus.pending) ...[
                SoBanner(
                  key: const Key('order_pending_banner'),
                  tone: SoBannerTone.warning,
                  title: context.l10n.orderPendingBannerTitle,
                  message: context.l10n.orderPendingBannerMessage,
                ),
                const SizedBox(height: SoSpace.s16),
              ],
              if (o.status == OrderStatus.onHold) ...[
                SoBanner(
                  key: const Key('order_on_hold_banner'),
                  tone: SoBannerTone.info,
                  title: context.l10n.orderOnHoldBannerTitle,
                  message: context.l10n.orderOnHoldBannerMessage,
                ),
                const SizedBox(height: SoSpace.s16),
              ],
              _HeaderCard(order: o),
              _GroupTitle(context.l10n.orderProducts),
              if (remote)
                switch (ref.watch(orderDetailProvider(o.id))) {
                  AsyncData(:final value) => _ItemsCard(items: value.items),
                  AsyncError() => _ItemsError(
                    onRetry: () => ref.invalidate(orderDetailProvider(o.id)),
                  ),
                  _ => const _ItemsLoading(),
                }
              else
                _ItemsCard(items: o.items),
              _GroupTitle(context.l10n.orderCustomer),
              _CustomerCard(order: o),
              _GroupTitle(context.l10n.orderProgress),
              _Card(
                child: SoTimeline(
                  steps: [
                    for (final step in orderProgress(o.status))
                      step.toTimeline(o),
                  ],
                ),
              ),
              if (labelAvailability(o.status) != LabelAvailability.none) ...[
                const SizedBox(height: SoSpace.s16),
                _ShippingLabelRow(order: o),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: SoSpace.group, bottom: SoSpace.s8),
    child: Text(title, style: context.soText.title3),
  );
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.child, this.padding = SoSpace.card});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Container(
      padding: padding,
      decoration: SoShape.card(c),
      child: child,
    );
  }
}

/// Thẻ đầu: kênh, mã đơn, trạng thái, thời gian, tổng tiền.
class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: SoSpace.s8,
            runSpacing: SoSpace.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SoChannelTag(platform: o.platform),
              SoCodeTag(o.platformOrderId),
              SoStatusTag(
                key: const Key('order_status'),
                label: o.status.label,
                status: o.status.soStatus,
              ),
            ],
          ),
          const SizedBox(height: SoSpace.s12),
          Text(
            context.l10n.orderPlacedAt(Formatters.dateTime(o.createdAt)),
            style: context.textTheme.bodySmall,
          ),
          const SizedBox(height: SoSpace.s12),
          Text(
            context.l10n.orderTotal,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.soColors.ink2,
            ),
          ),
          const SizedBox(height: SoSpace.s4),
          Text(Formatters.vnd(o.totalAmount), style: context.soText.metric),
        ],
      ),
    );
  }
}

/// Sản phẩm của đơn đang tải (BE thật).
class _ItemsLoading extends StatelessWidget {
  const _ItemsLoading();

  @override
  Widget build(BuildContext context) {
    return const _Card(
      key: Key('order_items_loading'),
      child: Row(
        children: [
          SoSkeleton(width: 48, height: 48),
          SizedBox(width: SoSpace.s12),
          Expanded(child: SoSkeleton(height: 20)),
        ],
      ),
    );
  }
}

/// Không tải được sản phẩm của đơn; phần còn lại của M-21 vẫn dùng được.
class _ItemsError extends StatelessWidget {
  const _ItemsError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _Card(
      key: const Key('order_items_error'),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.orderItemsLoadFailed,
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.soColors.ink2,
              ),
            ),
          ),
          SoButton.ghost(
            key: const Key('order_items_retry'),
            label: context.l10n.retry,
            size: SoButtonSize.small,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

class _ItemsCard extends StatelessWidget {
  const _ItemsCard({required this.items});

  final List<OrderItem> items;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    if (items.isEmpty) {
      return _Card(
        child: Text(
          context.l10n.orderNoItems,
          style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
        ),
      );
    }
    return _Card(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const Divider(),
            Padding(
              padding: SoSpace.card,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ItemImage(url: item.imageUrl),
                  const SizedBox(width: SoSpace.s12),
                  Expanded(child: _ItemText(item: item)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Ảnh 48 của sản phẩm; chưa có / lỗi tải thì ô icon.
class _ItemImage extends StatelessWidget {
  const _ItemImage({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final placeholder = Icon(
      LucideIcons.image,
      size: SoSize.iconSmall,
      color: c.muted,
    );
    final url = this.url;
    return Container(
      width: 48,
      height: 48,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.fill, borderRadius: SoRadius.mdAll),
      child: url == null || url.isEmpty
          ? placeholder
          : Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}

class _ItemText extends StatelessWidget {
  const _ItemText({required this.item});

  final OrderItem item;

  @override
  Widget build(BuildContext context) {
    final (name, variant) = item.nameAndVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: context.textTheme.titleMedium),
        if (variant != null) Text(variant, style: context.textTheme.bodySmall),
        const SizedBox(height: SoSpace.s8),
        Row(
          children: [
            if (item.skuCode.isNotEmpty) ...[
              Flexible(child: SoCodeTag(item.skuCode)),
              const SizedBox(width: SoSpace.s12),
            ],
            const Spacer(),
            Text(
              '${item.quantity} × ${Formatters.vnd(item.unitPrice)}',
              style: context.soText.money,
            ),
          ],
        ),
      ],
    );
  }
}

/// Khách hàng: lưới 2 cột (nhãn trên, giá trị dưới); địa chỉ chiếm cả hàng.
class _CustomerCard extends StatelessWidget {
  const _CustomerCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    Widget field(String label, String? value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.textTheme.bodySmall),
        const SizedBox(height: 2),
        Text(value ?? '—', style: context.textTheme.bodyMedium),
      ],
    );
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: field(
                  context.l10n.orderCustomerName,
                  order.customerName,
                ),
              ),
              const SizedBox(width: SoSpace.s16),
              Expanded(
                child: field(
                  context.l10n.orderCustomerPhone,
                  order.customerPhone,
                ),
              ),
            ],
          ),
          const SizedBox(height: SoSpace.s12),
          field(context.l10n.orderCustomerAddress, order.shippingAddress),
        ],
      ),
    );
  }
}

/// Lối vào M-22. Tem chỉ có sau khi "Chuẩn bị hàng"; đơn đã xong / hủy / trả
/// thì không hiện hàng này.
class _ShippingLabelRow extends StatelessWidget {
  const _ShippingLabelRow({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final ready = labelAvailability(order.status) == LabelAvailability.ready;
    return SoListGroup(
      children: [
        SoListRow(
          key: const Key('order_label'),
          icon: LucideIcons.printer,
          title: context.l10n.orderPrintLabel,
          subtitle: ready ? null : context.l10n.orderPrintLabelAfterPack,
          enabled: ready,
          onTap: () => context.push(Routes.merchantShippingLabel, extra: order),
        ),
      ],
    );
  }
}

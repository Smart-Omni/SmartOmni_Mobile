import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/clock.dart';
import '../../../core/models/platform.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/hub_order.dart';
import 'hub_actions.dart';
import 'hub_ui.dart';
import 'order_hub_providers.dart';

/// M-21 Chi tiết đơn của Trung tâm đơn hàng. Đơn truyền từ danh sách; khi
/// danh sách tải lại (sau thao tác / đồng bộ) màn lấy bản mới theo mã đơn.
///
/// Đơn Shopee có nút theo trạng thái như web: Chuẩn bị hàng (READY_TO_SHIP),
/// Bàn giao (PROCESSED chưa bàn giao), In vận đơn (khi sàn đã có tem). Mỗi
/// lúc chỉ chạy một thao tác; xong thì báo và tải lại danh sách.
class HubOrderDetailScreen extends ConsumerStatefulWidget {
  const HubOrderDetailScreen({super.key, required this.order});

  final HubOrder order;

  @override
  ConsumerState<HubOrderDetailScreen> createState() =>
      _HubOrderDetailScreenState();
}

enum _Action { prepare, handover, accept, reject, cancel, sync }

class _HubOrderDetailScreenState extends ConsumerState<HubOrderDetailScreen> {
  _Action? _busy;

  /// Sheet / hộp xác nhận đang mở: khóa nút, không quay loading.
  bool _asking = false;

  HubOrder get _current =>
      ref
          .read(hubListProvider(widget.order.platform))
          .orders
          .where((x) => x.id == widget.order.id)
          .firstOrNull ??
      widget.order;

  Future<void> _reload() =>
      ref.read(hubListProvider(widget.order.platform).notifier).refresh();

  /// Chạy [body] (đã xác nhận), báo kết quả hoặc lỗi, rồi tải lại. Sàn từ
  /// chối (`HubActionRejected`) thì báo [rejected].
  Future<void> _run(
    _Action action,
    Future<String> Function() body, {
    String? rejected,
  }) async {
    if (_busy != null) return;
    setState(() => _busy = action);
    try {
      final message = await body();
      if (mounted) showSoToast(context, message);
      await _reload();
      if (widget.order.platform == Platform.tiktokShop) {
        ref.invalidate(hubTiktokOrderProvider(widget.order.id));
      }
    } catch (e) {
      if (mounted) {
        showSoToast(
          context,
          hubActionError(e, rejected ?? context.l10n.hubActionRejected),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<T> _ask<T>(Future<T> Function() open) async {
    setState(() => _asking = true);
    try {
      return await open();
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  Future<void> _prepare() async {
    if (_busy != null || _asking) return;
    final result = await _ask(() => showShipSheet(context, widget.order.id));
    if (!mounted || result == null) return;
    final l10n = context.l10n;
    await _run(
      _Action.prepare,
      () async => switch (result.trackingNumber) {
        final t? => l10n.hubShipConfirmedTracking(t),
        null => l10n.hubShipArranged,
      },
    );
  }

  Future<void> _handover() async {
    final l10n = context.l10n;
    final sn = _current.id;
    if (_busy != null || _asking) return;
    final ok = await _ask(
      () => confirmHubAction(
        context,
        title: l10n.hubHandoverTitle,
        message: l10n.hubHandoverMessage(sn),
        confirmLabel: l10n.hubHandover,
      ),
    );
    if (!ok || !mounted) return;
    await _run(_Action.handover, () async {
      await ref.read(orderHubRepositoryProvider).handover(sn);
      ref
          .read(hubHandoverProvider.notifier)
          .mark(sn, ref.read(clockProvider)());
      ref
          .read(hubListProvider(widget.order.platform).notifier)
          .applyHandovers();
      return l10n.hubHandoverDone(sn);
    });
  }

  /// Yêu cầu hủy của người mua: Chấp nhận (đơn bị hủy) / Từ chối (giữ đơn).
  Future<void> _review({required bool accept}) async {
    if (_busy != null || _asking) return;
    final l10n = context.l10n;
    final sn = _current.id;
    final ok = await _ask(
      () => confirmHubAction(
        context,
        title: accept ? l10n.hubAcceptCancelTitle : l10n.hubRejectCancelTitle,
        message: accept
            ? l10n.hubAcceptCancelMessage(sn)
            : l10n.hubRejectCancelMessage(sn),
        confirmLabel: accept ? l10n.hubAcceptCancel : l10n.hubRejectCancel,
        danger: accept,
      ),
    );
    if (!ok || !mounted) return;
    await _run(accept ? _Action.accept : _Action.reject, () async {
      await ref
          .read(orderHubRepositoryProvider)
          .handleBuyerCancellation(sn, accept: accept);
      return l10n.hubBuyerCancelProcessed;
    });
  }

  Future<void> _cancel() async {
    if (_busy != null || _asking) return;
    final l10n = context.l10n;
    final sn = _current.id;
    final done = await _ask(() => showCancelSheet(context, sn));
    if (!done || !mounted) return;
    await _run(_Action.cancel, () async => l10n.hubOrderCancelled(sn));
  }

  Future<void> _escrow() async {
    if (_busy != null || _asking) return;
    await _ask(() => showEscrowSheet(context, _current.id));
  }

  /// TikTok: đồng bộ đơn từ sàn rồi đọc lại chi tiết.
  Future<void> _syncTiktok() async {
    final l10n = context.l10n;
    await _run(_Action.sync, () async {
      final s = await ref
          .read(hubSyncProvider.notifier)
          .sync(Platform.tiktokShop);
      if (s?.error case final e?) throw e;
      return switch (s?.result) {
        TiktokOrdersSynced(:final enqueued, :final totalFetched) =>
          l10n.hubSyncTiktokDone(enqueued, totalFetched),
        _ => l10n.hubSyncStillRunning,
      };
    });
  }

  void _print() => context.push(Routes.merchantHubLabel, extra: _current.id);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final order = widget.order;
    final listed =
        ref.watch(
          hubListProvider(
            order.platform,
          ).select((s) => s.orders.where((x) => x.id == order.id).firstOrNull),
        ) ??
        order;
    final tiktok = order.platform == Platform.tiktokShop;
    final fresh = tiktok ? ref.watch(hubTiktokOrderProvider(order.id)) : null;
    final o = fresh?.value ?? listed;
    final now = ref.watch(clockProvider)();
    final mock = !ref.watch(orderHubUseRemoteProvider);
    return SoScaffold(
      appBar: SoAppBar(title: l10n.orderDetailTitle, subtitle: o.id),
      bottomBar: _actionBar(context, o),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (mock) ...[
                SoMockBanner(message: l10n.ordersMockNote),
                const SizedBox(height: SoSpace.s16),
              ],
              if (fresh case AsyncError(:final error)) ...[
                SoBanner(
                  key: const Key('hub_detail_error'),
                  tone: SoBannerTone.warning,
                  title: l10n.hubDetailStale,
                  message: AsyncValueView.errorMessage(error),
                  actionLabel: l10n.retry,
                  onAction: () =>
                      ref.invalidate(hubTiktokOrderProvider(order.id)),
                ),
                const SizedBox(height: SoSpace.s16),
              ],
              ..._banners(context, o, now),
              HubHeaderCard(order: o, now: now),
              _GroupTitle(l10n.orderProducts),
              HubItemsCard(order: o),
              _GroupTitle(l10n.hubDelivery),
              HubDeliveryCard(order: o),
              if (!tiktok) ...[
                _GroupTitle(l10n.hubMoreActions),
                SoListGroup(
                  children: [
                    SoListRow(
                      key: const Key('hub_escrow'),
                      icon: LucideIcons.wallet,
                      title: l10n.hubEscrow,
                      subtitle: l10n.hubEscrowHint,
                      onTap: _escrow,
                    ),
                    if (o.meta.canCancel)
                      SoListRow(
                        key: const Key('hub_cancel'),
                        icon: LucideIcons.circleX,
                        title: l10n.hubCancelOrder,
                        destructive: true,
                        enabled: _busy == null,
                        onTap: _cancel,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Nút chính theo trạng thái; "In vận đơn" là nút phụ khi đã có nút chính.
  Widget? _actionBar(BuildContext context, HubOrder o) {
    final l10n = context.l10n;
    final meta = o.meta;
    final locked = _busy != null || _asking;
    if (o.platform == Platform.tiktokShop) {
      return SoActionBar(
        primary: SoButton.secondary(
          key: const Key('hub_tiktok_sync'),
          label: l10n.hubSync,
          icon: LucideIcons.refreshCw,
          loading: _busy == _Action.sync,
          onPressed: locked ? null : _syncTiktok,
        ),
      );
    }
    if (meta.isCancelRequest) {
      return SoActionBar(
        secondary: SoButton.secondary(
          key: const Key('hub_reject_cancel'),
          label: l10n.hubRejectCancel,
          loading: _busy == _Action.reject,
          onPressed: locked ? null : () => _review(accept: false),
        ),
        primary: SoButton.danger(
          key: const Key('hub_accept_cancel'),
          label: l10n.hubAcceptCancel,
          loading: _busy == _Action.accept,
          onPressed: locked ? null : () => _review(accept: true),
        ),
      );
    }
    final SoButton? main = meta.canPrepare
        ? SoButton(
            key: const Key('hub_prepare'),
            label: l10n.hubPrepare,
            icon: LucideIcons.packageCheck,
            loading: _busy == _Action.prepare,
            onPressed: locked ? null : _prepare,
          )
        : meta.canHandover
        ? SoButton(
            key: const Key('hub_handover'),
            label: l10n.hubHandover,
            icon: LucideIcons.truck,
            loading: _busy == _Action.handover,
            onPressed: locked ? null : _handover,
          )
        : null;
    final print = o.canPrintLabel;
    if (main == null && !print) return null;
    return SoActionBar(
      secondary: main != null && print
          ? SoButton.secondary(
              key: const Key('hub_print'),
              label: l10n.orderPrintLabel,
              onPressed: locked ? null : _print,
            )
          : null,
      primary:
          main ??
          SoButton(
            key: const Key('hub_print'),
            label: l10n.orderPrintLabel,
            icon: LucideIcons.printer,
            onPressed: locked ? null : _print,
          ),
    );
  }

  List<Widget> _banners(BuildContext context, HubOrder o, DateTime now) {
    final l10n = context.l10n;
    final stuck = HubRules.stuck(o, now);
    return [
      if (o.meta.isCancelRequest) ...[
        SoBanner(
          key: const Key('hub_cancel_request_banner'),
          tone: SoBannerTone.warning,
          title: l10n.hubCancelRequestTitle,
          message: o.cancelReason == null
              ? null
              : l10n.hubCancelReasonLine(
                  hubCancelReasonLabel(l10n, o.cancelReason!),
                ),
        ),
        const SizedBox(height: SoSpace.s16),
      ],
      if (stuck != null) ...[
        SoBanner(
          key: const Key('hub_stuck_banner'),
          tone: SoBannerTone.danger,
          title: hubStuckLabel(l10n, stuck),
          message: l10n.hubStuckHint,
        ),
        const SizedBox(height: SoSpace.s16),
      ],
    ];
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
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: SoSpace.card,
    decoration: SoShape.card(context.soColors),
    child: child,
  );
}

/// Sàn, mã đơn, trạng thái, hạn, ngày đặt, tổng tiền.
class HubHeaderCard extends StatelessWidget {
  const HubHeaderCard({super.key, required this.order, required this.now});

  final HubOrder order;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final o = order;
    final sla = HubRules.sla(o, now);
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
              SoCodeTag(o.id),
              SoStatusTag(
                key: const Key('hub_status'),
                label: hubStatusLabel(l10n, o),
                status: o.meta.tone.soStatus,
              ),
              if (sla != null)
                SoStatusTag(
                  key: const Key('hub_sla'),
                  label: hubSlaLabel(l10n, sla),
                  status: switch (sla.bucket) {
                    SlaBucket.overdue || SlaBucket.critical => SoStatus.danger,
                    SlaBucket.today => SoStatus.warning,
                    SlaBucket.normal => SoStatus.neutral,
                  },
                ),
            ],
          ),
          const SizedBox(height: SoSpace.s12),
          Text(
            l10n.orderPlacedAt(Formatters.dateTime(o.createdAt)),
            style: context.textTheme.bodySmall,
          ),
          if (o.shipBy != null && o.meta.stage == HubStage.toPrepare) ...[
            const SizedBox(height: SoSpace.s4),
            Text(
              l10n.hubShipBy(Formatters.dateTime(o.shipBy)),
              style: context.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: SoSpace.s12),
          Text(
            l10n.orderTotal,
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

/// Sản phẩm: tên, phân loại · SKU, số lượng × giá, thành tiền.
class HubItemsCard extends StatelessWidget {
  const HubItemsCard({super.key, required this.order});

  final HubOrder order;

  @override
  Widget build(BuildContext context) {
    final items = order.items;
    if (items.isEmpty) {
      return _Card(
        child: Text(
          context.l10n.hubNoItems,
          style: context.textTheme.bodySmall,
        ),
      );
    }
    return Container(
      decoration: SoShape.card(context.soColors),
      child: Column(
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const Divider(indent: SoSpace.s16),
            Padding(
              padding: SoSpace.card,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.name, style: context.textTheme.bodyMedium),
                        const SizedBox(height: SoSpace.s4),
                        Text(
                          [?item.variant, item.sku].join(' · '),
                          style: context.textTheme.bodySmall,
                        ),
                        Text(
                          '${item.quantity} × ${Formatters.vnd(item.price)}',
                          style: context.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: SoSpace.s12),
                  Text(
                    Formatters.vnd(item.amount),
                    style: context.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Người nhận (đã che như web), địa chỉ, vận chuyển, mã vận đơn, thanh toán.
class HubDeliveryCard extends StatelessWidget {
  const HubDeliveryCard({super.key, required this.order});

  final HubOrder order;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final o = order;
    Widget field(String label, String? value, {Key? key}) => Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.textTheme.bodySmall),
        const SizedBox(height: 2),
        Text(value ?? '—', style: context.textTheme.bodyMedium),
      ],
    );
    Widget pair(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: SoSpace.s16),
        Expanded(child: b),
      ],
    );
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          pair(
            field(l10n.orderCustomerName, o.buyerName),
            field(l10n.orderCustomerPhone, o.buyerPhone),
          ),
          const SizedBox(height: SoSpace.s12),
          field(l10n.orderCustomerAddress, o.shippingAddress),
          const SizedBox(height: SoSpace.s12),
          pair(
            field(l10n.hubCarrier, o.carrier),
            field(
              l10n.hubTracking,
              o.trackingNumber,
              key: const Key('hub_tracking'),
            ),
          ),
          const SizedBox(height: SoSpace.s12),
          field(l10n.hubPayment, switch (o.paymentCod) {
            true => l10n.hubPaymentCod,
            false => l10n.hubPaymentPrepaid,
            null => null,
          }),
        ],
      ),
    );
  }
}

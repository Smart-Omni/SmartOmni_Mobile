import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../account/presentation/account_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../inventory/domain/inventory_item.dart';
import '../../inventory/presentation/inventory_providers.dart';
import '../../orders/domain/order.dart';
import '../../orders/presentation/order_ui.dart';
import '../data/dashboard_data.dart';
import '../domain/sales_insights.dart';
import '../domain/today_counts.dart';
import 'dashboard_charts.dart';
import 'dashboard_providers.dart';
import '../../../l10n/l10n.dart';

/// M-10 Tổng quan của Merchant.
/// - Staff ("Việc hôm nay"): việc cần làm, **không** thấy doanh thu. BE cho
///   MANAGER gọi `/ai/insights/sales`, nhưng bản Staff không hiện doanh thu
///   nên không gọi.
/// - Tenant Admin ("Tổng quan cửa hàng"): việc cần làm + doanh thu theo kỳ
///   7/30/90 ngày từ `GET /api/v1/ai/insights/sales`.
///
/// Ô đếm đơn lấy từ `GET /api/v1/orders`, "SKU sắp hết" từ
/// `GET /api/v1/inventory`. Cảnh báo AI chưa có API: "Sắp có" (chỉ chế độ
/// mock mới hiện danh sách mẫu và `SoMockBanner`).
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(currentRoleProvider);
    final isAdmin = role == UserRole.tenantAdmin;
    final shopName = ref.watch(accountProfileProvider).value?.storeName;
    final allMock = ref.watch(dashboardAllMockProvider);

    Future<void> refresh() async {
      ref
        ..invalidate(dashboardOrdersProvider)
        ..invalidate(inventoryListProvider);
      if (isAdmin) {
        ref
          ..invalidate(salesInsightsProvider)
          ..invalidate(todayRevenueProvider);
      }
      try {
        await Future.wait([
          ref.read(dashboardOrdersProvider.future),
          if (isAdmin) ref.read(salesInsightsProvider.future),
        ]);
      } catch (_) {
        // Lỗi hiện ở từng phần của màn.
      }
    }

    return SoScaffold(
      appBar: SoAppBar.root(
        title: isAdmin
            ? context.l10n.dashTitleAdmin
            : context.l10n.dashTitleStaff,
        subtitle: [?shopName, ?role?.label].join(' · '),
      ),
      onRefresh: refresh,
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (allMock) ...[
                SoMockBanner(message: context.l10n.dashMockNote),
                const SizedBox(height: SoSpace.s16),
              ],
              _TodayTiles(isAdmin: isAdmin),
              if (isAdmin)
                const _SalesSection()
              else ...[
                _GroupHeader(
                  title: context.l10n.dashOrdersToHandle,
                  actionLabel: context.l10n.seeAll,
                  actionKey: const Key('pending_see_all'),
                  onAction: () => context.go(Routes.merchantOrders),
                ),
                const _PendingOrders(),
              ],
              _GroupHeader(title: context.l10n.dashAiAlerts),
              if (allMock)
                const _AiAlerts(alerts: mockAiAlerts)
              else
                SoListGroup(
                  key: const Key('ai_alerts_soon'),
                  children: [
                    SoListRow(
                      title: context.l10n.dashAiAlerts,
                      subtitle: context.l10n.dashAiAlertsSubtitle,
                      icon: LucideIcons.sparkles,
                      comingSoon: true,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Ô việc hôm nay: Đơn hôm nay, Chờ xử lý, Chờ giao, SKU sắp hết. Admin:
/// ô "Doanh thu hôm nay" (thẻ kính) thay ô Chờ giao (DESIGN.md M-10 Admin).
class _TodayTiles extends ConsumerWidget {
  const _TodayTiles({required this.isAdmin});

  final bool isAdmin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(dashboardOrdersProvider);
    final stock = ref.watch(inventoryListProvider);
    final page = orders.value;
    final counts = page == null
        ? null
        : countOrders(page, ref.watch(clockProvider)());
    final lowStock = stock.value?.where((i) => i.level != StockLevel.ok).length;
    final ordersFailed = orders.hasError && !orders.isLoading;
    final stockFailed = stock.hasError && !stock.isLoading;
    String count(OrderCount? c) => c == null ? '—' : formatCount(c);
    void toOrders() => context.go(Routes.merchantOrders);
    final failedNote = context.l10n.loadFailedShort;

    final pending = counts?.pending.value ?? 0;
    // "Đã xử lý hết" chỉ khi đếm chính xác và bằng 0; chưa chắc thì chỉ sang
    // Đơn hàng. [busy]: dòng phụ khi còn đơn.
    String? note(OrderCount? c, {String? busy}) {
      if (ordersFailed) return failedNote;
      if (c == null) return null;
      return switch (countNoteOf(c)) {
        CountNote.hasWork => busy,
        CountNote.allHandled => context.l10n.dashPendingNone,
        CountNote.seeOrders => context.l10n.dashSeeInOrders,
      };
    }

    return _TileGrid(
      tiles: [
        SoStatTile(
          key: const Key('tile_orders_today'),
          label: context.l10n.dashOrdersToday,
          value: count(counts?.today),
          note: ordersFailed ? failedNote : null,
          onTap: toOrders,
        ),
        SoStatTile(
          key: const Key('tile_pending'),
          label: context.l10n.dashPending,
          value: count(counts?.pending),
          note: note(counts?.pending, busy: context.l10n.dashPendingNote),
          attention: pending > 0,
          onTap: toOrders,
        ),
        if (isAdmin)
          const _TodayRevenueTile()
        else
          SoStatTile(
            key: const Key('tile_to_ship'),
            label: context.l10n.dashToShip,
            value: count(counts?.toShip),
            note: note(counts?.toShip),
            onTap: toOrders,
          ),
        SoStatTile(
          key: const Key('tile_low_stock'),
          label: context.l10n.dashLowStock,
          value: lowStock == null ? '—' : '$lowStock',
          note: stockFailed
              ? failedNote
              : (lowStock ?? 0) > 0
              ? context.l10n.dashLowStockNote
              : null,
          attention: (lowStock ?? 0) > 0,
          onTap: () => context.go(Routes.merchantInventory),
        ),
      ],
    );
  }
}

/// "Doanh thu hôm nay": thẻ kính nổi bật duy nhất của M-10 Admin. Lỗi chỉ
/// hiện ở ô này.
class _TodayRevenueTile extends ConsumerWidget {
  const _TodayRevenueTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(todayRevenueProvider);
    final failed = async.hasError && !async.isLoading;
    return SoStatTile(
      key: const Key('tile_revenue_today'),
      label: context.l10n.dashRevenueToday,
      highlighted: true,
      value: failed || !async.hasValue
          ? '—'
          : Formatters.compactVnd(async.value),
      note: failed ? context.l10n.loadFailedShort : null,
      onTap: failed ? () => ref.invalidate(todayRevenueProvider) : null,
    );
  }
}

/// M-10 Admin: bộ chọn kỳ, 4 ô doanh thu / đơn / giá trị TB / hoàn tiền,
/// biểu đồ theo ngày, theo sàn, top 5 sản phẩm.
class _SalesSection extends ConsumerWidget {
  const _SalesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(insightsPeriodProvider);
    final async = ref.watch(salesInsightsProvider);
    // Đổi kỳ: giữ số cũ (mờ đi) tới khi có số mới.
    final data = async.value;
    final failed = async.hasError && !async.isLoading;
    final label = data?.periodLabel;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GroupHeader(title: context.l10n.dashRevenue),
        SoSegmented<InsightsPeriod>(
          key: const Key('insights_period'),
          segments: [
            for (final p in InsightsPeriod.values)
              SoSegment(value: p, label: p.label),
          ],
          selected: period,
          onChanged: (p) => ref.read(insightsPeriodProvider.notifier).select(p),
        ),
        if (label != null && !failed) ...[
          const SizedBox(height: SoSpace.s8),
          Text(
            label,
            key: const Key('insights_period_label'),
            style: context.textTheme.bodySmall?.copyWith(
              color: context.soColors.ink2,
            ),
          ),
        ],
        const SizedBox(height: SoSpace.s12),
        if (failed)
          SoListGroup(
            children: [
              SoEmptyState.error(
                key: const Key('insights_error'),
                title: context.l10n.dashRevenueLoadFailed,
                message: AsyncValueView.errorMessage(async.error!),
                onAction: () => ref.invalidate(salesInsightsProvider),
              ),
            ],
          )
        else if (data == null)
          const _SalesSkeleton()
        else
          AnimatedOpacity(
            opacity: async.isLoading ? 0.5 : 1,
            duration: const Duration(milliseconds: 150),
            child: _SalesBody(data: data),
          ),
      ],
    );
  }
}

class _SalesBody extends StatelessWidget {
  const _SalesBody({required this.data});

  final SalesInsights data;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TileGrid(
          tiles: [
            SoStatTile(
              key: const Key('tile_revenue'),
              label: context.l10n.dashRevenue,
              value: Formatters.compactVnd(data.totalSales),
            ),
            SoStatTile(
              key: const Key('tile_orders'),
              label: context.l10n.dashOrders,
              value: Formatters.number(data.totalOrders),
            ),
            SoStatTile(
              key: const Key('tile_aov'),
              label: context.l10n.dashAov,
              value: Formatters.compactVnd(data.averageOrderValue),
            ),
            SoStatTile(
              key: const Key('tile_refunds'),
              label: context.l10n.dashRefunds,
              value: Formatters.compactVnd(data.totalRefunds),
            ),
          ],
        ),
        _GroupHeader(title: context.l10n.dashDailyRevenue),
        SalesLineChart(points: data.chart),
        _GroupHeader(title: context.l10n.dashByMarketplace),
        for (final (i, p) in Platform.values.indexed) ...[
          if (i > 0) const SizedBox(height: SoSpace.cardGap),
          ChannelInsightsCard(
            key: Key('channel_${p.name}'),
            platform: p,
            channel: data.channel(p),
            canConnect: true,
          ),
        ],
        _GroupHeader(title: context.l10n.dashTopProducts),
        TopProductsList(products: topProducts(data)),
      ],
    );
  }
}

class _SalesSkeleton extends StatelessWidget {
  const _SalesSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget tile() => Container(
      height: 96,
      padding: SoSpace.card,
      decoration: SoShape.card(context.soColors),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SoSkeleton(width: 80, height: 12),
          SizedBox(height: SoSpace.s12),
          SoSkeleton(width: 48, height: 28),
        ],
      ),
    );
    return Column(
      key: const Key('insights_loading'),
      children: [
        _TileGrid(tiles: [tile(), tile(), tile(), tile()]),
        const SizedBox(height: SoSpace.group),
        const SoSkeleton(height: 180, radius: SoRadius.lg),
      ],
    );
  }
}

/// Lưới 2 cột các ô chỉ số. Hai ô cùng hàng cao bằng nhau.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += 2) ...[
          if (i > 0) const SizedBox(height: SoSpace.cardGap),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[i]),
                const SizedBox(width: SoSpace.cardGap),
                Expanded(
                  child: i + 1 < tiles.length
                      ? tiles[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.title,
    this.actionLabel,
    this.actionKey,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final Key? actionKey;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: SoSpace.group, bottom: SoSpace.s8),
      child: SizedBox(
        height: SoSize.controlSmall,
        child: Row(
          children: [
            Expanded(child: Text(title, style: context.soText.title3)),
            if (actionLabel != null)
              TextButton(
                key: actionKey,
                onPressed: onAction,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, SoSize.controlSmall),
                  padding: const EdgeInsets.symmetric(horizontal: SoSpace.s8),
                ),
                child: Text(actionLabel!),
              ),
          ],
        ),
      ),
    );
  }
}

/// 3 đơn Chờ xử lý mới nhất, từ [dashboardOrdersProvider] (API đơn hàng).
class _PendingOrders extends ConsumerWidget {
  const _PendingOrders();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(dashboardOrdersProvider)) {
      AsyncData(:final value) => () {
        final pending =
            value.items.where((o) => o.status == OrderStatus.pending).toList()
              ..sort(
                (a, b) => (b.createdAt ?? DateTime(0)).compareTo(
                  a.createdAt ?? DateTime(0),
                ),
              );
        if (pending.isEmpty) {
          return SoListGroup(
            children: [
              Padding(
                padding: SoSpace.card,
                child: Text(context.l10n.dashNoPendingOrders),
              ),
            ],
          );
        }
        return SoListGroup(
          children: [
            for (final order in pending.take(3))
              OrderRow(
                key: Key('pending_order_${order.id}'),
                order: order,
                onTap: () =>
                    context.push(Routes.merchantOrderDetail, extra: order),
              ),
          ],
        );
      }(),
      AsyncError(:final error) => SoListGroup(
        children: [
          SoEmptyState.error(
            title: context.l10n.ordersLoadFailed,
            message: AsyncValueView.errorMessage(error),
            onAction: () => ref.invalidate(dashboardOrdersProvider),
          ),
        ],
      ),
      _ => const SoListGroup(children: [SoSkeletonList(count: 3)]),
    };
  }
}

class _AiAlerts extends StatelessWidget {
  const _AiAlerts({required this.alerts});

  final List<AiAlert> alerts;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    if (alerts.isEmpty) {
      return SoListGroup(
        children: [
          Padding(
            padding: SoSpace.card,
            child: Text(context.l10n.dashNoAlerts),
          ),
        ],
      );
    }
    return SoListGroup(
      children: [
        for (final a in alerts)
          InkWell(
            onTap: () => context.push(Routes.merchantAi),
            child: Padding(
              padding: SoSpace.card,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(switch (a.type) {
                    AiAlertType.lowStock => LucideIcons.package,
                    AiAlertType.priceAnomaly => LucideIcons.tag,
                    AiAlertType.demandSpike => LucideIcons.trendingUp,
                  }, color: c.ink2),
                  const SizedBox(width: SoSpace.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                a.title,
                                style: context.textTheme.titleMedium,
                              ),
                            ),
                            const SizedBox(width: SoSpace.s8),
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: SoAiLabel(),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          a.detail,
                          style: context.textTheme.bodyMedium?.copyWith(
                            color: c.ink2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../account/presentation/account_providers.dart';
import '../../inventory/domain/inventory_item.dart';
import '../../inventory/presentation/inventory_providers.dart';
import '../../order_hub/domain/hub_order.dart';
import '../../order_hub/presentation/order_hub_providers.dart';
import '../../returns/domain/shopee_return.dart';
import '../../returns/presentation/returns_providers.dart';
import '../../sales_calendar/domain/sales_calendar.dart';
import '../../sales_calendar/presentation/calendar_event_sheet.dart';
import '../../sales_calendar/presentation/sales_calendar_providers.dart';
import '../../shop_health/domain/shop_health.dart';
import '../../shop_health/presentation/shop_health_providers.dart';
import '../../shop_health/presentation/shop_health_screen.dart';
import '../../store_profile/presentation/store_profile_providers.dart';
import '../domain/sales_insights.dart';
import 'dashboard_charts.dart';
import 'dashboard_providers.dart';

/// Tiêu đề một khối của Tổng quan, có nút phụ bên phải.
class DashGroupHeader extends StatelessWidget {
  const DashGroupHeader({
    super.key,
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
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: SoSize.controlSmall),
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

/// Lưới 2 cột các ô chỉ số. Hai ô cùng hàng cao bằng nhau.
class DashTileGrid extends StatelessWidget {
  const DashTileGrid({super.key, required this.tiles});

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

/// Khối 1: lời chào theo giờ + tên cửa hàng, logo gian hàng nếu có
/// (`GET /tenants/me`, mọi role Merchant). Lỗi tải thì chỉ bớt tên / logo.
class DashGreeting extends ConsumerWidget {
  const DashGreeting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.soColors;
    final store = ref.watch(storeProfileProvider).value;
    final account = ref.watch(accountProfileProvider).value;
    final hour = ref.watch(clockProvider)().hour;
    final greeting = switch (hour) {
      < 11 => l10n.dashGreetMorning,
      < 14 => l10n.dashGreetNoon,
      < 18 => l10n.dashGreetAfternoon,
      _ => l10n.dashGreetEvening,
    };
    final name = account?.fullName?.trim();
    final shop = store?.storefront.storeName.trim().isNotEmpty == true
        ? store!.storefront.storeName.trim()
        : account?.storeName;
    final logo = store?.storefront.logoUrl.trim() ?? '';
    return Row(
      key: const Key('dash_greeting'),
      children: [
        if (logo.isNotEmpty)
          SoProductImage(
            key: const Key('dash_store_logo'),
            url: logo,
            size: 48,
            borderRadius: SoRadius.mdAll,
            semanticLabel: shop,
          )
        else
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: c.brandTint,
              borderRadius: SoRadius.mdAll,
            ),
            child: Icon(LucideIcons.store, color: c.brand),
          ),
        const SizedBox(width: SoSpace.s12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name == null || name.isEmpty
                    ? greeting
                    : l10n.dashGreetNamed(greeting, name),
                style: context.soText.title3,
              ),
              if (shop != null && shop.isNotEmpty)
                Text(
                  shop,
                  key: const Key('dash_store_name'),
                  style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Khối 2 "Cần xử lý ngay": 4 ô, mỗi ô tải riêng từ provider của màn đích
/// (Trung tâm đơn hàng Shopee, Trả hàng, Tồn kho), bấm là mở đúng màn đã lọc
/// sẵn. Cả 4 đã tải và đều 0 → một dòng "Mọi thứ đã xong".
class DashActionNow extends ConsumerWidget {
  const DashActionNow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final now = ref.watch(clockProvider)();
    final hub = ref.watch(hubListProvider(Platform.shopee));
    final returns = ref.watch(returnsListProvider);
    final stock = ref.watch(inventoryListProvider);

    final hubReady = !hub.loading && hub.error == null;
    final hubCounts = hubReady
        ? HubRules.counts(hub.orders, now: now, statusCounts: hub.statusCounts)
        : null;
    final returnsReady = !returns.loading && returns.error == null;
    final needAction = returnsReady
        ? ReturnRules.counts(returns.returns, now)[ReturnStage.needAction]!
        : null;
    final low = stock.hasValue && !stock.isLoading
        ? stock.value!.where((i) => i.level != StockLevel.ok).length
        : null;
    final stockFailed = stock.hasError && !stock.isLoading;

    final prepare = hubCounts?[HubStage.toPrepare];
    final cancel = hubCounts?[HubStage.cancelRequest];
    final allDone = [prepare, cancel, needAction, low].every((n) => n == 0);

    void openHub(HubStage stage, {bool toReturns = false}) {
      ref.read(orderHubIntentProvider.notifier).set((
        returns: toReturns,
        platform: Platform.shopee,
        stage: stage,
        returnStage: ReturnStage.needAction,
      ));
      context.go(Routes.merchantOrders);
    }

    Widget tile({
      required String key,
      required String label,
      required int? value,
      required bool failed,
      required VoidCallback onRetry,
      required VoidCallback onOpen,
      String suffix = '',
    }) => SoStatTile(
      key: Key(key),
      label: label,
      value: failed || value == null ? '—' : '$value$suffix',
      note: failed ? l10n.dashActRetry : null,
      attention: (value ?? 0) > 0,
      onTap: failed ? onRetry : onOpen,
    );

    void retryHub() =>
        ref.read(hubListProvider(Platform.shopee).notifier).refresh();

    return Column(
      key: const Key('dash_action_now'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DashGroupHeader(title: l10n.dashActNow),
        if (allDone)
          SoListGroup(
            key: const Key('dash_all_done'),
            children: [
              SoListRow(
                icon: LucideIcons.circleCheck,
                title: l10n.dashAllDone,
                subtitle: l10n.dashAllDoneHint,
              ),
            ],
          )
        else
          DashTileGrid(
            tiles: [
              tile(
                key: 'act_prepare',
                label: l10n.dashActPrepare,
                value: prepare,
                failed: hub.error != null && !hub.loading,
                onRetry: retryHub,
                onOpen: () => openHub(HubStage.toPrepare),
              ),
              tile(
                key: 'act_cancel',
                label: l10n.dashActCancel,
                value: cancel,
                failed: hub.error != null && !hub.loading,
                onRetry: retryHub,
                onOpen: () => openHub(HubStage.cancelRequest),
              ),
              tile(
                key: 'act_returns',
                label: l10n.dashActReturns,
                value: needAction,
                // Trang đầu chưa phải tất cả yêu cầu: ghi "N+".
                suffix: returns.more && (needAction ?? 0) > 0 ? '+' : '',
                failed: returns.error != null && !returns.loading,
                onRetry: () => ref.read(returnsListProvider.notifier).refresh(),
                onOpen: () => openHub(HubStage.all, toReturns: true),
              ),
              tile(
                key: 'act_low_stock',
                label: l10n.dashActLowStock,
                value: low,
                failed: stockFailed,
                onRetry: () => reloadInventory(ref),
                onOpen: () {
                  ref
                      .read(inventoryFilterIntentProvider.notifier)
                      .set(InventoryFilter.attention);
                  context.go(Routes.merchantInventory);
                },
              ),
            ],
          ),
      ],
    );
  }
}

/// Khối 3 "Sắp tới": sự kiện gần nhất của Lịch bán hàng (M-71), bấm mở chi
/// tiết sự kiện.
class DashUpcoming extends ConsumerWidget {
  const DashUpcoming({super.key});

  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    CalendarEvent e,
  ) async {
    final result = await showCalendarEventSheet(context, e);
    if (result == null || !context.mounted) return;
    ref.invalidate(calendarMonthProvider);
    if (result.message case final m?) showSoToast(context, m);
    if (result.edit) unawaited(context.push(Routes.merchantSalesCalendar));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.soColors;
    final async = ref.watch(nextCalendarEventProvider);
    final now = ref.watch(clockProvider)();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DashGroupHeader(
          title: l10n.dashUpcoming,
          actionLabel: l10n.dashSeeCalendar,
          actionKey: const Key('dash_see_calendar'),
          onAction: () => context.push(Routes.merchantSalesCalendar),
        ),
        switch (async) {
          AsyncValue(:final error?) when !async.isLoading => SoListGroup(
            children: [
              SoEmptyState.error(
                key: const Key('dash_upcoming_error'),
                title: l10n.dashUpcomingLoadFailed,
                message: AsyncValueView.errorMessage(error),
                actionLabel: l10n.retry,
                onAction: () => ref
                  ..invalidate(calendarMonthProvider)
                  ..invalidate(nextCalendarEventProvider),
              ),
            ],
          ),
          AsyncValue(hasValue: true, :final value) when !async.isLoading =>
            value == null
                ? SoListGroup(
                    key: const Key('dash_upcoming_none'),
                    children: [
                      Padding(
                        padding: SoSpace.card,
                        child: Text(l10n.dashNoUpcoming),
                      ),
                    ],
                  )
                : SoListGroup(
                    children: [
                      InkWell(
                        key: const Key('dash_upcoming_event'),
                        onTap: () => _open(context, ref, value),
                        child: Padding(
                          padding: SoSpace.card,
                          child: Row(
                            children: [
                              Icon(LucideIcons.calendarDays, color: c.ink2),
                              const SizedBox(width: SoSpace.s12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      value.name,
                                      style: context.textTheme.titleMedium,
                                    ),
                                    Text(
                                      CalendarRules.day(value.startDate) ==
                                              CalendarRules.day(value.endDate)
                                          ? Formatters.date(value.startDate)
                                          : '${Formatters.date(value.startDate)}'
                                                ' – ${Formatters.date(value.endDate)}',
                                      style: context.textTheme.bodySmall
                                          ?.copyWith(color: c.ink2),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: SoSpace.s8),
                              _CountdownTag(
                                days: CalendarRules.daysUntil(value, now),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
          _ => const SoListGroup(children: [SoSkeletonList(count: 1)]),
        },
      ],
    );
  }
}

class _CountdownTag extends StatelessWidget {
  const _CountdownTag({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SoStatusTag(
      key: const Key('dash_upcoming_countdown'),
      label: switch (days) {
        < 0 => l10n.dashOngoing,
        0 => l10n.dashStartsToday,
        _ => l10n.dashDaysLeft(days),
      },
      status: days <= 7 ? SoStatus.warning : SoStatus.info,
    );
  }
}

/// Khối 4 (Tenant Admin) "Doanh thu": hôm nay + doanh thu kỳ 7/30/90 ngày,
/// biểu đồ 2 sàn, top 5 bán chạy. Ô hôm nay và phần theo kỳ lỗi riêng.
class DashRevenue extends ConsumerWidget {
  const DashRevenue({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final period = ref.watch(insightsPeriodProvider);
    final async = ref.watch(salesInsightsProvider);
    final today = ref.watch(todayRevenueProvider);
    // Đổi kỳ: giữ số cũ (mờ đi) tới khi có số mới.
    final data = async.value;
    final failed = async.hasError && !async.isLoading;
    final todayFailed = today.hasError && !today.isLoading;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DashGroupHeader(title: l10n.dashRevenue),
        SoSegmented<InsightsPeriod>(
          key: const Key('insights_period'),
          segments: [
            for (final p in InsightsPeriod.values)
              SoSegment(value: p, label: p.label),
          ],
          selected: period,
          onChanged: (p) => ref.read(insightsPeriodProvider.notifier).select(p),
        ),
        if (data?.periodLabel case final label? when !failed) ...[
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
        DashTileGrid(
          tiles: [
            SoStatTile(
              key: const Key('tile_revenue_today'),
              label: l10n.dashRevenueToday,
              highlighted: true,
              value: todayFailed || !today.hasValue
                  ? '—'
                  : Formatters.compactVnd(today.value),
              note: todayFailed ? l10n.dashActRetry : null,
              onTap: todayFailed
                  ? () => ref.invalidate(todayRevenueProvider)
                  : null,
            ),
            SoStatTile(
              key: const Key('tile_revenue'),
              label: l10n.dashPeriodRevenue,
              value: data == null || failed
                  ? '—'
                  : Formatters.compactVnd(data.totalSales),
              note: data?.totalOrders == null || failed
                  ? null
                  : l10n.dashOrdersCount(data!.totalOrders!),
            ),
          ],
        ),
        if (failed) ...[
          const SizedBox(height: SoSpace.cardGap),
          SoListGroup(
            children: [
              SoEmptyState.error(
                key: const Key('insights_error'),
                title: l10n.dashRevenueLoadFailed,
                message: AsyncValueView.errorMessage(async.error!),
                actionLabel: l10n.retry,
                onAction: () => ref.invalidate(salesInsightsProvider),
              ),
            ],
          ),
        ] else if (data == null)
          const Padding(
            key: Key('insights_loading'),
            padding: EdgeInsets.only(top: SoSpace.cardGap),
            child: SoSkeleton(height: 180, radius: SoRadius.lg),
          )
        else
          AnimatedOpacity(
            opacity: async.isLoading ? 0.5 : 1,
            duration: const Duration(milliseconds: 150),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: SoSpace.cardGap),
                SalesLineChart(points: data.chart),
                DashGroupHeader(title: l10n.dashTopProducts),
                TopProductsList(products: topProducts(data)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Khối 4 bản Manager: top 5 bán chạy theo **số lượng**, chọn kỳ 7/30/90
/// ngày; không có số tiền (`GET /ai/insights/sales`, BE cho MANAGER, chỉ
/// dùng `units`). Không gọi doanh thu hôm nay.
class DashTopSellers extends ConsumerWidget {
  const DashTopSellers({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final period = ref.watch(insightsPeriodProvider);
    final async = ref.watch(salesInsightsProvider);
    final data = async.value;
    final failed = async.hasError && !async.isLoading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DashGroupHeader(title: l10n.dashTopByUnits),
        SoSegmented<InsightsPeriod>(
          key: const Key('insights_period'),
          segments: [
            for (final p in InsightsPeriod.values)
              SoSegment(value: p, label: p.label),
          ],
          selected: period,
          onChanged: (p) => ref.read(insightsPeriodProvider.notifier).select(p),
        ),
        if (data?.periodLabel case final label? when !failed) ...[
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
                title: l10n.dashTopLoadFailed,
                message: AsyncValueView.errorMessage(async.error!),
                actionLabel: l10n.retry,
                onAction: () => ref.invalidate(salesInsightsProvider),
              ),
            ],
          )
        else if (data == null)
          const SoListGroup(
            key: Key('insights_loading'),
            children: [SoSkeletonList(count: 3)],
          )
        else
          AnimatedOpacity(
            opacity: async.isLoading ? 0.5 : 1,
            duration: const Duration(milliseconds: 150),
            child: TopProductsList(
              products: topProductsByUnits(data),
              showSales: false,
            ),
          ),
      ],
    );
  }
}

/// Khối 5 "Sức khỏe gian hàng": "N chỉ số cần chú ý" + tối đa 3 chỉ số nặng
/// nhất (logic M-70, web không có điểm tổng), bấm mở M-70.
class DashHealth extends ConsumerWidget {
  const DashHealth({super.key});

  static const maxShown = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(shopHealthProvider);
    void open() => context.push(Routes.merchantShopHealth);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DashGroupHeader(
          title: l10n.dashHealth,
          actionLabel: l10n.dashDetails,
          actionKey: const Key('dash_health_details'),
          onAction: open,
        ),
        switch (async) {
          AsyncValue(:final error?) when !async.isLoading => SoListGroup(
            children: [
              SoEmptyState.error(
                key: const Key('dash_health_error'),
                title: l10n.dashHealthLoadFailed,
                message: AsyncValueView.errorMessage(error),
                actionLabel: l10n.retry,
                onAction: () => ref.invalidate(shopHealthProvider),
              ),
            ],
          ),
          AsyncValue(:final value?) when !async.isLoading => _HealthSummary(
            health: value,
            onTap: open,
          ),
          _ => const SoListGroup(children: [SoSkeletonList(count: 2)]),
        },
      ],
    );
  }
}

class _HealthSummary extends StatelessWidget {
  const _HealthSummary({required this.health, required this.onTap});

  final ShopHealth health;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final attention = [
      for (final r in HealthRules.readings(health))
        if (r.needsAttention) r,
    ];
    return SoListGroup(
      children: [
        InkWell(
          key: const Key('dash_health'),
          onTap: onTap,
          child: Padding(
            padding: SoSpace.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  attention.isEmpty
                      ? l10n.healthAllGood
                      : l10n.healthAttentionCount(attention.length),
                  key: const Key('dash_health_summary'),
                  style: context.textTheme.titleMedium,
                ),
                for (final r in attention.take(DashHealth.maxShown)) ...[
                  const SizedBox(height: SoSpace.s8),
                  Row(
                    key: Key('dash_health_${r.check.name}'),
                    children: [
                      Expanded(
                        child: Text(
                          healthCheckTitle(l10n, r.check),
                          style: context.textTheme.bodyMedium,
                        ),
                      ),
                      const SizedBox(width: SoSpace.s8),
                      Text(
                        healthValueText(l10n, health, r.check),
                        style: context.soText.metricSm.copyWith(
                          color: r.tone.color(context.soColors),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Kéo để tải lại cả màn Tổng quan (Tenant Admin): mọi khối cùng tải lại,
/// khối nào lỗi thì chỉ khối đó báo lỗi.
Future<void> refreshDashboard(WidgetRef ref, {bool withRevenue = true}) async {
  ref
    ..invalidate(storeProfileProvider)
    ..invalidate(accountProfileProvider)
    ..invalidate(calendarMonthProvider)
    ..invalidate(nextCalendarEventProvider)
    ..invalidate(shopHealthProvider);
  reloadInventory(ref);
  if (withRevenue) {
    ref
      ..invalidate(salesInsightsProvider)
      ..invalidate(todayRevenueProvider);
  } else {
    ref.invalidate(salesInsightsProvider);
  }
  Future<void> quiet(Future<Object?> f) => f.then((_) {}, onError: (_) {});
  await Future.wait([
    quiet(ref.read(hubListProvider(Platform.shopee).notifier).refresh()),
    quiet(ref.read(returnsListProvider.notifier).refresh()),
    quiet(ref.read(inventoryListProvider.future)),
    quiet(ref.read(nextCalendarEventProvider.future)),
    quiet(ref.read(shopHealthProvider.future)),
    quiet(ref.read(salesInsightsProvider.future)),
  ]);
}

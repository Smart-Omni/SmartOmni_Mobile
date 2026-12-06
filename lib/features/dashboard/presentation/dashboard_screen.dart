import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/clock.dart';
import '../../../core/widgets/state_views.dart';
import '../../account/presentation/account_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../inventory/domain/inventory_item.dart';
import '../../inventory/presentation/inventory_providers.dart';
import '../../orders/domain/order.dart';
import '../../orders/presentation/order_ui.dart';
import '../data/dashboard_data.dart';
import '../domain/today_counts.dart';
import 'dashboard_blocks.dart';
import 'dashboard_providers.dart';
import '../../../l10n/l10n.dart';

/// M-10 Tổng quan của Merchant.
/// - Tenant Admin ("Tổng quan cửa hàng"), ưu tiên việc cần làm, từ trên
///   xuống: lời chào + cửa hàng, "Cần xử lý ngay" (4 ô mở đúng màn đã lọc),
///   "Sắp tới" (Lịch bán hàng), Doanh thu (hôm nay, kỳ 7/30/90, biểu đồ 2
///   sàn, top 5), Sức khỏe gian hàng. Mỗi khối dùng lại provider của màn
///   gốc (PR 4–8) và tải / lỗi riêng.
/// - Staff ("Việc hôm nay"): bản cũ (đổi ở Phase 2).
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(currentRoleProvider);
    final isAdmin = role == UserRole.tenantAdmin;
    final shopName = ref.watch(accountProfileProvider).value?.storeName;
    final allMock = ref.watch(dashboardAllMockProvider);

    return SoScaffold(
      appBar: SoAppBar.root(
        title: isAdmin
            ? context.l10n.dashTitleAdmin
            : context.l10n.dashTitleStaff,
        subtitle: [?shopName, ?role?.label].join(' · '),
      ),
      onRefresh: () => isAdmin ? refreshDashboard(ref) : _refreshStaff(ref),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (allMock) ...[
                SoMockBanner(message: context.l10n.dashMockNote),
                const SizedBox(height: SoSpace.s16),
              ],
              if (isAdmin) ...const [
                DashGreeting(),
                DashActionNow(),
                DashUpcoming(),
                DashRevenue(),
                DashHealth(),
              ] else ...[
                const _TodayTiles(),
                DashGroupHeader(
                  title: context.l10n.dashOrdersToHandle,
                  actionLabel: context.l10n.seeAll,
                  actionKey: const Key('pending_see_all'),
                  onAction: () => context.go(Routes.merchantOrders),
                ),
                const _PendingOrders(),
                DashGroupHeader(title: context.l10n.dashAiAlerts),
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
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _refreshStaff(WidgetRef ref) async {
    ref
      ..invalidate(dashboardOrdersProvider)
      ..invalidate(inventoryListProvider);
    try {
      await ref.read(dashboardOrdersProvider.future);
    } catch (_) {
      // Lỗi hiện ở từng phần của màn.
    }
  }
}

/// Ô việc hôm nay: Đơn hôm nay, Chờ xử lý, Chờ giao, SKU sắp hết. Admin:
/// ô "Doanh thu hôm nay" (thẻ kính) thay ô Chờ giao (DESIGN.md M-10 Admin).
class _TodayTiles extends ConsumerWidget {
  const _TodayTiles();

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

    return DashTileGrid(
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

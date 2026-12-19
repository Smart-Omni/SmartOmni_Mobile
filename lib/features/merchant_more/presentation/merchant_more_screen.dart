import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../l10n/l10n.dart';
import '../../account/presentation/account_widgets.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../inbox/presentation/inbox_providers.dart';
import '../../marketplace/domain/marketplace_connection.dart';
import '../../marketplace/presentation/marketplace_providers.dart';
import '../../marketplace/presentation/marketplace_screen.dart';
import '../domain/more_menu.dart';

/// M-50 tab "Thêm" của Merchant, chia nhóm như menu web portal: thẻ hồ sơ
/// (bấm mở A-40), Phân tích, Chăm sóc khách, Cửa hàng (chỉ Tenant Admin),
/// Khác. Ai thấy mục nào: `moreMenuFor` (domain/more_menu.dart).
class MerchantMoreScreen extends ConsumerWidget {
  const MerchantMoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(currentRoleProvider) ?? UserRole.staff;
    return SoScaffold(
      appBar: SoAppBar.root(title: context.l10n.moreTitle),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              const ProfileCard(),
              for (final (group, items) in moreMenuFor(role)) ...[
                GroupTitle(_groupTitle(context, group)),
                SoListGroup(
                  key: Key('more_group_${group.name}'),
                  children: [
                    for (final item in items)
                      if (item != MoreItem.logout) ?_row(context, item),
                  ],
                ),
                if (items.contains(MoreItem.logout)) ...[
                  const SizedBox(height: SoSpace.group),
                  const SoListGroup(children: [LogoutRow()]),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  static String _groupTitle(BuildContext context, MoreGroup group) {
    final l10n = context.l10n;
    return switch (group) {
      MoreGroup.analytics => l10n.moreGroupAnalytics,
      MoreGroup.customerCare => l10n.moreGroupCustomerCare,
      MoreGroup.store => l10n.moreGroupStore,
      MoreGroup.other => l10n.moreGroupOther,
    };
  }

  /// Hàng của [item]; `null` với mục chưa có màn (cờ tắt nên không tới đây).
  static Widget? _row(BuildContext context, MoreItem item) {
    final l10n = context.l10n;
    SoListRow link(
      String key,
      IconData icon,
      String title,
      String route, {
      String? subtitle,
      Widget? trailing,
    }) => SoListRow(
      key: Key(key),
      icon: icon,
      title: title,
      subtitle: subtitle,
      trailing: trailing,
      onTap: () => context.push(route),
    );
    return switch (item) {
      // Doanh thu nằm ở M-10 bản Admin (doanh thu theo kỳ, theo sàn, top SP).
      MoreItem.revenue => SoListRow(
        key: const Key('menu_revenue'),
        icon: LucideIcons.chartColumn,
        title: l10n.moreRevenue,
        subtitle: l10n.moreRevenueSubtitle,
        onTap: () => context.go(Routes.merchantDashboard),
      ),
      MoreItem.aiForecast => link(
        'menu_ai',
        LucideIcons.chartLine,
        l10n.aiForecastTitle,
        Routes.merchantAi,
        subtitle: l10n.moreForecastSubtitle,
        trailing: const SoAiLabel(),
      ),
      MoreItem.storeHealth => link(
        'menu_shop_health',
        LucideIcons.heartPulse,
        l10n.moreStoreHealth,
        Routes.merchantShopHealth,
        subtitle: l10n.moreStoreHealthSubtitle,
      ),
      MoreItem.salesCalendar => link(
        'menu_sales_calendar',
        LucideIcons.calendarDays,
        l10n.moreSalesCalendar,
        Routes.merchantSalesCalendar,
        subtitle: l10n.moreSalesCalendarSubtitle,
      ),
      MoreItem.inbox => const _InboxRow(),
      // M-82: BE cho cả Tenant Admin và Manager (như web).
      MoreItem.customers => link(
        'menu_customers',
        LucideIcons.contactRound,
        l10n.custTitle,
        Routes.merchantCustomers,
        subtitle: l10n.moreCustomersSubtitle,
      ),
      MoreItem.loyaltyTiers => link(
        'menu_loyalty_tiers',
        LucideIcons.ticket,
        l10n.tiersTitle,
        Routes.merchantLoyaltyTiers,
        subtitle: l10n.moreTiersSubtitle,
      ),
      MoreItem.storeProfile => link(
        'menu_store_profile',
        LucideIcons.store,
        l10n.storeProfileTitle,
        Routes.merchantStoreProfile,
      ),
      MoreItem.marketplace => const _MarketplaceRow(),
      MoreItem.staff => link(
        'menu_staff',
        LucideIcons.users,
        l10n.moreStaff,
        Routes.merchantStaff,
      ),
      MoreItem.subscription => link(
        'menu_subscription',
        LucideIcons.badgeCheck,
        l10n.moreSubscription,
        Routes.merchantSubscription,
      ),
      // T-50: BE cho cả Tenant Admin và Manager.
      MoreItem.support => link(
        'menu_support',
        LucideIcons.lifeBuoy,
        l10n.moreSupport,
        Routes.merchantSupport,
      ),
      MoreItem.language => const LanguageRow(),
      // M-80: BE cho cả Tenant Admin và Manager (như web).
      MoreItem.platformVouchers => link(
        'menu_vouchers',
        LucideIcons.tickets,
        l10n.vchTitle,
        Routes.merchantVouchers,
        subtitle: l10n.moreVouchersSubtitle,
      ),
      // M-81: BE cho cả Tenant Admin và Manager (như web).
      MoreItem.voucherRequests => link(
        'menu_voucher_requests',
        LucideIcons.gift,
        l10n.vrTitle,
        Routes.merchantVoucherRequests,
        subtitle: l10n.moreVoucherRequestsSubtitle,
      ),
      // T-70: chỉ Tenant Admin (như web, dù BE cho cả Manager).
      MoreItem.tiktokReconciliation => link(
        'menu_settlements',
        LucideIcons.receipt,
        l10n.stlTitle,
        Routes.merchantSettlements,
        subtitle: l10n.moreSettlementsSubtitle,
      ),
      MoreItem.logout => null,
    };
  }
}

/// "Hộp thư CSKH" kèm số hội thoại chưa đọc → M-60.
class _InboxRow extends ConsumerWidget {
  const _InboxRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.soColors;
    final unread = ref.watch(inboxUnreadCountProvider);
    return SoListRow(
      key: const Key('menu_inbox'),
      icon: LucideIcons.messagesSquare,
      title: context.l10n.moreInbox,
      subtitle: context.l10n.moreInboxSubtitle,
      onTap: () => context.push(Routes.merchantInbox),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (unread != null && unread > 0)
            Text(
              '$unread',
              key: const Key('menu_inbox_unread'),
              semanticsLabel: context.l10n.moreUnread(unread),
              style: context.textTheme.bodySmall?.copyWith(
                color: c.ink2,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          const SizedBox(width: SoSpace.s4),
          Icon(
            LucideIcons.chevronRight,
            size: SoSize.iconSmall,
            color: c.muted,
          ),
        ],
      ),
    );
  }
}

/// "Kết nối sàn" kèm trạng thái của 2 sàn.
class _MarketplaceRow extends ConsumerWidget {
  const _MarketplaceRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.soColors;
    final connections = ref.watch(connectionsProvider);
    return Material(
      color: c.surface,
      child: InkWell(
        key: const Key('menu_marketplace'),
        onTap: () => context.push(Routes.merchantMarketplace),
        child: Padding(
          padding: SoSpace.card,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LucideIcons.link, color: c.ink2),
              const SizedBox(width: SoSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.connectMarketplace,
                      style: context.textTheme.titleMedium,
                    ),
                    const SizedBox(height: SoSpace.s8),
                    switch (connections) {
                      AsyncData(:final value) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final platform in Platform.values)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: SoSpace.s4,
                              ),
                              child: _PlatformStatus(
                                platform: platform,
                                status: connectionFor(value, platform)?.status,
                              ),
                            ),
                        ],
                      ),
                      AsyncError() => Text(
                        context.l10n.moreStatusLoadFailed,
                        style: context.textTheme.bodySmall,
                      ),
                      _ => const SoSkeleton(width: 160, height: 16),
                    },
                  ],
                ),
              ),
              const SizedBox(width: SoSpace.s12),
              Icon(
                LucideIcons.chevronRight,
                size: SoSize.iconSmall,
                color: c.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlatformStatus extends StatelessWidget {
  const _PlatformStatus({required this.platform, required this.status});

  final Platform platform;
  final ConnectionStatus? status;

  @override
  Widget build(BuildContext context) {
    final (label, tone) = status.tag;
    return Row(
      children: [
        Expanded(child: SoChannelTag(platform: platform)),
        SoStatusTag(
          key: Key('connection_${platform.name}'),
          label: label,
          status: tone,
        ),
      ],
    );
  }
}

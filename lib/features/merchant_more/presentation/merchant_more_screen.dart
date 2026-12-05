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

/// M-50 tab "Thêm" của Merchant: hồ sơ, Công cụ, Quản trị cửa hàng (chỉ
/// Tenant Admin), Đăng xuất.
class MerchantMoreScreen extends ConsumerWidget {
  const MerchantMoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(currentRoleProvider) == UserRole.tenantAdmin;
    return SoScaffold(
      appBar: SoAppBar.root(title: context.l10n.moreTitle),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              const ProfileCard(),
              GroupTitle(context.l10n.moreTools),
              SoListGroup(
                children: [
                  SoListRow(
                    key: const Key('menu_ai'),
                    icon: LucideIcons.chartLine,
                    title: context.l10n.aiForecastTitle,
                    subtitle: context.l10n.moreForecastSubtitle,
                    trailing: const SoAiLabel(),
                    onTap: () => context.push(Routes.merchantAi),
                  ),
                  const _InboxRow(),
                  // T-50: BE cho cả Tenant Admin và Manager.
                  SoListRow(
                    key: const Key('menu_support'),
                    icon: LucideIcons.lifeBuoy,
                    title: context.l10n.moreSupport,
                    onTap: () => context.push(Routes.merchantSupport),
                  ),
                  SoListRow(
                    icon: LucideIcons.undo2,
                    title: context.l10n.moreReturnsList,
                    comingSoon: true,
                  ),
                ],
              ),
              if (isAdmin) ...[
                GroupTitle(context.l10n.moreStoreAdmin),
                SoListGroup(
                  children: [
                    SoListRow(
                      key: const Key('menu_store_profile'),
                      icon: LucideIcons.store,
                      title: context.l10n.storeProfileTitle,
                      onTap: () => context.push(Routes.merchantStoreProfile),
                    ),
                    const _MarketplaceRow(),
                    SoListRow(
                      key: const Key('menu_staff'),
                      icon: LucideIcons.users,
                      title: context.l10n.moreStaff,
                      onTap: () => context.push(Routes.merchantStaff),
                    ),
                    SoListRow(
                      key: const Key('menu_loyalty_tiers'),
                      icon: LucideIcons.ticket,
                      title: context.l10n.tiersTitle,
                      subtitle: context.l10n.moreTiersSubtitle,
                      onTap: () => context.push(Routes.merchantLoyaltyTiers),
                    ),
                    SoListRow(
                      key: const Key('menu_subscription'),
                      icon: LucideIcons.badgeCheck,
                      title: context.l10n.moreSubscription,
                      onTap: () => context.push(Routes.merchantSubscription),
                    ),
                  ],
                ),
              ],
              GroupTitle(context.l10n.settingsGroup),
              const SoListGroup(children: [LanguageRow()]),
              const SizedBox(height: SoSpace.group),
              const SoListGroup(children: [LogoutRow()]),
            ],
          ),
        ),
      ],
    );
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

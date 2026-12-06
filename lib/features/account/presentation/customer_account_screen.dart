import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../customer_shop/presentation/shop_tier_badge.dart';
import '../../customer_shop/domain/customer_shop.dart';
import '../../customer_shop/presentation/customer_shop_providers.dart';
import '../../customer_shop/presentation/customer_shops_screen.dart';
import 'account_providers.dart';
import 'account_widgets.dart';
import 'change_password_sheet.dart';
import '../../../l10n/l10n.dart';

/// C-40 Tài khoản của khách (DESIGN.md mục 8b): thẻ hồ sơ, nhóm "Cửa hàng
/// đã tham gia" (+ Thêm), nhóm "Cài đặt", Đăng xuất.
class CustomerAccountScreen extends StatelessWidget {
  const CustomerAccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SoScaffold(
      appBar: SoAppBar.root(title: context.l10n.accountTitle),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              const _CustomerProfileCard(),
              const _JoinedShops(),
              GroupTitle(context.l10n.settingsGroup),
              SoListGroup(
                children: [
                  SoListRow(
                    key: const Key('account_edit_profile'),
                    icon: LucideIcons.pencil,
                    title: context.l10n.accountEditProfile,
                    onTap: () => context.push(Routes.customerProfile),
                  ),
                  const _ChangePasswordRow(),
                  const LanguageRow(),
                  SoListRow(
                    icon: LucideIcons.fileText,
                    title: context.l10n.accountTerms,
                    comingSoon: true,
                  ),
                ],
              ),
              const SizedBox(height: SoSpace.group),
              const SoListGroup(children: [LogoutRow()]),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChangePasswordRow extends StatelessWidget {
  const _ChangePasswordRow();

  @override
  Widget build(BuildContext context) => SoListRow(
    key: const Key('account_change_password'),
    icon: LucideIcons.lock,
    title: context.l10n.changePassword,
    onTap: () => showChangePasswordSheet(context),
  );
}

/// Thẻ hồ sơ của khách: ô chữ cái tròn, họ tên, email (`users/me`). Hồ sơ
/// chưa tải xong thì dùng tạm dữ liệu trong phiên.
class _CustomerProfileCard extends ConsumerWidget {
  const _CustomerProfileCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.soColors;
    final session = ref.watch(currentSessionProvider);
    final profile = ref.watch(accountProfileProvider).value;
    final email = profile?.email ?? session?.email ?? '';
    final name = profile?.fullName ?? session?.fullName;
    final title = name ?? email;
    return Container(
      decoration: SoShape.card(c),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('customer_profile'),
          onTap: () => context.push(Routes.customerProfile),
          child: Padding(
            padding: SoSpace.card,
            child: Row(
              children: [
                ProfileAvatar(name: title, url: profile?.avatar, size: 56),
                const SizedBox(width: SoSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        key: const Key('customer_profile_name'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.titleMedium,
                      ),
                      if (name != null)
                        Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: SoSpace.s8),
                Icon(
                  LucideIcons.chevronRight,
                  size: SoSize.iconSmall,
                  color: c.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Nhóm "Cửa hàng đã tham gia": nút Thêm mở sheet thêm cửa hàng; chạm một
/// cửa hàng mở C-00.
class _JoinedShops extends ConsumerWidget {
  const _JoinedShops();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.soColors;
    final async = ref.watch(myShopsProvider);
    final shops = async.value;

    final Widget body;
    if (shops == null && async.hasError) {
      body = SoEmptyState.error(
        title: context.l10n.accountShopsLoadFailed,
        onAction: () => ref.invalidate(myShopsProvider),
      );
    } else if (shops == null) {
      body = const SoListGroup(children: [SoSkeletonList(count: 2)]);
    } else if (shops.isEmpty) {
      body = Container(
        padding: SoSpace.card,
        decoration: SoShape.card(c),
        child: Text(
          context.l10n.accountNoShops,
          style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
        ),
      );
    } else {
      body = Container(
        clipBehavior: Clip.antiAlias,
        decoration: SoShape.card(c),
        child: Column(
          children: [
            for (final (i, shop) in shops.indexed) ...[
              if (i > 0) const Divider(indent: SoSpace.s16),
              _ShopRow(shop: shop),
            ],
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            top: SoSpace.group,
            bottom: SoSpace.s8,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.accountJoinedShops,
                  style: context.soText.title3,
                ),
              ),
              SoButton.ghost(
                key: const Key('account_add_shop'),
                label: context.l10n.accountAddShop,
                icon: LucideIcons.plus,
                size: SoButtonSize.small,
                onPressed: () => showAddShopSheet(context),
              ),
            ],
          ),
        ),
        body,
      ],
    );
  }
}

class _ShopRow extends StatelessWidget {
  const _ShopRow({required this.shop});

  final CustomerShop shop;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Material(
      color: c.surface,
      child: InkWell(
        key: Key('account_shop_${shop.tenantId}'),
        onTap: () => context.push(Routes.customerShops),
        child: Padding(
          padding: SoSpace.card,
          child: Row(
            children: [
              SoShopLogo(name: shop.name, logoUrl: shop.logoUrl),
              const SizedBox(width: SoSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shop.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.titleMedium,
                    ),
                    Text(
                      context.l10n.pointsCount(shop.points),
                      style: context.textTheme.bodySmall?.copyWith(
                        color: c.ink2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: SoSpace.s8),
              ShopTierBadge(shop: shop),
            ],
          ),
        ),
      ),
    );
  }
}

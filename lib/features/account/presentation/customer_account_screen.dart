import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../loyalty/presentation/loyalty_providers.dart';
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
              const _ShopIdentity(),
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

/// Mã thành viên (nút sao chép) và công tắc "Cho cửa hàng xem email và
/// SĐT" tại cửa hàng đang xem (`/loyalty/me`, BE V39). Chưa có cửa hàng hoặc
/// chưa tải được hồ sơ điểm thì ẩn.
class _ShopIdentity extends ConsumerStatefulWidget {
  const _ShopIdentity();

  @override
  ConsumerState<_ShopIdentity> createState() => _ShopIdentityState();
}

class _ShopIdentityState extends ConsumerState<_ShopIdentity> {
  /// Giá trị đang gửi lên BE; `null` = theo hồ sơ.
  bool? _pending;

  Future<void> _setConsent(int tenantId, bool granted) async {
    setState(() => _pending = granted);
    try {
      await ref
          .read(loyaltyRepositoryProvider)
          .setContactConsent(tenantId: tenantId, granted: granted);
      ref.invalidate(loyaltySummaryProvider);
      await ref.read(loyaltySummaryProvider.future);
    } catch (_) {
      if (mounted) showSoToast(context, context.l10n.contactConsentFailed);
    } finally {
      // Lỗi: công tắc trả về giá trị cũ của hồ sơ.
      if (mounted) setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shop = ref.watch(currentShopProvider).value;
    final summary = ref.watch(loyaltySummaryProvider).value;
    if (shop == null || summary == null) return const SizedBox.shrink();
    final code = summary.memberCode;
    final consent = _pending ?? summary.contactConsent;
    return Padding(
      padding: const EdgeInsets.only(top: SoSpace.group),
      child: SoListGroup(
        children: [
          if (code != null)
            SoListRow(
              key: const Key('member_code'),
              icon: LucideIcons.idCard,
              title: context.l10n.memberCodeLabel,
              subtitle: code,
              trailing: IconButton(
                key: const Key('member_code_copy'),
                tooltip: context.l10n.copy,
                icon: const Icon(LucideIcons.copy, size: SoSize.iconSmall),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (context.mounted) {
                    showSoToast(context, context.l10n.copied(code));
                  }
                },
              ),
            ),
          SoListRow(
            key: const Key('contact_consent'),
            icon: LucideIcons.contact,
            title: context.l10n.contactConsentTitle,
            subtitle: context.l10n.contactConsentShop(shop.name),
            trailing: Switch(
              key: const Key('contact_consent_switch'),
              value: consent,
              onChanged: _pending != null
                  ? null
                  : (v) => _setConsent(shop.tenantId, v),
            ),
          ),
        ],
      ),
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

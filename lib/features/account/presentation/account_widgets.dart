import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:go_router/go_router.dart';

import '../../../app/locale/locale_controller.dart';
import '../../../app/router/routes.dart';
import '../../../core/utils/validators.dart';
import '../../../core/design/design.dart';
import '../../../l10n/l10n.dart';
import '../../auth/presentation/auth_controller.dart';
import 'account_providers.dart';

/// Thẻ hồ sơ M-50: ảnh đại diện (hoặc chữ cái đầu), họ tên, email, "vai trò
/// · tên cửa hàng", mã cửa hàng (subdomain) kèm nút sao chép. Bấm thẻ mở
/// A-40 Hồ sơ cá nhân. Hồ sơ chưa tải xong (hoặc lỗi) thì dùng tạm dữ liệu
/// trong phiên.
class ProfileCard extends ConsumerWidget {
  const ProfileCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.soColors;
    final session = ref.watch(currentSessionProvider);
    final profile = ref.watch(accountProfileProvider).value;
    final email =
        profile?.email ??
        session?.email ??
        context.l10n.accountUserFallback(session?.userId ?? '');
    final name = profile?.fullName ?? session?.fullName;
    final title = name ?? email;
    final tenantId = session?.tenantId;
    final storeName = profile?.storeName;
    final storeCode = session?.subdomain;

    return Container(
      decoration: SoShape.card(c),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('profile_card'),
          onTap: () => context.push(Routes.merchantProfile),
          child: Padding(
            padding: const EdgeInsets.all(SoSpace.s16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ProfileAvatar(name: title, url: profile?.avatar, size: 48),
                const SizedBox(width: SoSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        key: const Key('profile_name'),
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
                      Text(
                        [
                          ?session?.role.label,
                          if (storeName != null)
                            storeName
                          else if (tenantId != null)
                            context.l10n.accountStoreFallback(tenantId),
                        ].join(' · '),
                        style: context.textTheme.bodyMedium?.copyWith(
                          color: c.ink2,
                        ),
                      ),
                      if (storeCode != null) ...[
                        const SizedBox(height: SoSpace.s8),
                        _StoreCodeRow(code: storeCode),
                      ],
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

/// Ảnh đại diện tròn từ [url]; không có link, link không phải http(s) hoặc
/// tải lỗi thì hiện chữ cái đầu của [name].
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.name,
    this.url,
    this.size = 48,
  });

  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) => SoShopLogo(
    name: name,
    logoUrl: Validators.isHttpUrl(url) ? url!.trim() : null,
    size: size,
  );
}

/// "Mã cửa hàng: `subdomain`" + nút sao chép vào clipboard.
class _StoreCodeRow extends StatelessWidget {
  const _StoreCodeRow({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      key: const Key('profile_store_code'),
      children: [
        Flexible(
          child: Text(
            l10n.accountStoreCode,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.soColors.ink2,
            ),
          ),
        ),
        const SizedBox(width: SoSpace.s8),
        Flexible(child: SoCodeTag(code)),
        IconButton(
          key: const Key('profile_store_code_copy'),
          tooltip: l10n.copy,
          icon: const Icon(LucideIcons.copy, size: SoSize.iconSmall),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: code));
            if (context.mounted) {
              showSoToast(context, l10n.accountStoreCodeCopied);
            }
          },
        ),
      ],
    );
  }
}

/// Hàng "Đăng xuất" chữ danger, xác nhận bằng bottom sheet.
class LogoutRow extends ConsumerWidget {
  const LogoutRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return SoListRow(
      key: const Key('logout_tile'),
      icon: LucideIcons.logOut,
      title: l10n.logout,
      destructive: true,
      trailing: const SizedBox.shrink(),
      onTap: () async {
        final ok = await showSoBottomSheet<bool>(
          context: context,
          builder: (sheetContext) => SoBottomSheet(
            title: l10n.logout,
            secondary: SoButton.secondary(
              label: l10n.cancel,
              onPressed: () => Navigator.pop(sheetContext, false),
            ),
            primary: SoButton.danger(
              key: const Key('logout_confirm'),
              label: l10n.logout,
              onPressed: () => Navigator.pop(sheetContext, true),
            ),
            child: Text(
              l10n.logoutConfirm,
              style: context.textTheme.bodyMedium,
            ),
          ),
        );
        if (ok ?? false) {
          await ref.read(authControllerProvider.notifier).logout();
        }
      },
    );
  }
}

/// Tiêu đề nhóm (title3), cách nhóm trước 28.
class GroupTitle extends StatelessWidget {
  const GroupTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: SoSpace.group, bottom: SoSpace.s8),
    child: Text(title, style: context.soText.title3),
  );
}

/// Hàng "Ngôn ngữ" (M-50, C-40): hiện ngôn ngữ đang dùng, bấm mở sheet chọn
/// "Tiếng Việt" / "English". Đổi là áp dụng ngay và được lưu trên máy.
class LanguageRow extends ConsumerWidget {
  const LanguageRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(localeControllerProvider);
    final l10n = context.l10n;
    return SoListRow(
      key: const Key('menu_language'),
      icon: LucideIcons.languages,
      title: l10n.settingsLanguage,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            localeDisplayName(current),
            key: const Key('menu_language_value'),
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.soColors.ink2,
            ),
          ),
          const SizedBox(width: SoSpace.s4),
          Icon(
            LucideIcons.chevronRight,
            size: SoSize.iconSmall,
            color: context.soColors.muted,
          ),
        ],
      ),
      onTap: () => showSoBottomSheet<void>(
        context: context,
        builder: (sheetContext) => SoBottomSheet(
          key: const Key('language_sheet'),
          title: sheetContext.l10n.settingsLanguageSheet,
          child: SoListGroup(
            children: [
              for (final locale in appLocales)
                SoListRow(
                  key: Key('language_${locale.languageCode}'),
                  title: localeDisplayName(locale),
                  trailing: locale == current
                      ? Icon(
                          LucideIcons.check,
                          color: sheetContext.soColors.brand,
                        )
                      : null,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    ref.read(localeControllerProvider.notifier).select(locale);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

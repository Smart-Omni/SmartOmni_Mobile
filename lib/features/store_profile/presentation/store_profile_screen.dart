import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../account/presentation/account_providers.dart';
import '../../account/presentation/account_widgets.dart';
import '../../marketplace/presentation/marketplace_oauth.dart';
import '../domain/store_profile.dart';
import 'store_profile_providers.dart';

/// T-60 Hồ sơ cửa hàng (chỉ Tenant Admin): gói, mã cửa hàng (sao chép), link
/// gian hàng (mở trình duyệt); form sửa gian hàng (tên, SĐT hỗ trợ, địa chỉ,
/// logo/banner là link có xem trước, màu chính).
class StoreProfileScreen extends ConsumerStatefulWidget {
  const StoreProfileScreen({super.key});

  @override
  ConsumerState<StoreProfileScreen> createState() => _StoreProfileScreenState();
}

class _StoreProfileScreenState extends ConsumerState<StoreProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _logo = TextEditingController();
  final _banner = TextEditingController();
  final _color = TextEditingController();
  bool _filled = false;
  bool _saving = false;
  bool _submitted = false;

  List<TextEditingController> get _all => [
    _name,
    _phone,
    _address,
    _logo,
    _banner,
    _color,
  ];

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(StoreProfile p) {
    if (_filled) return;
    _filled = true;
    final sf = p.storefront;
    _name.text = sf.storeName;
    _phone.text = sf.supportPhone;
    _address.text = sf.address;
    _logo.text = sf.logoUrl;
    _banner.text = sf.bannerUrl;
    _color.text = sf.primaryColor;
  }

  Future<void> _save() async {
    setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final l10n = context.l10n;
    try {
      await ref
          .read(storeProfileRepositoryProvider)
          .updateStorefront(
            StorefrontConfig(
              storeName: _name.text,
              logoUrl: _logo.text,
              bannerUrl: _banner.text,
              primaryColor: _color.text,
              supportPhone: _phone.text,
              address: _address.text,
            ),
          );
      ref
        ..invalidate(storeProfileProvider)
        // Tên cửa hàng trên thẻ hồ sơ M-50.
        ..invalidate(accountProfileProvider);
      if (mounted) showSoToast(context, l10n.storeProfileSaved);
    } catch (e) {
      if (mounted) showSoToast(context, AsyncValueView.errorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(storeProfileProvider);
    final profile = async.value;
    if (profile != null) _fill(profile);

    final List<Widget> children;
    if (profile == null && async.hasError) {
      children = [
        SoEmptyState.error(
          title: l10n.storeProfileLoadFailed,
          message: AsyncValueView.errorMessage(async.error!),
          actionLabel: l10n.retry,
          onAction: () => ref.invalidate(storeProfileProvider),
        ),
      ];
    } else if (profile == null) {
      children = const [
        SoListGroup(children: [SoSkeletonList(count: 4)]),
      ];
    } else {
      children = [
        _Header(profile: profile, name: _name, logo: _logo),
        GroupTitle(l10n.storeProfileInfo),
        _InfoGroup(profile: profile),
        _form(context),
      ];
    }

    return SoScaffold(
      appBar: SoAppBar(title: l10n.storeProfileTitle),
      bottomBar: profile == null
          ? null
          : SoActionBar(
              primary: SoButton(
                key: const Key('store_profile_save'),
                label: l10n.save,
                loading: _saving,
                onPressed: _save,
              ),
            ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(children: children),
        ),
      ],
    );
  }

  Widget _form(BuildContext context) {
    final l10n = context.l10n;
    const gap = SizedBox(height: SoSpace.s16);
    return Form(
      key: _formKey,
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupTitle(l10n.storeProfileStorefront),
          SoTextField(
            key: const Key('store_name'),
            label: l10n.storeProfileName,
            controller: _name,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              LengthLimitingTextInputFormatter(StoreProfileRules.maxStoreName),
            ],
            validator: (v) =>
                Validators.required(v, field: l10n.storeProfileName),
          ),
          gap,
          SoTextField(
            key: const Key('store_support_phone'),
            label: l10n.storeProfileSupportPhone,
            controller: _phone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              LengthLimitingTextInputFormatter(
                StoreProfileRules.maxSupportPhone,
              ),
            ],
          ),
          gap,
          SoTextField(
            key: const Key('store_address'),
            label: l10n.storeProfileAddress,
            controller: _address,
            maxLines: 3,
            inputFormatters: [
              LengthLimitingTextInputFormatter(StoreProfileRules.maxAddress),
            ],
          ),
          GroupTitle(l10n.storeProfileBrand),
          SoTextField(
            key: const Key('store_logo'),
            label: l10n.storeProfileLogoUrl,
            hint: 'https://',
            controller: _logo,
            keyboardType: TextInputType.url,
            validator: (v) => Validators.optionalHttpUrl(
              v,
              max: StoreProfileRules.maxImageUrl,
            ),
          ),
          gap,
          SoTextField(
            key: const Key('store_banner'),
            label: l10n.storeProfileBannerUrl,
            hint: 'https://',
            controller: _banner,
            keyboardType: TextInputType.url,
            validator: (v) => Validators.optionalHttpUrl(
              v,
              max: StoreProfileRules.maxImageUrl,
            ),
          ),
          const SizedBox(height: SoSpace.s8),
          _BannerPreview(controller: _banner),
          gap,
          _ColorPicker(controller: _color),
        ],
      ),
    );
  }
}

/// Logo (xem trước theo link đang gõ) + tên cửa hàng + gói.
class _Header extends StatelessWidget {
  const _Header({
    required this.profile,
    required this.name,
    required this.logo,
  });

  final StoreProfile profile;
  final TextEditingController name;
  final TextEditingController logo;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final plan = profile.plan;
    return Container(
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: ListenableBuilder(
        listenable: Listenable.merge([name, logo]),
        builder: (context, _) {
          final title = name.text.trim().isEmpty
              ? profile.companyName
              : name.text.trim();
          return Row(
            children: [
              SoShopLogo(
                key: const Key('store_logo_preview'),
                name: title,
                logoUrl: Validators.isHttpUrl(logo.text)
                    ? logo.text.trim()
                    : null,
                size: 56,
              ),
              const SizedBox(width: SoSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.titleMedium,
                    ),
                    if (profile.companyName.isNotEmpty &&
                        profile.companyName != title)
                      Text(
                        profile.companyName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              if (plan != null) ...[
                const SizedBox(width: SoSpace.s8),
                SoStatusTag(
                  key: const Key('store_plan'),
                  label: plan,
                  status: SoStatus.neutral,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Gói, mã cửa hàng (sao chép), link gian hàng (mở trình duyệt).
class _InfoGroup extends ConsumerWidget {
  const _InfoGroup({required this.profile});

  final StoreProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.soColors;
    final url = profile.storefrontUrl;
    return SoListGroup(
      children: [
        SoListRow(
          icon: LucideIcons.badgeCheck,
          title: l10n.storeProfilePlan,
          trailing: Text(
            profile.plan ?? '—',
            style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
          ),
        ),
        if (profile.subdomain.isNotEmpty)
          SoListRow(
            key: const Key('store_code_row'),
            icon: LucideIcons.hash,
            title: l10n.storeProfileCode,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SoCodeTag(profile.subdomain),
                IconButton(
                  key: const Key('store_code_copy'),
                  tooltip: l10n.copy,
                  icon: const Icon(LucideIcons.copy, size: SoSize.iconSmall),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: profile.subdomain),
                    );
                    if (context.mounted) {
                      showSoToast(context, l10n.accountStoreCodeCopied);
                    }
                  },
                ),
              ],
            ),
          ),
        if (url != null)
          SoListRow(
            key: const Key('store_open_storefront'),
            icon: LucideIcons.globe,
            title: l10n.storeProfileStorefrontLink,
            subtitle: url.replaceFirst('https://', ''),
            trailing: Icon(
              LucideIcons.externalLink,
              size: SoSize.iconSmall,
              color: c.muted,
            ),
            onTap: () async {
              final ok = await ref.read(urlOpenerProvider)(Uri.parse(url));
              if (!ok && context.mounted) {
                showSoToast(context, l10n.linkOpenFailed);
              }
            },
          ),
      ],
    );
  }
}

/// Xem trước banner theo link đang gõ; chưa có hoặc lỗi thì ô xám có icon.
class _BannerPreview extends StatelessWidget {
  const _BannerPreview({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final empty = Container(
      color: c.fill,
      alignment: Alignment.center,
      child: Icon(LucideIcons.image, color: c.muted),
    );
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final url = controller.text.trim();
        return ClipRRect(
          key: const Key('store_banner_preview'),
          borderRadius: SoRadius.mdAll,
          child: AspectRatio(
            aspectRatio: 3,
            child: Validators.isHttpUrl(url)
                ? Image.network(
                    url,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => empty,
                  )
                : empty,
          ),
        );
      },
    );
  }
}

/// Màu chính: vài màu gợi ý + ô mã hex. Rỗng = để web dùng màu mặc định.
class _ColorPicker extends StatelessWidget {
  const _ColorPicker({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.soColors;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final current = controller.text.trim().toUpperCase();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.storeProfilePrimaryColor,
              style: context.textTheme.labelLarge?.copyWith(color: c.ink2),
            ),
            const SizedBox(height: SoSpace.s8),
            Wrap(
              spacing: SoSpace.s8,
              runSpacing: SoSpace.s8,
              children: [
                for (final hex in StoreProfileRules.presetColors)
                  _Swatch(
                    hex: hex,
                    selected: current == hex,
                    onTap: () => controller.text = hex,
                  ),
              ],
            ),
            const SizedBox(height: SoSpace.s12),
            SoTextField(
              key: const Key('store_color'),
              label: l10n.storeProfileColorHex,
              hint: StoreProfileRules.presetColors.first,
              controller: controller,
              mono: true,
              inputFormatters: [LengthLimitingTextInputFormatter(7)],
              prefix: _SwatchDot(hex: controller.text),
              validator: (v) {
                final s = (v ?? '').trim();
                if (s.isEmpty || StoreProfileRules.isHexColor(s)) return null;
                return l10n.storeProfileColorInvalid;
              },
            ),
          ],
        );
      },
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.hex,
    required this.selected,
    required this.onTap,
  });

  final String hex;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    // Màu của cửa hàng (dữ liệu người dùng chọn), không phải màu giao diện.
    final color = Color(StoreProfileRules.argbOf(hex)!);
    return Semantics(
      button: true,
      selected: selected,
      label: hex,
      child: InkResponse(
        key: Key('store_color_$hex'),
        onTap: onTap,
        radius: SoSize.touch / 2,
        child: Container(
          width: 40,
          height: 40,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? c.ink : c.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: selected
                ? Icon(LucideIcons.check, size: 16, color: c.onBrand)
                : null,
          ),
        ),
      ),
    );
  }
}

class _SwatchDot extends StatelessWidget {
  const _SwatchDot({required this.hex});

  final String hex;

  @override
  Widget build(BuildContext context) {
    final argb = StoreProfileRules.argbOf(hex);
    final c = context.soColors;
    return Padding(
      padding: const EdgeInsets.only(left: SoSpace.s12, right: SoSpace.s8),
      child: Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: argb == null ? c.fill : Color(argb),
          shape: BoxShape.circle,
          border: Border.all(color: c.border),
        ),
      ),
    );
  }
}

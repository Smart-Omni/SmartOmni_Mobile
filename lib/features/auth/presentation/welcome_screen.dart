import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/locale/locale_controller.dart';
import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../l10n/l10n.dart';
import '../../marketplace/presentation/marketplace_oauth.dart';
import 'manager_signup_link.dart';

/// Trang đăng ký dùng thử cho nhà bán hàng trên web (mở bằng trình duyệt).
final webFreeTrialUrl = Uri.parse('https://smartomni.ap.vn/auth/register');

/// A-00 Giới thiệu: màn đầu khi chưa đăng nhập, nội dung theo trang chủ web
/// https://smartomni.ap.vn. Không gọi API.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  Future<void> _openFreeTrial(BuildContext context, WidgetRef ref) async {
    final ok = await ref.read(urlOpenerProvider)(webFreeTrialUrl);
    if (!ok && context.mounted) {
      showSoToast(context, context.l10n.linkOpenFailed);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    void login() => context.push(Routes.login);

    return SoAmbientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                key: const Key('welcome_scroll'),
                padding: const EdgeInsets.fromLTRB(
                  SoSpace.screen,
                  SoSpace.s12,
                  SoSpace.screen,
                  SoSpace.s32,
                ),
                children: [
                  // Header: logo + Đăng nhập.
                  Row(
                    children: [
                      const Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SoLogo(height: 18),
                        ),
                      ),
                      SoButton(
                        key: const Key('welcome_login'),
                        label: l10n.loginButton,
                        size: SoButtonSize.small,
                        onPressed: login,
                      ),
                    ],
                  ),
                  const SizedBox(height: SoSpace.s40),
                  _Hero(
                    onLogin: login,
                    onFreeTrial: () => _openFreeTrial(context, ref),
                  ),
                  const SizedBox(height: SoSpace.s24),
                  _ShopperCard(onRegister: () => context.push(Routes.register)),
                  const SizedBox(height: SoSpace.s8),
                  SoButton.ghost(
                    key: const Key('welcome_scan_shop'),
                    label: l10n.shopScanTitle,
                    icon: LucideIcons.scanLine,
                    expand: true,
                    onPressed: () => context.push(Routes.shopScan),
                  ),
                  const SizedBox(height: SoSpace.s40),
                  _SectionHeading(
                    key: const Key('welcome_features'),
                    eyebrow: l10n.welcomeFeaturesEyebrow,
                    title: l10n.welcomeFeaturesTitle,
                  ),
                  const SizedBox(height: SoSpace.s16),
                  for (final f in _features(l10n)) ...[
                    _FeatureCard(icon: f.$1, title: f.$2, body: f.$3),
                    const SizedBox(height: SoSpace.cardGap),
                  ],
                  const SizedBox(height: SoSpace.s32),
                  _SectionHeading(
                    key: const Key('welcome_steps'),
                    eyebrow: l10n.welcomeStepsEyebrow,
                    title: l10n.welcomeStepsTitle,
                  ),
                  const SizedBox(height: SoSpace.s16),
                  _StepsCard(steps: _steps(l10n)),
                  const SizedBox(height: SoSpace.s40),
                  SoButton(
                    key: const Key('welcome_login_bottom'),
                    label: l10n.loginButton,
                    expand: true,
                    onPressed: login,
                  ),
                  const SizedBox(height: SoSpace.s8),
                  const ManagerSignupLink(
                    buttonKey: Key('welcome_manager_signup'),
                  ),
                  const SizedBox(height: SoSpace.s8),
                  const Center(
                    child: SizedBox(width: 160, child: _LanguageSwitch()),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static List<(IconData, String, String)> _features(AppLocalizations l10n) => [
    (
      LucideIcons.package,
      l10n.welcomeFeatureCatalogTitle,
      l10n.welcomeFeatureCatalogBody,
    ),
    (
      LucideIcons.receiptText,
      l10n.welcomeFeatureOrdersTitle,
      l10n.welcomeFeatureOrdersBody,
    ),
    (
      LucideIcons.warehouse,
      l10n.welcomeFeatureInventoryTitle,
      l10n.welcomeFeatureInventoryBody,
    ),
    (
      LucideIcons.users,
      l10n.welcomeFeatureTeamTitle,
      l10n.welcomeFeatureTeamBody,
    ),
  ];

  static List<(String, String)> _steps(AppLocalizations l10n) => [
    (l10n.welcomeStep1Title, l10n.welcomeStep1Body),
    (l10n.welcomeStep2Title, l10n.welcomeStep2Body),
    (l10n.welcomeStep3Title, l10n.welcomeStep3Body),
    (l10n.welcomeStep4Title, l10n.welcomeStep4Body),
    (l10n.welcomeStep5Title, l10n.welcomeStep5Body),
  ];
}

/// Nhãn nhỏ viết hoa phía trên tiêu đề (như web).
class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: context.textTheme.labelSmall?.copyWith(
      color: context.soColors.muted,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.8,
    ),
  );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.onLogin, required this.onFreeTrial});

  final VoidCallback onLogin;
  final VoidCallback onFreeTrial;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.soColors;
    final body = context.textTheme.bodyLarge?.copyWith(color: c.ink2);
    return Column(
      key: const Key('welcome_hero'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Eyebrow(l10n.welcomeEyebrow),
        const SizedBox(height: SoSpace.s12),
        Text(l10n.welcomeTitle, style: context.textTheme.headlineMedium),
        const SizedBox(height: SoSpace.s12),
        Text(l10n.welcomeSubtitle, style: body),
        const SizedBox(height: SoSpace.s16),
        Text.rich(
          TextSpan(
            style: body,
            children: [
              TextSpan(text: '${l10n.welcomeSellersOn} '),
              const WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: _PlatformLogo(
                  asset: 'assets/brand/logo-shopee.png',
                  label: 'Shopee',
                ),
              ),
              TextSpan(text: ' ${l10n.welcomeAnd} '),
              const WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: _PlatformLogo(
                  asset: 'assets/brand/tiktok-shop-logo.png',
                  label: 'TikTok Shop',
                ),
              ),
              const TextSpan(text: '.'),
            ],
          ),
        ),
        const SizedBox(height: SoSpace.s24),
        SoButton(
          key: const Key('welcome_login_hero'),
          label: l10n.loginButton,
          expand: true,
          onPressed: onLogin,
        ),
        const SizedBox(height: SoSpace.s12),
        SoButton.outline(
          key: const Key('welcome_free_trial'),
          label: l10n.welcomeFreeTrial,
          icon: LucideIcons.arrowRight,
          expand: true,
          onPressed: onFreeTrial,
        ),
      ],
    );
  }
}

/// Logo sàn bo góc, cao bằng dòng chữ.
class _PlatformLogo extends StatelessWidget {
  const _PlatformLogo({required this.asset, required this.label});

  final String asset;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    image: true,
    excludeSemantics: true,
    child: ClipRRect(
      borderRadius: SoRadius.smAll,
      child: Image.asset(asset, width: 28, height: 28, fit: BoxFit.cover),
    ),
  );
}

class _ShopperCard extends StatelessWidget {
  const _ShopperCard({required this.onRegister});

  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      key: const Key('welcome_shopper'),
      padding: SoSpace.card,
      decoration: SoShape.card(context.soColors),
      child: Row(
        children: [
          Icon(LucideIcons.shoppingBag, color: context.soColors.ink2),
          const SizedBox(width: SoSpace.s12),
          Expanded(
            child: Text(
              l10n.welcomeShopperTitle,
              style: context.textTheme.titleMedium,
            ),
          ),
          const SizedBox(width: SoSpace.s8),
          Flexible(
            flex: 2,
            child: SoButton.secondary(
              key: const Key('welcome_register'),
              label: l10n.welcomeShopperButton,
              size: SoButtonSize.small,
              onPressed: onRegister,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    super.key,
    required this.eyebrow,
    required this.title,
  });

  final String eyebrow;
  final String title;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Eyebrow(eyebrow),
      const SizedBox(height: SoSpace.s8),
      Text(title, style: context.soText.title3),
    ],
  );
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Container(
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: c.fill,
              shape: SoShape.squircle(SoRadius.mdAll),
            ),
            child: Icon(icon, size: SoSize.iconSmall, color: c.ink),
          ),
          const SizedBox(width: SoSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.textTheme.titleMedium),
                const SizedBox(height: SoSpace.s4),
                Text(
                  body,
                  style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StepsCard extends StatelessWidget {
  const _StepsCard({required this.steps});

  final List<(String, String)> steps;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Container(
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: Column(
        children: [
          for (final (i, step) in steps.indexed) ...[
            if (i > 0) ...[
              const SizedBox(height: SoSpace.s12),
              Divider(color: c.border),
              const SizedBox(height: SoSpace.s12),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: c.brand,
                    shape: const CircleBorder(),
                  ),
                  child: Text(
                    '${i + 1}',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: c.onBrand,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: SoSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(step.$1, style: context.textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        step.$2,
                        style: context.textTheme.bodySmall?.copyWith(
                          color: c.ink2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Nút đổi ngôn ngữ VI/EN nhỏ, dùng chung [localeControllerProvider].
class _LanguageSwitch extends ConsumerWidget {
  const _LanguageSwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(localeControllerProvider);
    return Semantics(
      label: context.l10n.settingsLanguage,
      container: true,
      child: SoSegmented<String>(
        key: const Key('welcome_language'),
        segments: [
          for (final l in appLocales)
            SoSegment(
              value: l.languageCode,
              label: l.languageCode.toUpperCase(),
            ),
        ],
        selected: current.languageCode,
        onChanged: (code) => ref
            .read(localeControllerProvider.notifier)
            .select(localeFromCode(code)!),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/input_formatters.dart';
import '../../../core/utils/validators.dart';
import '../../account/presentation/account_widgets.dart';
import '../../customer_shop/presentation/customer_shop_providers.dart';
import '../../customer_shop/presentation/no_shop_state.dart';
import '../domain/loyalty_repository.dart';
import '../domain/loyalty_rules.dart';
import 'claim_result_screen.dart';
import 'email_verify_sheet.dart';
import 'loyalty_providers.dart';
import '../../../l10n/l10n.dart';

/// C-30 Claim đơn (DESIGN.md mục 8b): khách chọn sàn, nhập mã đơn đã mua để
/// cộng điểm cho cửa hàng đang xem; kết quả ở màn con "Kết quả claim".
class ClaimOrderScreen extends ConsumerStatefulWidget {
  const ClaimOrderScreen({super.key});

  @override
  ConsumerState<ClaimOrderScreen> createState() => _ClaimOrderScreenState();
}

class _ClaimOrderScreenState extends ConsumerState<ClaimOrderScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeCtrl = TextEditingController();
  Platform _platform = Platform.shopee;
  bool _busy = false;
  bool _scanTapped = false;

  /// Thử sai quá nhiều lần: khóa nút Claim tới lúc này.
  DateTime? _lockedUntil;

  /// Dựng lại màn khi hết khóa, để nút Claim tự bật lại.
  Timer? _unlockTimer;

  bool get _locked =>
      _lockedUntil != null && DateTime.now().isBefore(_lockedUntil!);

  @override
  void dispose() {
    _unlockTimer?.cancel();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _locked) return;
    if (!_formKey.currentState!.validate()) return;
    final shop = await ref.read(currentShopProvider.future);
    if (shop == null || !mounted) return;
    setState(() => _busy = true);
    ClaimOutcome? outcome;
    var needVerify = false;
    try {
      final result = await ref
          .read(loyaltyRepositoryProvider)
          .claimOrder(
            tenantId: shop.tenantId,
            platform: _platform,
            orderCode: _codeCtrl.text,
          );
      ref.invalidate(loyaltySummaryProvider);
      outcome = ClaimOutcome.success(result, shopName: shop.name);
    } on EmailNotVerifiedFailure {
      needVerify = true;
    } on ClaimFailure catch (f) {
      // BE thật không báo còn khóa bao lâu: không khóa nút, chỉ báo lỗi.
      if (f.kind == ClaimEligibility.tooManyAttempts && f.retryAfter != null) {
        final wait = f.retryAfter!;
        _lockedUntil = DateTime.now().add(wait);
        _unlockTimer?.cancel();
        _unlockTimer = Timer(wait, () {
          if (mounted) setState(() {});
        });
      }
      outcome = ClaimOutcome.failure(f, shopName: shop.name);
    } catch (e) {
      if (mounted) {
        showSoToast(
          context,
          e is ApiException ? e.message : context.l10n.errCheckConnection,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // Chưa xác minh email: mở sheet; xác minh xong khách bấm Claim lại.
    if (needVerify && mounted) {
      await showEmailVerifySheet(context);
      return;
    }
    if (outcome == null || !mounted) return;
    final next = await context.push<ClaimNext>(
      Routes.customerClaimResult,
      extra: outcome,
    );
    if (next == ClaimNext.another && mounted) {
      setState(() {
        _codeCtrl.clear();
        _scanTapped = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final shopAsync = ref.watch(currentShopProvider);
    final shop = shopAsync.value;

    return SoScaffold(
      appBar: SoAppBar.root(
        title: context.l10n.claimTitle,
        leading: shop == null
            ? null
            : SoShopSwitcher(
                key: const Key('shop_switcher'),
                name: shop.name,
                onTap: () => context.push(Routes.customerShops),
              ),
      ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverToBoxAdapter(
            child: shopAsync.hasValue && shop == null
                ? const NoShopState()
                // Form dựng hết một lần (không lười) để validate() thấy mọi ô.
                : Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // BE thật (`POST /loyalty/claims`) thì bỏ banner mock.
                        if (!ref.watch(loyaltyUseRemoteProvider)) ...[
                          SoMockBanner(message: context.l10n.claimMockHint),
                          const SizedBox(height: SoSpace.s16),
                        ],
                        Text(
                          context.l10n.claimIntro(
                            shop?.name ?? context.l10n.claimIntroShopFallback,
                          ),
                          style: context.textTheme.bodyMedium?.copyWith(
                            color: c.ink2,
                          ),
                        ),
                        const SizedBox(height: SoSpace.s16),
                        _formCard(context),
                        GroupTitle(context.l10n.claimConditions),
                        const _Conditions(),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _formCard(BuildContext context) {
    final c = context.soColors;
    final lockedUntil = _lockedUntil;
    return Container(
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.l10n.claimBuyOnMarketplace,
            style: context.textTheme.labelLarge?.copyWith(color: c.ink2),
          ),
          const SizedBox(height: SoSpace.s4),
          SoSegmented<Platform>(
            key: const Key('claim_platform'),
            selected: _platform,
            onChanged: (p) => setState(() => _platform = p),
            segments: [
              for (final p in Platform.values)
                SoSegment(value: p, label: p.label),
            ],
          ),
          const SizedBox(height: SoSpace.s16),
          SoTextField(
            key: const Key('claim_code'),
            label: context.l10n.claimOrderCode,
            controller: _codeCtrl,
            hint: context.l10n.exampleHint('240920SHOP01'),
            mono: true,
            inputFormatters: orderCodeFormatters,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            helper: _scanTapped
                ? context.l10n.claimScanSoon
                : context.l10n.claimCodeHelp,
            validator: (v) =>
                Validators.required(v, field: context.l10n.claimCodeField),
            suffix: IconButton(
              key: const Key('claim_scan'),
              tooltip: context.l10n.claimScan,
              icon: Icon(LucideIcons.scanLine, color: c.ink2),
              onPressed: () => setState(() => _scanTapped = true),
            ),
          ),
          const SizedBox(height: SoSpace.s16),
          SoButton(
            key: const Key('claim_submit'),
            label: context.l10n.claimSubmit,
            expand: true,
            loading: _busy,
            onPressed: _locked ? null : _submit,
          ),
          if (_locked && lockedUntil != null) ...[
            const SizedBox(height: SoSpace.s8),
            Text(
              context.l10n.claimLockedUntil(Formatters.time(lockedUntil)),
              key: const Key('claim_locked'),
              style: context.textTheme.bodySmall?.copyWith(color: c.danger),
            ),
          ],
        ],
      ),
    );
  }
}

/// Nhóm "Điều kiện": 3 bước có số trong thẻ trắng.
class _Conditions extends StatelessWidget {
  const _Conditions();

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final l10n = context.l10n;
    final steps = [
      (l10n.claimCond1Prefix, l10n.claimCond1Bold, l10n.claimCond1Suffix),
      (l10n.claimCond2Prefix, l10n.claimCond2Bold, l10n.claimCond2Suffix),
      (l10n.claimCond3, '', ''),
    ];
    return Container(
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: Column(
        children: [
          for (final (i, (before, bold, after)) in steps.indexed) ...[
            if (i > 0) const SizedBox(height: SoSpace.s12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.brandTint,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: c.brand,
                    ),
                  ),
                ),
                const SizedBox(width: SoSpace.s12),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: before),
                        TextSpan(
                          text: bold,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: after),
                      ],
                    ),
                    style: context.textTheme.bodyMedium,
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

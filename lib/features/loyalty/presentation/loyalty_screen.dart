import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../l10n/l10n.dart';
import '../../customer_shop/presentation/customer_shop_providers.dart';
import '../../customer_shop/presentation/no_shop_state.dart';
import '../domain/loyalty_repository.dart';
import 'email_verify_sheet.dart';
import 'loyalty_providers.dart';

/// C-20 Điểm & hạng (DESIGN.md mục 8b): thẻ kính điểm + chọn sàn + thanh
/// tiến độ có vạch từng mốc; danh sách mốc của sàn đang chọn (nhận voucher,
/// mã, thử lại); lịch sử điểm. Một ví điểm chung, mốc và % riêng theo sàn
/// (BE `ae83b09`); nhận voucher không trừ điểm, mỗi mốc một lần.
class LoyaltyScreen extends ConsumerStatefulWidget {
  const LoyaltyScreen({super.key});

  @override
  ConsumerState<LoyaltyScreen> createState() => _LoyaltyScreenState();
}

class _LoyaltyScreenState extends ConsumerState<LoyaltyScreen> {
  /// Sàn khách chọn; `null` = tự chọn sàn đầu tiên có mốc.
  Platform? _platform;

  Future<void> _refresh() async {
    ref
      ..invalidate(loyaltySummaryProvider)
      ..invalidate(vouchersProvider);
    await ref.read(loyaltySummaryProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    final shopAsync = ref.watch(currentShopProvider);
    final shop = shopAsync.value;
    final summaryAsync = ref.watch(loyaltySummaryProvider);
    final summary = summaryAsync.value;
    final noShop = shopAsync.hasValue && shop == null;
    final remote = ref.watch(loyaltyUseRemoteProvider);
    final platform =
        _platform ??
        summary?.platforms
            .where((p) => p.milestones.isNotEmpty)
            .firstOrNull
            ?.platform ??
        Platform.shopee;
    final progress = summary?.progressFor(platform);

    return SoScaffold(
      appBar: SoAppBar.root(
        title: context.l10n.loyaltyTitle,
        leading: shop == null
            ? null
            : SoShopSwitcher(
                key: const Key('shop_switcher'),
                name: shop.name,
                onTap: () => context.push(Routes.customerShops),
              ),
      ),
      onRefresh: summary != null ? _refresh : null,
      scrollable: summary != null || summaryAsync.hasError,
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: noShop
              ? const SliverToBoxAdapter(child: NoShopState())
              : summary != null
              ? SliverList.list(
                  children: [
                    if (!remote) ...[
                      SoMockBanner(message: context.l10n.loyaltyMockNote),
                      const SizedBox(height: SoSpace.s16),
                    ],
                    if (!summary.emailVerified) ...[
                      SoBanner(
                        key: const Key('email_verify_card'),
                        tone: SoBannerTone.warning,
                        title: context.l10n.emailVerifyCardTitle,
                        message: context.l10n.emailVerifyCardMessage,
                        actionLabel: context.l10n.emailVerifyCardAction,
                        onAction: () => showEmailVerifySheet(context),
                      ),
                      const SizedBox(height: SoSpace.s16),
                    ],
                    _TierCard(
                      summary: summary,
                      platform: platform,
                      progress: progress,
                      onPlatform: (p) => setState(() => _platform = p),
                    ),
                    if (progress != null) ...[
                      _SectionTitle(
                        context.l10n.loyaltyMilestonesOf(platform.label),
                        count: progress.milestones.length,
                      ),
                      for (final (i, m) in progress.milestones.indexed) ...[
                        if (i > 0) const SizedBox(height: SoSpace.cardGap),
                        _MilestoneCard(
                          key: Key('milestone_${m.campaignId}'),
                          milestone: m,
                          platform: platform,
                          points: summary.totalPoints,
                        ),
                      ],
                    ],
                    const _ReceivedVouchers(),
                    _SectionTitle(context.l10n.loyaltyHistory),
                    _History(entries: summary.history),
                  ],
                )
              : summaryAsync.hasError || shopAsync.hasError
              ? SliverToBoxAdapter(
                  child: SoEmptyState.error(
                    title: context.l10n.loyaltyLoadFailed,
                    message: switch (summaryAsync.error ?? shopAsync.error) {
                      final ApiException e => e.message,
                      _ => null,
                    },
                    onAction: () => ref
                      ..invalidate(myShopsProvider)
                      ..invalidate(loyaltySummaryProvider),
                  ),
                )
              : const _Skeleton(),
        ),
      ],
    );
  }
}

/// Tiêu đề nhóm (title3) kèm số đếm, cách nhóm trước 28.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        top: SoSpace.group,
        bottom: SoSpace.sectionTitle,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Flexible(child: Text(title, style: context.soText.title3)),
          if (count != null) ...[
            const SizedBox(width: SoSpace.s8),
            Text(
              '$count',
              style: context.textTheme.bodySmall?.copyWith(
                color: context.soColors.ink2,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Thẻ kính nổi bật duy nhất của màn: điểm (ví chung), nhãn hạng, chọn sàn,
/// thanh tiến độ tới mốc cao nhất của sàn, câu "còn N điểm".
class _TierCard extends StatelessWidget {
  const _TierCard({
    required this.summary,
    required this.platform,
    required this.progress,
    required this.onPlatform,
  });

  final LoyaltySummary summary;
  final Platform platform;
  final PlatformProgress? progress;
  final ValueChanged<Platform> onPlatform;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final points = summary.totalPoints;
    final p = progress;
    final ink2 = context.textTheme.bodyMedium?.copyWith(color: c.ink2);
    final rule = context.l10n.loyaltyRule;

    // Bản 3: dữ liệu luôn trên thẻ trắng đặc, kính chỉ cho khung.
    return Container(
      key: const Key('tier_card'),
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.loyaltyPoints,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: c.ink2,
                      ),
                    ),
                    Text(
                      Formatters.number(points),
                      key: const Key('tier_points'),
                      style: context.soText.metric,
                    ),
                  ],
                ),
              ),
              SoTierBadge(
                key: const Key('tier_badge'),
                tier: summary.tier,
                label: summary.tierLabel,
                large: true,
              ),
            ],
          ),
          const SizedBox(height: SoSpace.s16),
          SoSegmented<Platform>(
            key: const Key('loyalty_platform'),
            segments: [
              for (final pl in Platform.values)
                SoSegment(value: pl, label: pl.label),
            ],
            selected: platform,
            onChanged: onPlatform,
          ),
          const SizedBox(height: SoSpace.s16),
          if (p == null)
            Text(
              context.l10n.loyaltyNoMilestones,
              key: const Key('milestones_empty'),
              style: ink2,
            )
          else ...[
            MilestoneProgressBar(points: points, progress: p),
            const SizedBox(height: SoSpace.s16),
            Text.rich(
              key: const Key('tier_next'),
              p.nextTier == null
                  ? TextSpan(text: context.l10n.loyaltyTopTier(platform.label))
                  : TextSpan(
                      children: [
                        TextSpan(text: context.l10n.loyaltyToNextPrefix),
                        TextSpan(
                          text: context.l10n.pointsCountText(
                            Formatters.number(p.pointsToNextTier),
                          ),
                          style: TextStyle(
                            color: c.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(
                          text: context.l10n.loyaltyToNextSuffix(
                            p.nextTier!,
                            platform.label,
                          ),
                        ),
                      ],
                    ),
              style: ink2,
            ),
          ],
          const SizedBox(height: SoSpace.s8),
          Text(
            rule,
            style: context.textTheme.bodySmall?.copyWith(color: c.ink2),
          ),
        ],
      ),
    );
  }
}

/// Thanh ngang 0 → mốc cao nhất của sàn, phần tô = min(điểm / mốc cao
/// nhất, 1), mỗi mốc một vạch; dưới thanh là nhãn mốc (tên · điểm · % giảm),
/// màn hẹp thì tự xuống hàng. Trình đọc màn hình nghe một câu tóm tắt.
class MilestoneProgressBar extends StatelessWidget {
  const MilestoneProgressBar({
    super.key,
    required this.points,
    required this.progress,
  });

  final int points;
  final PlatformProgress progress;

  static const _height = 20.0;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final p = progress;
    final max = p.maxPoints;
    final label = [
      context.l10n.loyaltyProgressSemantics(p.platform.label),
      context.l10n.loyaltyProgressValue(
        Formatters.number(points),
        Formatters.number(max),
      ),
      for (final m in p.milestones)
        m.reached
            ? context.l10n.loyaltyMilestoneSemanticsReached(
                m.name,
                Formatters.number(m.requiredPoints),
                Formatters.percentValue(m.discountPercent),
              )
            : context.l10n.loyaltyMilestoneSemantics(
                m.name,
                Formatters.number(m.requiredPoints),
                Formatters.percentValue(m.discountPercent),
              ),
    ].join('. ');

    return Semantics(
      key: const Key('milestone_progress'),
      label: label,
      value: '${(p.fillFor(points) * 100).round()}%',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: _height,
            child: LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SoProgressBar(
                        value: p.fillFor(points),
                        onGlass: true,
                      ),
                    ),
                    for (final m in p.milestones)
                      Positioned(
                        left: max <= 0
                            ? 0
                            : (m.requiredPoints / max * w - 1).clamp(0, w - 2),
                        top: 2,
                        bottom: 2,
                        child: Container(
                          width: 2,
                          decoration: ShapeDecoration(
                            color: m.reached ? c.brand : c.ink2,
                            shape: SoShape.squircle(SoRadius.capsuleAll),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: SoSpace.s8),
          Wrap(
            spacing: SoSpace.s12,
            runSpacing: SoSpace.s4,
            children: [
              for (final m in p.milestones)
                Text.rich(
                  TextSpan(
                    children: [
                      if (m.reached)
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 2),
                            child: Icon(
                              LucideIcons.check,
                              size: SoSize.iconSmall,
                              color: c.success,
                            ),
                          ),
                        ),
                      TextSpan(
                        text:
                            '${m.name} · ${Formatters.number(m.requiredPoints)}'
                            ' · −${Formatters.percentValue(m.discountPercent)}',
                      ),
                    ],
                  ),
                  style: context.textTheme.labelSmall?.copyWith(
                    color: m.reached ? c.ink : c.ink2,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Một mốc của sàn đang chọn: tên, điểm, % giảm và việc khách làm được
/// ([MilestoneAction]). Bấm "Nhận voucher" thì gọi BE rồi đọc lại tới khi
/// có mã hoặc lỗi.
class _MilestoneCard extends ConsumerStatefulWidget {
  const _MilestoneCard({
    super.key,
    required this.milestone,
    required this.platform,
    required this.points,
  });

  final LoyaltyMilestone milestone;
  final Platform platform;
  final int points;

  @override
  ConsumerState<_MilestoneCard> createState() => _MilestoneCardState();
}

class _MilestoneCardState extends ConsumerState<_MilestoneCard> {
  bool _busy = false;

  /// Đã đọc lại đủ [rewardPollAttempts] lần mà mã vẫn đang tạo: thôi đọc,
  /// mời khách quay lại sau (không coi là lỗi).
  bool _gaveUp = false;

  String _failureText(RewardFailureKind kind) {
    final l10n = context.l10n;
    return switch (kind) {
      RewardFailureKind.soldOut => l10n.rewardErrSoldOut,
      RewardFailureKind.alreadyRequested => l10n.rewardErrAlreadyRequested,
      RewardFailureKind.notEnoughPoints => l10n.rewardErrNotEnoughPoints,
      RewardFailureKind.inactive => l10n.rewardErrInactive,
      RewardFailureKind.disconnected => l10n.rewardErrDisconnected,
    };
  }

  Future<void> _claim() async {
    final shop = ref.read(currentShopProvider).value;
    if (shop == null) return;
    final id = widget.milestone.campaignId;
    setState(() => _busy = true);
    try {
      await ref
          .read(loyaltyRepositoryProvider)
          .requestReward(tenantId: shop.tenantId, campaignId: id);
    } on EmailNotVerifiedFailure {
      if (!mounted) return;
      setState(() => _busy = false);
      // Xác minh xong thì khách bấm "Nhận voucher" lại.
      await showEmailVerifySheet(context);
      return;
    } on RewardFailure catch (e) {
      if (!mounted) return;
      showSoToast(context, _failureText(e.kind));
      // Đã nhận rồi: đọc lại để hiện mã; lỗi khác: đọc lại số còn lại.
      if (e.kind != RewardFailureKind.alreadyRequested) {
        setState(() => _busy = false);
        ref.invalidate(loyaltySummaryProvider);
        return;
      }
    } on ApiException {
      if (!mounted) return;
      showSoToast(context, context.l10n.rewardErrGeneric);
      setState(() => _busy = false);
      return;
    }

    // BE phát mã bất đồng bộ: đọc lại tới khi hết "đang tạo".
    final interval = ref.read(rewardPollIntervalProvider);
    var stillPending = true;
    for (var i = 0; i < rewardPollAttempts && mounted; i++) {
      if (i > 0) await Future<void>.delayed(interval);
      if (!mounted) return;
      if (!await _stillPending()) {
        stillPending = false;
        break;
      }
    }
    if (!mounted) return;
    ref.invalidate(vouchersProvider);
    setState(() {
      _busy = false;
      _gaveUp = stillPending;
    });
  }

  /// Đọc lại `/me`; `true` khi mốc vẫn đang tạo mã (đọc lỗi cũng coi như
  /// chưa biết, để khách bấm "Tải lại").
  Future<bool> _stillPending() async {
    ref.invalidate(loyaltySummaryProvider);
    try {
      final s = await ref.read(loyaltySummaryProvider.future);
      final now = s
          .progressFor(widget.platform)
          ?.milestones
          .where((m) => m.campaignId == widget.milestone.campaignId)
          .firstOrNull;
      return now != null && now.action == MilestoneAction.pending;
    } on Object {
      return true;
    }
  }

  Future<void> _reload() async {
    setState(() => _busy = true);
    final pending = await _stillPending();
    if (!mounted) return;
    ref.invalidate(vouchersProvider);
    setState(() {
      _busy = false;
      _gaveUp = pending;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final m = widget.milestone;
    final id = m.campaignId;
    final action = _busy ? MilestoneAction.pending : m.action;
    final small = context.textTheme.bodySmall;
    final code = m.reward?.code;

    final Widget trailing = switch (action) {
      MilestoneAction.locked => Text(
        context.l10n.loyaltyPointsLeft(
          Formatters.number(m.requiredPoints - widget.points),
        ),
        key: Key('milestone_locked_$id'),
        style: small?.copyWith(color: c.ink2),
      ),
      MilestoneAction.claimable => SoButton(
        key: Key('claim_reward_$id'),
        label: context.l10n.loyaltyClaimVoucher,
        size: SoButtonSize.small,
        onPressed: _claim,
      ),
      MilestoneAction.pending => SoStatusTag(
        key: Key('milestone_pending_$id'),
        label: context.l10n.loyaltyCreatingCode,
        status: SoStatus.neutral,
      ),
      MilestoneAction.issued => SoStatusTag(
        label: context.l10n.loyaltyReceived,
        status: SoStatus.success,
      ),
      MilestoneAction.failed => SoStatusTag(
        label: context.l10n.loyaltyCodeFailed,
        status: SoStatus.danger,
      ),
      MilestoneAction.soldOut => SoStatusTag(
        key: Key('milestone_soldout_$id'),
        label: context.l10n.loyaltySoldOut,
        status: SoStatus.neutral,
      ),
    };

    return Container(
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.name, style: context.textTheme.titleMedium),
                    Text(
                      context.l10n.loyaltyMilestoneLine(
                        Formatters.number(m.requiredPoints),
                        Formatters.percentValue(m.discountPercent),
                      ),
                      style: small?.copyWith(color: c.ink2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: SoSpace.s12),
              trailing,
            ],
          ),
          if (action == MilestoneAction.issued && code != null) ...[
            const SizedBox(height: SoSpace.s12),
            Row(
              children: [
                Flexible(child: SoCodeTag(code)),
                const Spacer(),
                SoButton.secondary(
                  key: Key('copy_$code'),
                  label: context.l10n.copy,
                  size: SoButtonSize.small,
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (context.mounted) {
                      showSoToast(context, context.l10n.copiedCode(code));
                    }
                  },
                ),
              ],
            ),
          ],
          if (action == MilestoneAction.pending && _gaveUp && !_busy) ...[
            const SizedBox(height: SoSpace.s8),
            Text(
              context.l10n.loyaltyComeBackLater,
              key: Key('milestone_wait_$id'),
              style: small?.copyWith(color: c.ink2),
            ),
            const SizedBox(height: SoSpace.s8),
            Align(
              alignment: Alignment.centerLeft,
              child: SoButton.secondary(
                key: Key('reload_reward_$id'),
                label: context.l10n.reload,
                icon: LucideIcons.refreshCw,
                size: SoButtonSize.small,
                onPressed: _reload,
              ),
            ),
          ],
          if (action == MilestoneAction.failed) ...[
            const SizedBox(height: SoSpace.s8),
            Text(
              m.reward?.failureReason ?? context.l10n.loyaltyCodeFailedDefault,
              key: Key('milestone_failure_$id'),
              style: small?.copyWith(color: c.danger),
            ),
            const SizedBox(height: SoSpace.s8),
            Align(
              alignment: Alignment.centerLeft,
              child: SoButton.secondary(
                key: Key('retry_reward_$id'),
                label: context.l10n.retry,
                size: SoButtonSize.small,
                onPressed: _claim,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Nhóm "Voucher đã nhận" (`/loyalty/me/vouchers`) dưới phần mốc: giữ cả mã
/// của mốc shop đã đóng. Hơn [_collapsedCount] voucher thì mặc định thu gọn;
/// chưa có mã nào thì ẩn cả nhóm.
class _ReceivedVouchers extends ConsumerStatefulWidget {
  const _ReceivedVouchers();

  @override
  ConsumerState<_ReceivedVouchers> createState() => _ReceivedVouchersState();
}

class _ReceivedVouchersState extends ConsumerState<_ReceivedVouchers> {
  static const _collapsedCount = 3;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(vouchersProvider).value ?? const [];
    if (!list.any((v) => v.code != null)) return const SizedBox.shrink();
    final c = context.soColors;
    final collapsible = list.length > _collapsedCount;
    final shown = collapsible && !_expanded
        ? list.take(_collapsedCount).toList()
        : list;

    return Column(
      key: const Key('received_vouchers'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle(context.l10n.loyaltyReceivedVouchers, count: list.length),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: SoShape.card(c),
          child: Column(
            children: [
              for (final (i, v) in shown.indexed) ...[
                if (i > 0) const Divider(indent: SoSpace.s16),
                _ReceivedVoucherRow(
                  key: Key('received_${v.id ?? 'i$i'}'),
                  voucher: v,
                ),
              ],
            ],
          ),
        ),
        if (collapsible)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('vouchers_toggle'),
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(
                _expanded
                    ? context.l10n.collapse
                    : context.l10n.seeAllCount(list.length),
              ),
            ),
          ),
      ],
    );
  }
}

class _ReceivedVoucherRow extends StatelessWidget {
  const _ReceivedVoucherRow({super.key, required this.voucher});

  final ReceivedVoucher voucher;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final v = voucher;
    final code = v.code;
    final small = context.textTheme.bodySmall;
    final (label, status) = switch (v.status) {
      VoucherIssueStatus.issued => (
        context.l10n.loyaltyReceived,
        SoStatus.success,
      ),
      VoucherIssueStatus.pending => (
        context.l10n.loyaltyCreatingCode,
        SoStatus.neutral,
      ),
      VoucherIssueStatus.failed => (
        context.l10n.loyaltyCodeFailed,
        SoStatus.danger,
      ),
      VoucherIssueStatus.unknown => (context.l10n.processing, SoStatus.neutral),
    };
    return Padding(
      padding: SoSpace.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      v.campaignName ?? 'Voucher',
                      style: context.textTheme.titleMedium,
                    ),
                    if (v.discountPercent case final pct? when pct > 0)
                      Text(
                        context.l10n.discountOff(Formatters.percentValue(pct)),
                        style: small?.copyWith(color: c.ink2),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: SoSpace.s12),
              SoStatusTag(label: label, status: status),
            ],
          ),
          if (code != null) ...[
            const SizedBox(height: SoSpace.s8),
            Row(
              children: [
                Flexible(child: SoCodeTag(code)),
                const Spacer(),
                SoButton.secondary(
                  key: Key('voucher_copy_$code'),
                  label: context.l10n.copy,
                  size: SoButtonSize.small,
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (context.mounted) {
                      showSoToast(context, context.l10n.copiedCode(code));
                    }
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Nhóm "Lịch sử điểm": một thẻ trắng, mỗi lần cộng điểm một hàng.
class _History extends StatelessWidget {
  const _History({required this.entries});

  final List<PointEntry> entries;

  /// "125.000 ₫ · Claim ngày 01/11/2026"; thiếu phần nào thì bỏ phần đó.
  static String? _subtitle(PointEntry e) {
    final parts = [
      if (e.amountPaid case final a?) Formatters.vnd(a),
      if (e.claimedAt case final d?)
        appL10n.loyaltyClaimedOn(Formatters.date(d)),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    if (entries.isEmpty) {
      return Container(
        padding: SoSpace.card,
        decoration: SoShape.card(c),
        child: Text(
          context.l10n.loyaltyNoHistory,
          style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
        ),
      );
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: SoShape.card(c),
      child: Column(
        children: [
          for (final (i, e) in entries.indexed) ...[
            if (i > 0) const Divider(indent: SoSpace.s16),
            Padding(
              key: Key('history_${e.orderCode}'),
              padding: SoSpace.card,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: SoSpace.s8,
                          runSpacing: SoSpace.s4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (e.platform case final p?)
                              SoChannelTag(platform: p),
                            Text(e.orderCode, style: context.soText.code),
                          ],
                        ),
                        if (_subtitle(e) case final sub?) ...[
                          const SizedBox(height: SoSpace.s4),
                          Text(
                            sub,
                            style: context.textTheme.bodySmall?.copyWith(
                              color: c.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: SoSpace.s12),
                  Text(
                    '+${Formatters.number(e.points)}',
                    style: context.soText.money.copyWith(color: c.success),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Skeleton cùng hình thẻ hạng + nhóm mốc.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    return SliverList.list(
      children: [
        const SoSkeleton(height: 36, radius: SoRadius.capsule),
        const SizedBox(height: SoSpace.s16),
        Container(
          padding: SoSpace.card,
          decoration: SoShape.card(context.soColors),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SoSkeleton(width: 96, height: 14),
              SizedBox(height: SoSpace.s8),
              SoSkeleton(width: 120, height: 36),
              SizedBox(height: SoSpace.s16),
              SoSkeleton(height: 8),
              SizedBox(height: SoSpace.s16),
              SoSkeleton(height: 14),
            ],
          ),
        ),
        const SizedBox(height: SoSpace.group + 26 + SoSpace.sectionTitle),
        const SoSkeleton(height: 84, radius: SoRadius.lg),
      ],
    );
  }
}

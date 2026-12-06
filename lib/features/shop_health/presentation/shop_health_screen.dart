import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/shop_health.dart';
import 'shop_health_providers.dart';

extension HealthToneUi on HealthTone {
  SoStatus get status => switch (this) {
    HealthTone.healthy => SoStatus.success,
    HealthTone.warning => SoStatus.warning,
    HealthTone.danger => SoStatus.danger,
  };

  String label(AppLocalizations l10n) => switch (this) {
    HealthTone.healthy => l10n.healthToneHealthy,
    HealthTone.warning => l10n.healthToneWarning,
    HealthTone.danger => l10n.healthToneDanger,
  };

  Color color(SoColors c) => switch (this) {
    HealthTone.healthy => c.success,
    HealthTone.warning => c.warning,
    HealthTone.danger => c.danger,
  };
}

/// Tên chỉ số (dùng chung cho mục "Cần chú ý" và sheet giải thích).
String healthCheckTitle(AppLocalizations l10n, HealthCheck c) => switch (c) {
  HealthCheck.shopeePenalty => '${l10n.healthPenaltyLabel} · Shopee',
  HealthCheck.shopeeLsr => '${l10n.healthLsr} · Shopee',
  HealthCheck.shopeeNfr => '${l10n.healthNfr} · Shopee',
  HealthCheck.tiktokLdr => '${l10n.healthTiktokLdr} · TikTok Shop',
  HealthCheck.tiktokSfcr => '${l10n.healthTiktokSfcr} · TikTok Shop',
  HealthCheck.tiktokCollection =>
    '${l10n.healthTiktokCollection} · TikTok Shop',
  HealthCheck.dueSoon => l10n.healthDueSoon,
};

/// (Là gì, Cách tính, Kỳ đánh giá) như web `insights.health.hints`.
(String, String, String) _hint(AppLocalizations l10n, HealthCheck c) =>
    switch (c) {
      HealthCheck.shopeePenalty => (
        l10n.healthHintShopeePenaltyDef,
        l10n.healthHintShopeePenaltyFormula,
        l10n.healthHintShopeePenaltyPeriod,
      ),
      HealthCheck.shopeeLsr => (
        l10n.healthHintShopeeLsrDef,
        l10n.healthHintShopeeLsrFormula,
        l10n.healthHintShopeeLsrPeriod,
      ),
      HealthCheck.shopeeNfr => (
        l10n.healthHintShopeeNfrDef,
        l10n.healthHintShopeeNfrFormula,
        l10n.healthHintShopeeNfrPeriod,
      ),
      HealthCheck.tiktokLdr => (
        l10n.healthHintTiktokLdrDef,
        l10n.healthHintTiktokLdrFormula,
        l10n.healthHint7Days,
      ),
      HealthCheck.tiktokSfcr => (
        l10n.healthHintTiktokSfcrDef,
        l10n.healthHintTiktokSfcrFormula,
        l10n.healthHint7Days,
      ),
      HealthCheck.tiktokCollection => (
        l10n.healthHintTiktokCollectionDef,
        l10n.healthHintTiktokCollectionFormula,
        l10n.healthHint7Days,
      ),
      HealthCheck.dueSoon => (
        l10n.healthHintDueSoonDef,
        l10n.healthHintDueSoonFormula,
        l10n.healthHintDueSoonPeriod,
      ),
    };

Future<void> showHealthHint(BuildContext context, HealthCheck c) {
  final l10n = context.l10n;
  final (def, formula, period) = _hint(l10n, c);
  return showSoBottomSheet<void>(
    context: context,
    builder: (sheet) => SoBottomSheet(
      title: healthCheckTitle(l10n, c),
      primary: SoButton.secondary(
        key: const Key('health_hint_close'),
        label: l10n.close,
        onPressed: () => Navigator.pop(sheet),
      ),
      child: Column(
        key: Key('health_hint_${c.name}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, text) in [
            (l10n.healthDefinition, def),
            (l10n.healthFormula, formula),
            (l10n.healthPeriod, period),
          ]) ...[
            Text(label, style: sheet.textTheme.labelLarge),
            const SizedBox(height: SoSpace.s4),
            Text(text, style: sheet.textTheme.bodyMedium),
            const SizedBox(height: SoSpace.s12),
          ],
        ],
      ),
    ),
  );
}

String _pct(double? v) => Formatters.percentValue(v);

/// Giá trị hiện của chỉ số [c] (điểm phạt, %, số đơn sắp hạn); dùng ở M-70
/// và khối Sức khỏe của Tổng quan.
String healthValueText(
  AppLocalizations l10n,
  ShopHealth health,
  HealthCheck c,
) {
  final s = health.shopee;
  final t = health.tiktok;
  return switch (c) {
    HealthCheck.shopeePenalty => l10n.healthPoints(s?.penaltyPoints ?? 0),
    HealthCheck.shopeeLsr => _pct(s?.lsr?.current),
    HealthCheck.shopeeNfr => _pct(s?.nfr?.current),
    HealthCheck.tiktokLdr => _pct(t?.estimatedLdr),
    HealthCheck.tiktokSfcr => _pct(t?.estimatedSfcr),
    HealthCheck.tiktokCollection => _pct(t?.collectionDelayRate),
    HealthCheck.dueSoon => Formatters.number(health.totalDueSoon),
  };
}

/// M-70 Sức khỏe gian hàng (Tenant Admin, Manager), như web
/// `ApiShopHealth.jsx`: mục "Cần chú ý" lên đầu (nguy cơ → chú ý), rồi thẻ
/// Shopee và TikTok Shop (thẻ có mục nặng hơn lên trước). Chạm (i) để xem
/// cách tính. Không có số tiền nên Manager xem đủ.
class ShopHealthScreen extends ConsumerWidget {
  const ShopHealthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(shopHealthProvider);
    final mock = !ref.watch(shopHealthUseRemoteProvider);
    final data = async.value;
    Future<void> refresh() => ref.refresh(shopHealthProvider.future);

    return SoScaffold(
      onRefresh: async.isLoading ? null : refresh,
      appBar: SoAppBar(
        title: l10n.healthTitle,
        subtitleIsCode: false,
        subtitle: data?.updatedAt == null
            ? null
            : l10n.healthUpdatedAt(Formatters.dateTime(data!.updatedAt)),
      ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (mock) ...[
                SoMockBanner(
                  key: const Key('health_mock_banner'),
                  message: l10n.healthMockNote,
                ),
                const SizedBox(height: SoSpace.s12),
              ],
              switch (async) {
                AsyncValue(:final value?) => _Body(health: value),
                AsyncError(:final error) => SoEmptyState.error(
                  key: const Key('health_error'),
                  title: l10n.healthLoadFailed,
                  message: AsyncValueView.errorMessage(error),
                  actionLabel: l10n.retry,
                  onAction: () => ref.invalidate(shopHealthProvider),
                ),
                _ => const SoListGroup(children: [SoSkeletonList(count: 4)]),
              },
            ],
          ),
        ),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.health});

  final ShopHealth health;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final readings = HealthRules.readings(health);
    final cards = [
      _ShopeeCard(data: health.shopee),
      _TiktokCard(data: health.tiktok),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.healthGuide, style: context.textTheme.bodySmall),
        const SizedBox(height: SoSpace.s12),
        _AttentionCard(readings: readings, health: health),
        for (final card
            in HealthRules.tiktokFirst(readings) ? cards.reversed : cards) ...[
          const SizedBox(height: SoSpace.cardGap),
          card,
        ],
      ],
    );
  }
}

/// Đầu màn: số chỉ số cần chú ý + từng mục (nặng trước), hoặc "đang ổn".
class _AttentionCard extends StatelessWidget {
  const _AttentionCard({required this.readings, required this.health});

  final List<HealthReading> readings;
  final ShopHealth health;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final attention = [
      for (final r in readings)
        if (r.needsAttention) r,
    ];
    return Container(
      key: const Key('health_attention'),
      padding: SoSpace.card,
      decoration: SoShape.card(context.soColors),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            attention.isEmpty
                ? l10n.healthAllGood
                : l10n.healthAttentionCount(attention.length),
            style: context.soText.title3,
          ),
          if (attention.isEmpty) ...[
            const SizedBox(height: SoSpace.s4),
            Text(l10n.healthAllGoodHint, style: context.textTheme.bodySmall),
          ],
          for (final r in attention) ...[
            const SizedBox(height: SoSpace.s12),
            InkWell(
              key: Key('health_attention_${r.check.name}'),
              onTap: () => showHealthHint(context, r.check),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          healthCheckTitle(l10n, r.check),
                          style: context.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: SoSpace.s4),
                        SoStatusTag(
                          label: r.tone.label(l10n),
                          status: r.tone.status,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: SoSpace.s12),
                  Text(
                    healthValueText(context.l10n, health, r.check),
                    style: context.soText.metricSm.copyWith(
                      color: r.tone.color(context.soColors),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: SoSpace.s12),
          const Divider(height: 1),
          const SizedBox(height: SoSpace.s12),
          _InfoLine(
            key: const Key('health_due_soon'),
            check: HealthCheck.dueSoon,
            label: l10n.healthDueSoon,
            value: Formatters.number(health.totalDueSoon),
            detail: l10n.healthDueSoonDetail(
              health.shopee?.dueSoon ?? 0,
              health.tiktok?.dueSoon ?? 0,
            ),
          ),
        ],
      ),
    );
  }
}

/// Nhãn + số căn phải + dòng phụ, có nút (i).
class _InfoLine extends StatelessWidget {
  const _InfoLine({
    super.key,
    required this.check,
    required this.label,
    required this.value,
    this.detail,
  });

  final HealthCheck check;
  final String label;
  final String value;
  final String? detail;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Label(label: label, check: check),
            if (detail case final d?)
              Text(d, style: context.textTheme.bodySmall),
          ],
        ),
      ),
      const SizedBox(width: SoSpace.s12),
      Text(value, style: context.soText.metricSm),
    ],
  );
}

/// Tên chỉ số + nút (i) mở giải thích.
class _Label extends StatelessWidget {
  const _Label({required this.label, required this.check});

  final String label;
  final HealthCheck check;

  @override
  Widget build(BuildContext context) => Text.rich(
    // Nút (i) chạy theo chữ: tên dài thì xuống dòng cùng chữ, không tràn.
    TextSpan(
      text: label,
      children: [
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: IconButton(
            key: Key('health_info_${check.name}'),
            tooltip: context.l10n.healthAbout,
            constraints: const BoxConstraints.tightFor(width: 36, height: 36),
            padding: EdgeInsets.zero,
            icon: Icon(
              LucideIcons.info,
              size: SoSize.iconSmall,
              color: context.soColors.muted,
            ),
            onPressed: () => showHealthHint(context, check),
          ),
        ),
      ],
    ),
    style: context.textTheme.labelLarge,
  );
}

/// Một tỷ lệ: tên (i) · giá trị màu theo mức, thanh, dòng phụ + mục tiêu.
class _RateRow extends StatelessWidget {
  const _RateRow({
    required this.check,
    required this.label,
    required this.value,
    required this.tone,
    required this.fraction,
    required this.count,
    required this.target,
  });

  final HealthCheck check;
  final String label;
  final String value;
  final HealthTone? tone;
  final double fraction;
  final String count;
  final String target;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Padding(
      key: Key('health_rate_${check.name}'),
      padding: const EdgeInsets.only(top: SoSpace.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _Label(label: label, check: check),
              ),
              Text(
                value,
                style: context.soText.metricSm.copyWith(
                  color: tone?.color(c) ?? c.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: SoSpace.s4),
          SoProgressBar(
            value: fraction,
            color: tone?.color(c) ?? c.muted,
            semanticsLabel: '$label $value',
          ),
          const SizedBox(height: SoSpace.s4),
          Wrap(
            spacing: SoSpace.s8,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(count, style: context.textTheme.bodySmall),
              Text(target, style: context.textTheme.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlatformCard extends StatelessWidget {
  const _PlatformCard({
    super.key,
    required this.platform,
    required this.period,
    required this.children,
    this.estimated = false,
  });

  final Platform platform;
  final String period;
  final bool estimated;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: SoSpace.card,
    decoration: SoShape.card(context.soColors),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: SoSpace.s8,
          runSpacing: SoSpace.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SoChannelTag(platform: platform),
            SoStatusTag(label: period, status: SoStatus.neutral),
            if (estimated)
              SoStatusTag(
                label: context.l10n.healthEstimated,
                status: SoStatus.warning,
              ),
          ],
        ),
        ...children,
      ],
    ),
  );
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: SoSpace.s12),
    child: SoBanner(tone: SoBannerTone.info, title: title, message: message),
  );
}

/// Ghi chú đơn sắp hạn cuối thẻ sàn (cảnh báo khi > 0).
class _DueSoonNote extends StatelessWidget {
  const _DueSoonNote({
    super.key,
    required this.count,
    required this.title,
    required this.note,
  });

  final int count;
  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Padding(
      padding: const EdgeInsets.only(top: SoSpace.s12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            LucideIcons.clock3,
            size: SoSize.iconSmall,
            color: count > 0 ? c.warning : c.muted,
          ),
          const SizedBox(width: SoSpace.s8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.textTheme.labelLarge),
                Text(note, style: context.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ShopeeCard extends StatelessWidget {
  const _ShopeeCard({required this.data});

  final ShopeeHealth? data;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final s = data;
    final available = s?.available ?? false;
    String rateCount(RateMetric? m, String Function(int) affected) {
      final parts = [
        if (m?.affectedCount case final n?) affected(n),
        if (m?.last case final last?) l10n.healthLastPeriod(_pct(last)),
      ];
      return parts.isEmpty ? l10n.healthOfficialShopee : parts.join(' · ');
    }

    String target(RateMetric? m) => l10n.healthTarget(
      m?.comparator ?? '<',
      Formatters.number(m?.target ?? HealthRules.shopeeTarget),
    );

    final penaltyTone = HealthRules.penaltyTone(s?.penaltyPoints);
    return _PlatformCard(
      key: const Key('health_shopee'),
      platform: Platform.shopee,
      period: s?.weekLabel == null
          ? l10n.healthLatestWeek
          : l10n.healthWeek(s!.weekLabel!),
      children: [
        if (!available)
          _Unavailable(
            title: l10n.healthShopeeUnavailable,
            message: s?.unavailableReason ?? l10n.healthShopeeUnavailableHint,
          )
        else ...[
          const SizedBox(height: SoSpace.s12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Label(
                      label: l10n.healthPenaltyLabel,
                      check: HealthCheck.shopeePenalty,
                    ),
                    if (s!.quarterLabel case final q?)
                      Text(
                        l10n.healthQuarter(q),
                        style: context.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              Text(
                key: const Key('health_penalty_points'),
                l10n.healthPoints(s.penaltyPoints ?? 0),
                style: context.soText.metric.copyWith(
                  color:
                      penaltyTone?.color(context.soColors) ??
                      context.soColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: SoSpace.s8),
          Align(
            alignment: Alignment.centerLeft,
            child: SoStatusTag(
              label: s.ongoingPunishments > 0
                  ? l10n.healthPunishments(s.ongoingPunishments)
                  : l10n.healthNoPunishments,
              status: s.ongoingPunishments > 0
                  ? SoStatus.danger
                  : SoStatus.success,
            ),
          ),
          const SizedBox(height: SoSpace.s8),
          if (s.penaltyEvents.isEmpty)
            Text(l10n.healthNoPenaltyEvents, style: context.textTheme.bodySmall)
          else
            for (final e in s.penaltyEvents.take(4))
              Text(
                l10n.healthPenaltyEvent(
                  e.issuedAt == null ? '—' : Formatters.date(e.issuedAt),
                  e.points,
                  e.label,
                ),
                style: context.textTheme.bodySmall,
              ),
          _RateRow(
            check: HealthCheck.shopeeLsr,
            label: l10n.healthLsr,
            value: _pct(s.lsr?.current),
            tone: HealthRules.rateTone(
              s.lsr?.current,
              s.lsr?.target ?? HealthRules.shopeeTarget,
            ),
            fraction: HealthRules.barFraction(s.lsr?.current),
            count: rateCount(s.lsr, l10n.healthLateOrders),
            target: target(s.lsr),
          ),
          _RateRow(
            check: HealthCheck.shopeeNfr,
            label: l10n.healthNfr,
            value: _pct(s.nfr?.current),
            tone: HealthRules.rateTone(
              s.nfr?.current,
              s.nfr?.target ?? HealthRules.shopeeTarget,
            ),
            fraction: HealthRules.barFraction(s.nfr?.current),
            count: rateCount(s.nfr, l10n.healthSellerFault),
            target: target(s.nfr),
          ),
        ],
        _DueSoonNote(
          key: const Key('health_shopee_due'),
          count: s?.dueSoon ?? 0,
          title: l10n.healthShopeeDueSoon(s?.dueSoon ?? 0),
          note: available && (s?.lateOrdersCount ?? 0) > 0
              ? l10n.healthShopeeOverdue(s!.lateOrdersCount)
              : l10n.healthDueSoonFallback,
        ),
      ],
    );
  }
}

class _TiktokCard extends StatelessWidget {
  const _TiktokCard({required this.data});

  final TiktokHealth? data;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = data;
    final available = t?.available ?? false;
    final checked = t?.checkedOrders ?? 0;
    return _PlatformCard(
      key: const Key('health_tiktok'),
      platform: Platform.tiktokShop,
      period: t?.windowLabel ?? l10n.healthHint7Days,
      estimated: true,
      children: [
        if (!available)
          _Unavailable(
            title: l10n.healthTiktokUnavailable,
            message: t?.unavailableReason ?? l10n.healthTiktokUnavailableHint,
          )
        else ...[
          _RateRow(
            check: HealthCheck.tiktokLdr,
            label: l10n.healthTiktokLdr,
            value: _pct(t!.estimatedLdr),
            tone: HealthRules.rateTone(
              t.estimatedLdr,
              HealthRules.tiktokLdrTarget,
            ),
            fraction: HealthRules.barFraction(t.estimatedLdr),
            count: l10n.healthTiktokLdrCount(t.lateDispatchCount, checked),
            target: l10n.healthTarget('<', '4'),
          ),
          _RateRow(
            check: HealthCheck.tiktokSfcr,
            label: l10n.healthTiktokSfcr,
            value: t.sfcrEstimated ? _pct(t.estimatedSfcr) : '—',
            tone: t.sfcrEstimated
                ? HealthRules.rateTone(
                    t.estimatedSfcr,
                    HealthRules.tiktokSfcrTarget,
                  )
                : null,
            fraction: t.sfcrEstimated
                ? HealthRules.barFraction(t.estimatedSfcr)
                : 0,
            count: t.sfcrEstimated
                ? l10n.healthTiktokSfcrCount(t.sfcrOrders, checked)
                : l10n.healthTiktokSfcrMissing,
            target: l10n.healthTarget('<', Formatters.number(2.5)),
          ),
          _RateRow(
            check: HealthCheck.tiktokCollection,
            label: l10n.healthTiktokCollection,
            value: t.collectionEstimated ? _pct(t.collectionDelayRate) : '—',
            tone: t.collectionEstimated
                ? HealthRules.rateTone(
                    t.collectionDelayRate,
                    HealthRules.tiktokCollectionTarget,
                  )
                : null,
            fraction: t.collectionEstimated
                ? HealthRules.barFraction(t.collectionDelayRate)
                : 0,
            count: t.collectionEstimated
                ? l10n.healthTiktokLdrCount(t.lateCollectionCount, checked)
                : l10n.healthTiktokCollectionMissing,
            target: l10n.healthTiktokCollectionTarget,
          ),
        ],
        _DueSoonNote(
          key: const Key('health_tiktok_due'),
          count: t?.dueSoon ?? 0,
          title: l10n.healthTiktokDueSoon(t?.dueSoon ?? 0),
          note: l10n.healthTiktokDueSoonNote,
        ),
        if (available) ...[
          const SizedBox(height: SoSpace.s12),
          Text(l10n.healthTiktokFootnote, style: context.textTheme.bodySmall),
        ],
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../account/presentation/account_providers.dart';
import '../../account/presentation/account_widgets.dart';
import '../domain/subscription.dart';
import 'checkout_sheet.dart';
import 'subscription_providers.dart';
import '../../../l10n/l10n.dart';

/// T-40 Gói dịch vụ (chỉ Tenant Admin, chặn ở `resolveRedirect`; BE không
/// kiểm role cho `/tenants/subscription/*`, lỗi P2).
///
/// Thẻ kính: tên gói, trạng thái, hạn, số ngày còn lại (theo
/// `/subscription/status`; M-51 vẫn theo `planType` của `tenants/me`, xem
/// lỗi P5). Thẻ trắng "Mức đã dùng" (luôn mẫu, lỗi P3). Nhóm "Hóa đơn". Nút
/// Thanh toán / Nâng cấp PRO chỉ khi [SubscriptionSummary.canPay]. "Đổi gói"
/// (hạ cấp) BE chưa có nên không hiện.
class SubscriptionScreen extends ConsumerWidget {
  const SubscriptionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(subscriptionStatusProvider);
    final summary = async.value;
    final remote = ref.watch(subscriptionUseRemoteProvider);

    return SoScaffold(
      scrollable: summary != null || async.hasError,
      appBar: SoAppBar(title: context.l10n.moreSubscription),
      bottomBar: summary != null && summary.canPay
          ? SoActionBar(
              primary: SoButton(
                key: const Key('plan_pay'),
                label: summary.status == PlanStatus.free
                    ? context.l10n.planUpgrade
                    : context.l10n.planPay,
                onPressed: () => _openCheckout(context, ref),
              ),
            )
          : null,
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (!remote) ...[
                SoMockBanner(message: context.l10n.planMockNote),
                const SizedBox(height: SoSpace.s16),
              ],
              if (summary != null)
                _Body(summary: summary, remote: remote)
              else if (async.hasError && !async.isLoading)
                SoEmptyState.error(
                  key: const Key('plan_error'),
                  title: context.l10n.planLoadFailed,
                  message: context.l10n.errCheckConnection,
                  onAction: () => ref.invalidate(subscriptionStatusProvider),
                )
              else
                const _Skeleton(),
            ],
          ),
        ),
      ],
    );
  }

  /// Đóng sheet với `true` = đã thanh toán: tải lại gói, hóa đơn và
  /// `tenants/me` (để M-51 mở khóa).
  Future<void> _openCheckout(BuildContext context, WidgetRef ref) async {
    final paid = await showCheckoutSheet(context);
    if (paid != true || !context.mounted) return;
    ref
      ..invalidate(subscriptionStatusProvider)
      ..invalidate(subscriptionInvoicesProvider)
      ..invalidate(accountProfileProvider);
    showSoToast(context, context.l10n.planPaidSuccess);
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.summary, required this.remote});

  final SubscriptionSummary summary;
  final bool remote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoices = ref.watch(subscriptionInvoicesProvider);
    final unpaid = [
      for (final i in invoices.value ?? const <Invoice>[])
        if (!i.paid) i,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PlanCard(summary: summary),
        if (unpaid.isNotEmpty) ...[
          const SizedBox(height: SoSpace.s12),
          SoBanner(
            key: const Key('plan_unpaid'),
            tone: SoBannerTone.warning,
            title: context.l10n.planUnpaidCount(unpaid.length),
            message: context.l10n.planUnpaidTotal(
              Formatters.vnd(unpaid.fold<num>(0, (t, i) => t + i.amount)),
            ),
          ),
        ],
        GroupTitle(context.l10n.planUsage),
        // BE thật chưa có API hạn mức (P3): không hiện số mẫu, chỉ báo
        // "Sắp có" ngay tại mục này. Chế độ mẫu vẫn hiện thẻ số liệu mẫu.
        if (remote)
          SoListGroup(
            key: const Key('usage_soon'),
            children: [
              SoListRow(
                title: context.l10n.planQuota,
                subtitle: context.l10n.planQuotaSubtitle,
                icon: LucideIcons.gauge,
                comingSoon: true,
              ),
            ],
          )
        else
          const _UsageCard(),
        GroupTitle(context.l10n.planInvoices),
        _Invoices(async: invoices),
      ],
    );
  }
}

/// Thẻ kính nổi bật duy nhất của màn: tên gói, trạng thái, hạn.
class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.summary});

  final SubscriptionSummary summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final ink2 = context.textTheme.bodyMedium?.copyWith(
      color: context.soColors.ink2,
    );
    final (label, status) = switch (s.status) {
      PlanStatus.free => (context.l10n.planStatusFree, SoStatus.neutral),
      PlanStatus.active => (context.l10n.planStatusActive, SoStatus.success),
      PlanStatus.expiringSoon => (
        context.l10n.planStatusExpiring,
        SoStatus.warning,
      ),
      PlanStatus.expired => (context.l10n.planStatusExpired, SoStatus.danger),
    };
    final end = s.periodEnd;
    final detail = switch (s.status) {
      PlanStatus.free => context.l10n.planFreeDetail,
      PlanStatus.expired =>
        end == null
            ? context.l10n.planExpiredDetail
            : context.l10n.planExpiredOn(Formatters.date(end)),
      _ =>
        end == null
            ? context.l10n.planDaysLeft(s.daysRemaining)
            : context.l10n.planEndsOnDaysLeft(
                Formatters.date(end),
                s.daysRemaining,
              ),
    };
    final name = s.planName.toUpperCase() == 'FREE' ? 'Free' : s.planName;
    // Bản 3: dữ liệu luôn trên thẻ trắng đặc, kính chỉ cho khung.
    return Container(
      key: const Key('plan_card'),
      padding: SoSpace.card,
      decoration: SoShape.card(context.soColors),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.planCurrent, style: context.textTheme.bodySmall),
          const SizedBox(height: SoSpace.s4),
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  key: const Key('plan_name'),
                  style: context.textTheme.titleLarge,
                ),
              ),
              SoStatusTag(
                key: const Key('plan_status'),
                label: label,
                status: status,
              ),
            ],
          ),
          const SizedBox(height: SoSpace.s8),
          Text(detail, key: const Key('plan_detail'), style: ink2),
        ],
      ),
    );
  }
}

/// Thẻ trắng ba hạn mức (dữ liệu mẫu).
class _UsageCard extends ConsumerWidget {
  const _UsageCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(subscriptionUsageProvider).value;
    if (usage == null) {
      return const SoSkeleton(height: 168, radius: SoRadius.lg);
    }
    return Container(
      padding: SoSpace.card,
      decoration: SoShape.card(context.soColors),
      child: Column(
        children: [
          _UsageRow(
            key: const Key('usage_skus'),
            label: context.l10n.planSkus,
            unit: 'SKU',
            quota: usage.skus,
          ),
          const SizedBox(height: SoSpace.s16),
          _UsageRow(
            key: const Key('usage_connections'),
            label: context.l10n.connectMarketplace,
            unit: context.l10n.planConnectionUnit,
            quota: usage.connections,
          ),
          const SizedBox(height: SoSpace.s16),
          _UsageRow(
            key: const Key('usage_storage'),
            label: context.l10n.planImageStorage,
            unit: 'GB',
            quota: usage.imageStorageGb,
          ),
        ],
      ),
    );
  }
}

/// Nhãn + "đã dùng / tối đa" + thanh capsule màu theo [usageLevel].
class _UsageRow extends StatelessWidget {
  const _UsageRow({
    super.key,
    required this.label,
    required this.unit,
    required this.quota,
  });

  final String label;
  final String unit;
  final UsageQuota quota;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final text = context.textTheme;
    final limit = quota.limit;
    final level = usageLevel(quota);
    final (color, note) = switch (level) {
      UsageLevel.normal => (c.brand, null),
      UsageLevel.near => (c.warning, context.l10n.planNearLimit),
      UsageLevel.full => (c.danger, context.l10n.planAtLimit),
    };
    final amount = limit == null
        ? context.l10n.planUnlimited(Formatters.number(quota.used), unit)
        : '${Formatters.number(quota.used)} / ${Formatters.number(limit)} $unit';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: text.titleSmall)),
            Text(amount, style: context.soText.money),
          ],
        ),
        if (limit != null) ...[
          const SizedBox(height: SoSpace.s8),
          SoProgressBar(
            value: limit <= 0 ? 1 : quota.used / limit,
            color: color,
            semanticsLabel: '$label $amount${note == null ? '' : ', $note'}',
          ),
        ],
        if (note != null) ...[
          const SizedBox(height: SoSpace.s4),
          Text(note, style: text.bodySmall?.copyWith(color: color)),
        ],
      ],
    );
  }
}

/// Nhóm "Hóa đơn": đang tải / lỗi + Thử lại / rỗng / danh sách.
class _Invoices extends ConsumerWidget {
  const _Invoices({required this.async});

  final AsyncValue<List<Invoice>> async;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = async.value;
    if (list == null) {
      if (async.hasError && !async.isLoading) {
        return SoBanner(
          key: const Key('invoices_error'),
          tone: SoBannerTone.danger,
          title: context.l10n.planInvoicesLoadFailed,
          actionLabel: context.l10n.retry,
          onAction: () => ref.invalidate(subscriptionInvoicesProvider),
        );
      }
      return const SoSkeletonList(count: 3);
    }
    if (list.isEmpty) {
      return Text(
        context.l10n.planNoInvoices,
        key: const Key('invoices_empty'),
        style: context.textTheme.bodyMedium?.copyWith(
          color: context.soColors.ink2,
        ),
      );
    }
    return SoListGroup(
      children: [for (final i in list) _InvoiceRow(invoice: i)],
    );
  }
}

class _InvoiceRow extends StatelessWidget {
  const _InvoiceRow({required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context) {
    final i = invoice;
    final text = context.textTheme;
    final (start, end) = (i.periodStart, i.periodEnd);
    final paidAt = i.paidAt;
    final due = i.dueDate;
    final parts = [
      if (start != null && end != null)
        '${Formatters.date(start)} – ${Formatters.date(end)}',
      if (i.paid && paidAt != null)
        context.l10n.invoicePaidOn(Formatters.date(paidAt)),
      if (!i.paid && due != null) context.l10n.invoiceDue(Formatters.date(due)),
    ];
    return Container(
      key: Key('invoice_${i.code}'),
      color: context.soColors.surface,
      padding: SoSpace.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(child: SoCodeTag(i.code)),
              const SizedBox(width: SoSpace.s12),
              const Spacer(),
              Text(Formatters.vnd(i.amount), style: context.soText.money),
            ],
          ),
          const SizedBox(height: SoSpace.s8),
          Row(
            children: [
              Expanded(child: Text(parts.join(' · '), style: text.bodySmall)),
              const SizedBox(width: SoSpace.s8),
              i.paid
                  ? SoStatusTag(
                      label: context.l10n.invoicePaid,
                      status: SoStatus.success,
                    )
                  : SoStatusTag(
                      label: context.l10n.invoiceUnpaid,
                      status: SoStatus.warning,
                    ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Skeleton cùng hình thẻ gói + thẻ mức dùng + nhóm hóa đơn.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SoSkeleton(height: 104, radius: SoRadius.lg),
      SizedBox(height: SoSpace.group + 28),
      SoSkeleton(height: 168, radius: SoRadius.lg),
      SizedBox(height: SoSpace.group + 28),
      SoSkeletonList(count: 3),
    ],
  );
}

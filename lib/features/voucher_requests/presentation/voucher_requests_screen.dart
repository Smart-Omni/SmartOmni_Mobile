import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/voucher_request.dart';
import 'voucher_request_providers.dart';

String rewardStatusLabel(AppLocalizations l10n, RewardStatus s, String? raw) =>
    switch (s) {
      RewardStatus.pending => l10n.vrStatusPending,
      RewardStatus.processing => l10n.vrStatusProcessing,
      RewardStatus.issued => l10n.vrStatusIssued,
      RewardStatus.failed => l10n.vrStatusFailed,
      RewardStatus.rejected => l10n.vrStatusRejected,
      RewardStatus.other => raw ?? '—',
    };

SoStatus _tone(RewardStatus s) => switch (s) {
  RewardStatus.issued => SoStatus.success,
  RewardStatus.pending || RewardStatus.processing => SoStatus.warning,
  RewardStatus.failed || RewardStatus.rejected => SoStatus.danger,
  RewardStatus.other => SoStatus.neutral,
};

/// M-81 Yêu cầu voucher (Tenant Admin, Manager), như web
/// `MerchantVoucherRequests`: khách đã nhận voucher theo mốc hạng: mốc /
/// chiến dịch, sàn và gian hàng, mã khách, mã voucher, trạng thái, ngày; lý
/// do khi lỗi. 3 chỉ số, tìm, lọc trạng thái và sàn (từ dữ liệu).
class VoucherRequestsScreen extends ConsumerStatefulWidget {
  const VoucherRequestsScreen({super.key});

  @override
  ConsumerState<VoucherRequestsScreen> createState() =>
      _VoucherRequestsScreenState();
}

class _VoucherRequestsScreenState extends ConsumerState<VoucherRequestsScreen> {
  RewardStatus? _status;
  Platform? _platform;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(voucherRequestsProvider);
    return SoScaffold(
      onRefresh: () => ref.refresh(voucherRequestsProvider.future),
      appBar: SoAppBar(title: l10n.vrTitle),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (!ref.watch(voucherRequestsUseRemoteProvider)) ...[
                SoMockBanner(
                  key: const Key('vr_mock_banner'),
                  message: l10n.vrMockNote,
                ),
                const SizedBox(height: SoSpace.s12),
              ],
              switch (async) {
                AsyncValue(:final value?) when !async.isLoading => _body(
                  context,
                  value,
                ),
                AsyncError(:final error) when !async.isLoading =>
                  SoEmptyState.error(
                    key: const Key('vr_error'),
                    title: l10n.vrLoadFailed,
                    message: AsyncValueView.errorMessage(error),
                    actionLabel: l10n.retry,
                    onAction: () => ref.invalidate(voucherRequestsProvider),
                  ),
                _ => const SoSkeletonList(count: 4),
              },
            ],
          ),
        ),
      ],
    );
  }

  Widget _body(BuildContext context, List<VoucherRequest> all) {
    final l10n = context.l10n;
    final statuses = {for (final r in all) r.status}.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    final platforms = {for (final r in all) ?r.platform}.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    final rows = VoucherRequestRules.filter(
      all,
      status: _status,
      platform: _platform,
      query: _query,
    );
    Widget chips(List<Widget> children) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (i, c) in children.indexed) ...[
            if (i > 0) const SizedBox(width: SoSpace.s8),
            c,
          ],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SoStatTile(
                label: l10n.vrMetricListed,
                value: '${all.length}',
              ),
            ),
            const SizedBox(width: SoSpace.s8),
            Expanded(
              child: SoStatTile(
                label: l10n.vrMetricWaiting,
                value: '${all.where((r) => r.status.waiting).length}',
              ),
            ),
            const SizedBox(width: SoSpace.s8),
            Expanded(
              child: SoStatTile(
                label: l10n.vrMetricIssued,
                value:
                    '${all.where((r) => r.status == RewardStatus.issued).length}',
              ),
            ),
          ],
        ),
        const SizedBox(height: SoSpace.s16),
        SoTextField(
          key: const Key('vr_search'),
          label: l10n.vrSearch,
          prefix: const Icon(LucideIcons.search),
          textInputAction: TextInputAction.search,
          onChanged: (q) => setState(() => _query = q),
        ),
        const SizedBox(height: SoSpace.s12),
        chips([
          SoFilterChip(
            key: const Key('vr_status_all'),
            label: l10n.vchAllStatuses,
            selected: _status == null,
            onSelected: () => setState(() => _status = null),
          ),
          for (final s in statuses)
            SoFilterChip(
              key: Key('vr_status_${s.name}'),
              label: rewardStatusLabel(l10n, s, null),
              selected: _status == s,
              onSelected: () => setState(() => _status = s),
            ),
        ]),
        if (platforms.length > 1) ...[
          const SizedBox(height: SoSpace.s8),
          chips([
            SoFilterChip(
              key: const Key('vr_platform_all'),
              label: l10n.vrAllPlatforms,
              selected: _platform == null,
              onSelected: () => setState(() => _platform = null),
            ),
            for (final p in platforms)
              SoFilterChip(
                key: Key('vr_platform_${p.name}'),
                label: p.label,
                selected: _platform == p,
                onSelected: () => setState(() => _platform = p),
              ),
          ]),
        ],
        const SizedBox(height: SoSpace.s16),
        if (rows.isEmpty)
          Text(
            key: const Key('vr_empty'),
            all.isEmpty ? l10n.vrEmpty : l10n.vrNoMatch,
            style: context.textTheme.bodyMedium,
          )
        else
          SoListGroup(
            key: const Key('vr_list'),
            children: [for (final r in rows) _RequestRow(request: r)],
          ),
      ],
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({required this.request});

  final VoucherRequest request;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.soColors;
    final r = request;
    final where = [?r.platform?.label, ?r.shopName].join(' · ');
    return ColoredBox(
      key: Key('vr_${r.id}'),
      color: c.surface,
      child: Padding(
        padding: SoSpace.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.campaignName, style: context.textTheme.titleMedium),
            if (where.isNotEmpty)
              Text(where, style: context.textTheme.bodySmall),
            const SizedBox(height: SoSpace.s4),
            Text(
              [
                r.customerId == null
                    ? l10n.vrCustomerUnknown
                    : l10n.vrCustomer(r.customerId!),
                if (r.discountPercent != null)
                  l10n.vrDiscount(Formatters.number(r.discountPercent!)),
              ].join(' · '),
              style: context.textTheme.bodyMedium,
            ),
            Text(
              r.issuedAt != null && r.status == RewardStatus.issued
                  ? l10n.vrIssuedAt(Formatters.dateTime(r.issuedAt))
                  : l10n.vrRequestedAt(Formatters.dateTime(r.requestedAt)),
              style: context.textTheme.bodySmall,
            ),
            if (r.failureReason case final reason?)
              Padding(
                padding: const EdgeInsets.only(top: SoSpace.s4),
                child: Text(
                  reason,
                  style: context.textTheme.bodySmall?.copyWith(color: c.danger),
                ),
              ),
            const SizedBox(height: SoSpace.s8),
            Wrap(
              spacing: SoSpace.s8,
              runSpacing: SoSpace.s4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SoStatusTag(
                  label: rewardStatusLabel(l10n, r.status, r.statusCode),
                  status: _tone(r.status),
                ),
                if (r.code case final code?) SoCodeTag(code),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

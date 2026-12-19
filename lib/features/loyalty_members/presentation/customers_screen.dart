import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../account/presentation/account_widgets.dart';
import '../../voucher_requests/presentation/voucher_requests_screen.dart'
    show rewardStatusLabel;
import '../../voucher_requests/domain/voucher_request.dart';
import '../domain/loyalty_member.dart';
import 'loyalty_member_providers.dart';

/// Hạng của khách: tên BE trả, màu theo hạng (tên lạ dùng màu Standard).
class _Tier extends StatelessWidget {
  const _Tier(this.member);

  final LoyaltyMember member;

  @override
  Widget build(BuildContext context) =>
      SoTierBadge(tier: member.tier, label: member.tierName);
}

/// M-82 Khách hàng (Tenant Admin, Manager), như web: 3 chỉ số cả cửa hàng,
/// tìm trên BE theo tên / mã thành viên / email / SĐT (debounce), cuộn vô
/// hạn. Chạm khách mở M-83.
class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  /// Chờ người dùng ngừng gõ rồi mới gọi BE.
  static const debounce = Duration(milliseconds: 400);

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  static const _loadMoreExtent = 600.0;

  final _scroll = ScrollController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  LoyaltyMemberListNotifier get _list =>
      ref.read(loyaltyMemberListProvider.notifier);

  void _maybeLoadMore() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter < _loadMoreExtent) _list.loadMore();
  }

  void _onQuery(String q) {
    _debounce?.cancel();
    _debounce = Timer(CustomersScreen.debounce, () {
      if (mounted) unawaited(_list.setQuery(q));
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(loyaltyMemberListProvider);
    ref.listen(loyaltyMemberListProvider, (_, next) {
      if (next.hasMore && !next.loadingMore) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _maybeLoadMore();
        });
      }
    });
    final l10n = context.l10n;
    final summary = state.summary;
    return SoScaffold(
      controller: _scroll,
      onRefresh: state.loading ? null : _list.refresh,
      appBar: SoAppBar(title: l10n.custTitle),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (!ref.watch(loyaltyMembersUseRemoteProvider)) ...[
                SoMockBanner(
                  key: const Key('cust_mock_banner'),
                  message: l10n.custMockNote,
                ),
                const SizedBox(height: SoSpace.s12),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, (key, label, value)) in [
                    ('members', l10n.custMetricMembers, summary?.members),
                    ('earned', l10n.custMetricEarned, summary?.earned),
                    ('consented', l10n.custMetricConsented, summary?.consented),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: SoSpace.s8),
                    Expanded(
                      child: SoStatTile(
                        key: Key('cust_metric_$key'),
                        label: label,
                        value: value == null ? '—' : Formatters.number(value),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: SoSpace.s16),
              SoTextField(
                key: const Key('cust_search'),
                label: l10n.custSearch,
                prefix: const Icon(LucideIcons.search),
                textInputAction: TextInputAction.search,
                onChanged: _onQuery,
              ),
              const SizedBox(height: SoSpace.s16),
              if (state.loading)
                const SoListGroup(children: [SoSkeletonList(count: 4)])
              else if (state.error case final error?)
                SoEmptyState.error(
                  key: const Key('cust_error'),
                  title: l10n.custLoadFailed,
                  message: AsyncValueView.errorMessage(error),
                  actionLabel: l10n.retry,
                  onAction: _list.refresh,
                )
              else if (state.items.isEmpty)
                SoEmptyState(
                  key: const Key('cust_empty'),
                  icon: LucideIcons.users,
                  title: state.query.isEmpty
                      ? l10n.custEmpty
                      : l10n.custNoMatch,
                )
              else
                SoListGroup(
                  key: const Key('cust_list'),
                  children: [
                    for (final m in state.items) _MemberRow(member: m),
                  ],
                ),
              _ListFooter(state: state),
            ],
          ),
        ),
      ],
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member});

  final LoyaltyMember member;

  @override
  Widget build(BuildContext context) {
    final m = member;
    final l10n = context.l10n;
    final c = context.soColors;
    final text = context.textTheme;
    return Material(
      color: c.surface,
      child: InkWell(
        key: Key('cust_${m.customerId}'),
        onTap: () => context.push(Routes.merchantCustomer(m.customerId)),
        child: Padding(
          padding: SoSpace.card,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium,
                    ),
                    if (m.memberCode case final code?)
                      Text(
                        code,
                        style: context.soText.code.copyWith(color: c.ink2),
                      ),
                    const SizedBox(height: SoSpace.s4),
                    Text(
                      [
                        l10n.custPoints(Formatters.number(m.totalPoints)),
                        l10n.custOrders(m.claimedOrders),
                        Formatters.vnd(m.totalSpent),
                      ].join(' · '),
                      style: text.bodySmall?.copyWith(color: c.ink2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: SoSpace.s8),
              _Tier(m),
              const SizedBox(width: SoSpace.s4),
              Icon(
                LucideIcons.chevronRight,
                size: SoSize.iconSmall,
                color: c.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ListFooter extends ConsumerWidget {
  const _ListFooter({required this.state});

  final LoyaltyMemberListState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.loadingMore) {
      return const Padding(
        padding: EdgeInsets.only(top: SoSpace.s12),
        child: SoListGroup(children: [SoSkeletonList(count: 1)]),
      );
    }
    if (state.moreError == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: SoSpace.s12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.custLoadMoreFailed,
              style: context.textTheme.bodySmall?.copyWith(
                color: context.soColors.ink2,
              ),
            ),
          ),
          SoButton.secondary(
            key: const Key('cust_load_more_retry'),
            label: context.l10n.retry,
            size: SoButtonSize.small,
            onPressed: ref.read(loyaltyMemberListProvider.notifier).loadMore,
          ),
        ],
      ),
    );
  }
}

/// M-83 Chi tiết khách: hồ sơ (huy hiệu email đã xác minh / đồng ý chia sẻ),
/// chi tiêu theo sàn, đơn đã tích điểm, voucher. Email / SĐT hiện đúng như
/// BE trả (BE đã che khi khách chưa đồng ý).
class CustomerDetailScreen extends ConsumerWidget {
  const CustomerDetailScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(loyaltyMemberDetailProvider(id));
    final name = async.value?.customer.displayName;
    return SoScaffold(
      onRefresh: () => ref.refresh(loyaltyMemberDetailProvider(id).future),
      appBar: SoAppBar(title: name ?? l10n.custTitle),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (!ref.watch(loyaltyMembersUseRemoteProvider)) ...[
                SoMockBanner(message: l10n.custMockNote),
                const SizedBox(height: SoSpace.s12),
              ],
              switch (async) {
                AsyncValue(:final value?) => _DetailBody(detail: value),
                AsyncError(:final error) => SoEmptyState.error(
                  key: const Key('cust_detail_error'),
                  title: l10n.custDetailLoadFailed,
                  message: AsyncValueView.errorMessage(error),
                  actionLabel: l10n.retry,
                  onAction: () =>
                      ref.invalidate(loyaltyMemberDetailProvider(id)),
                ),
                _ => const SoSkeletonList(count: 4),
              },
            ],
          ),
        ),
      ],
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({required this.detail});

  final LoyaltyMemberDetail detail;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.soColors;
    final text = context.textTheme;
    final m = detail.customer;
    Widget info(String key, String label, String? value, {Widget? end}) =>
        ColoredBox(
          key: Key('cust_detail_$key'),
          color: c.surface,
          child: Padding(
            padding: SoSpace.card,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: text.bodyMedium?.copyWith(color: c.ink2),
                  ),
                ),
                const SizedBox(width: SoSpace.s8),
                Flexible(
                  flex: 2,
                  child:
                      end ??
                      Text(
                        value ?? '—',
                        textAlign: TextAlign.end,
                        style: text.bodyMedium,
                      ),
                ),
              ],
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(m.displayName, style: text.titleLarge)),
            _Tier(m),
          ],
        ),
        const SizedBox(height: SoSpace.s8),
        Wrap(
          spacing: SoSpace.s8,
          runSpacing: SoSpace.s4,
          children: [
            if (m.emailVerified)
              SoStatusTag(
                key: const Key('cust_badge_verified'),
                label: l10n.custEmailVerified,
                status: SoStatus.success,
              ),
            if (m.contactConsent)
              SoStatusTag(
                key: const Key('cust_badge_consent'),
                label: l10n.custConsented,
                status: SoStatus.success,
              ),
          ],
        ),
        const SizedBox(height: SoSpace.s16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SoStatTile(
                label: l10n.custPointsLabel,
                value: Formatters.number(m.totalPoints),
              ),
            ),
            const SizedBox(width: SoSpace.s8),
            Expanded(
              child: SoStatTile(
                label: l10n.custOrdersLabel,
                value: Formatters.number(m.claimedOrders),
              ),
            ),
            const SizedBox(width: SoSpace.s8),
            Expanded(
              child: SoStatTile(
                label: l10n.custTotalSpent,
                value: Formatters.compactVnd(m.totalSpent),
              ),
            ),
          ],
        ),
        GroupTitle(l10n.custProfile),
        SoListGroup(
          children: [
            if (m.memberCode case final code?)
              info(
                'code',
                l10n.memberCodeLabel,
                code,
                end: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(child: SoCodeTag(code)),
                    _CopyButton(code: code),
                  ],
                ),
              ),
            info('email', l10n.email, m.email),
            info('phone', l10n.custPhone, m.phone),
            info('joined', l10n.custJoinedAt, Formatters.date(m.joinedAt)),
            info(
              'last',
              l10n.custLastClaimedAt,
              m.lastClaimedAt == null
                  ? null
                  : Formatters.dateTime(m.lastClaimedAt),
            ),
          ],
        ),
        if (!m.contactConsent)
          Padding(
            padding: const EdgeInsets.only(top: SoSpace.s8),
            child: Text(
              l10n.custNoConsentNote,
              key: const Key('cust_no_consent_note'),
              style: text.bodySmall?.copyWith(color: c.ink2),
            ),
          ),
        GroupTitle(l10n.custSpendByPlatform),
        if (detail.spendByPlatform.isEmpty)
          Text(l10n.custNoSpend, style: text.bodyMedium)
        else
          SoListGroup(
            key: const Key('cust_spend'),
            children: [
              for (final s in detail.spendByPlatform)
                SoListRow(
                  title: s.platform?.label ?? s.platformCode ?? '—',
                  subtitle: l10n.custOrders(s.orders),
                  trailing: Text(
                    Formatters.vnd(s.amount),
                    style: text.titleSmall,
                  ),
                ),
            ],
          ),
        GroupTitle(l10n.custClaimedOrders),
        if (detail.orders.isEmpty)
          Text(l10n.custNoOrders, style: text.bodyMedium)
        else
          SoListGroup(
            key: const Key('cust_orders'),
            children: [
              for (final o in detail.orders)
                SoListRow(
                  title: o.platformOrderId ?? '#${o.orderId ?? '—'}',
                  subtitle: [
                    ?(o.platform?.label ?? o.platformCode),
                    Formatters.dateTime(o.claimedAt),
                  ].join(' · '),
                  trailing: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(Formatters.vnd(o.amount), style: text.titleSmall),
                      Text(
                        l10n.custPointsGained(Formatters.number(o.points)),
                        style: text.bodySmall?.copyWith(color: c.success),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        GroupTitle(l10n.custVouchers),
        if (detail.vouchers.isEmpty)
          Text(l10n.custNoVouchers, style: text.bodyMedium)
        else
          SoListGroup(
            key: const Key('cust_vouchers'),
            children: [
              for (final v in detail.vouchers) _VoucherRow(voucher: v),
            ],
          ),
      ],
    );
  }
}

class _VoucherRow extends StatelessWidget {
  const _VoucherRow({required this.voucher});

  final VoucherRequest voucher;

  @override
  Widget build(BuildContext context) {
    final v = voucher;
    final l10n = context.l10n;
    final text = context.textTheme;
    return ColoredBox(
      key: Key('cust_voucher_${v.id}'),
      color: context.soColors.surface,
      child: Padding(
        padding: SoSpace.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(v.campaignName, style: text.titleMedium),
            Text(
              [
                ?v.platform?.label,
                Formatters.dateTime(v.issuedAt ?? v.requestedAt),
              ].join(' · '),
              style: text.bodySmall,
            ),
            const SizedBox(height: SoSpace.s8),
            Row(
              children: [
                SoStatusTag(
                  label: rewardStatusLabel(l10n, v.status, v.statusCode),
                  status: switch (v.status) {
                    RewardStatus.issued => SoStatus.success,
                    RewardStatus.pending ||
                    RewardStatus.processing => SoStatus.warning,
                    RewardStatus.failed ||
                    RewardStatus.rejected => SoStatus.danger,
                    RewardStatus.other => SoStatus.neutral,
                  },
                ),
                if (v.code case final code?) ...[
                  const SizedBox(width: SoSpace.s8),
                  Flexible(child: SoCodeTag(code)),
                  _CopyButton(code: code, keyName: 'cust_voucher_copy_${v.id}'),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CopyButton extends StatelessWidget {
  const _CopyButton({required this.code, this.keyName = 'cust_code_copy'});

  final String code;
  final String keyName;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return IconButton(
      key: Key(keyName),
      tooltip: l10n.copy,
      icon: const Icon(LucideIcons.copy, size: SoSize.iconSmall),
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: code));
        if (context.mounted) showSoToast(context, l10n.accountStoreCodeCopied);
      },
    );
  }
}

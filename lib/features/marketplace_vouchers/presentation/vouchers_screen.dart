import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/marketplace_voucher.dart';
import 'marketplace_voucher_providers.dart';
import 'shopee_voucher_form.dart';
import 'voucher_detail_sheet.dart';

enum _Channel { shopee, tiktok }

String voucherStatusLabel(
  AppLocalizations l10n,
  VoucherStatus s,
  String? raw,
) => switch (s) {
  VoucherStatus.ongoing => l10n.vchStatusOngoing,
  VoucherStatus.active => l10n.vchStatusActive,
  VoucherStatus.upcoming => l10n.vchStatusUpcoming,
  VoucherStatus.expired => l10n.vchStatusExpired,
  VoucherStatus.inactive => l10n.vchStatusInactive,
  VoucherStatus.closed => l10n.vchStatusClosed,
  VoucherStatus.other => raw ?? '—',
};

SoStatus voucherTone(VoucherStatus s) => switch (s) {
  VoucherStatus.ongoing || VoucherStatus.active => SoStatus.success,
  VoucherStatus.upcoming => SoStatus.info,
  _ => SoStatus.neutral,
};

/// "15% (tối đa 50.000 ₫)" hoặc "20.000 ₫".
String shopeeDiscountText(AppLocalizations l10n, ShopeeVoucher v) =>
    v.percentOff && v.percentage != null
    ? '${v.percentage}%'
          '${v.maxPrice != null && v.maxPrice! > 0 ? ' ${l10n.vchMaxCap(Formatters.vnd(v.maxPrice))}' : ''}'
    : Formatters.vnd(v.discountAmount ?? 0);

String tiktokDiscountText(AppLocalizations l10n, TiktokVoucher v) =>
    v.percentOff
    ? '${Formatters.number(v.discountValue ?? 0)}%'
          '${v.maxDiscountAmount != null && v.maxDiscountAmount! > 0 ? ' ${l10n.vchMaxCap(Formatters.vnd(v.maxDiscountAmount))}' : ''}'
    : Formatters.vnd(v.discountValue ?? 0);

String shopeeTypeText(AppLocalizations l10n, ShopeeVoucher v) => v.loyalty
    ? l10n.vchTypeLoyalty
    : v.privateVoucher
    ? l10n.vchTypePrivate
    : l10n.vchTypePublic;

/// M-80 Voucher sàn (Tenant Admin, Manager), như web `ShopeeVouchers` và
/// `TiktokVouchers`: segmented Shopee | TikTok Shop, 3 chỉ số, tìm theo tên /
/// mã, lọc trạng thái. Shopee: tạo voucher (nút + trên thanh tiêu đề), chạm
/// voucher xem chi tiết và kết thúc voucher đang diễn ra. TikTok: đồng bộ
/// voucher từ sàn (web không có form tạo).
class VouchersScreen extends ConsumerStatefulWidget {
  const VouchersScreen({super.key});

  @override
  ConsumerState<VouchersScreen> createState() => _VouchersScreenState();
}

class _VouchersScreenState extends ConsumerState<VouchersScreen> {
  _Channel _channel = _Channel.shopee;
  ShopeeVoucherFilter _shopeeFilter = ShopeeVoucherFilter.all;

  /// TikTok lọc tại app theo trạng thái có trong dữ liệu (như web).
  VoucherStatus? _tiktokStatus;
  String _query = '';
  bool _syncing = false;

  Future<void> _create() async {
    final created = await showShopeeVoucherForm(context);
    if (created == null || !mounted) return;
    ref.invalidate(shopeeVouchersProvider);
    showSoToast(context, context.l10n.vchCreated(created.code));
  }

  Future<void> _openShopee(ShopeeVoucher v) async {
    final message = await showShopeeVoucherSheet(context, v);
    if (message == null || !mounted) return;
    ref.invalidate(shopeeVouchersProvider);
    showSoToast(context, message);
  }

  Future<void> _sync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    final l10n = context.l10n;
    try {
      final list = await ref.read(tiktokVoucherRepositoryProvider).sync();
      ref.invalidate(tiktokVouchersProvider);
      if (mounted) showSoToast(context, l10n.vchSynced(list.length));
    } catch (e) {
      if (mounted) {
        showSoToast(
          context,
          l10n.vchSyncFailed(AsyncValueView.errorMessage(e)),
        );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final shopee = _channel == _Channel.shopee;
    return SoScaffold(
      onRefresh: () => shopee
          ? ref.refresh(shopeeVouchersProvider(_shopeeFilter).future)
          : ref.refresh(tiktokVouchersProvider.future),
      appBar: SoAppBar(
        title: l10n.vchTitle,
        actions: [
          if (shopee)
            IconButton(
              key: const Key('vch_create'),
              tooltip: l10n.vchNewShopee,
              icon: const Icon(LucideIcons.plus),
              onPressed: _create,
            )
          else
            IconButton(
              key: const Key('vch_sync'),
              tooltip: l10n.vchSync,
              icon: _syncing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.refreshCw),
              onPressed: _syncing ? null : _sync,
            ),
        ],
      ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (!ref.watch(vouchersUseRemoteProvider)) ...[
                SoMockBanner(
                  key: const Key('vch_mock_banner'),
                  message: l10n.vchMockNote,
                ),
                const SizedBox(height: SoSpace.s12),
              ],
              SoSegmented<_Channel>(
                key: const Key('vch_channel'),
                segments: const [
                  SoSegment(value: _Channel.shopee, label: 'Shopee'),
                  SoSegment(value: _Channel.tiktok, label: 'TikTok Shop'),
                ],
                selected: _channel,
                onChanged: (c) => setState(() {
                  _channel = c;
                  _query = '';
                }),
              ),
              const SizedBox(height: SoSpace.s12),
              SoTextField(
                key: ValueKey('vch_search_${_channel.name}'),
                label: l10n.vchSearch,
                prefix: const Icon(LucideIcons.search),
                textInputAction: TextInputAction.search,
                onChanged: (q) => setState(() => _query = q),
              ),
              const SizedBox(height: SoSpace.s12),
              if (shopee) _shopeeBody(context) else _tiktokBody(context),
            ],
          ),
        ),
      ],
    );
  }

  Widget _metrics(String a, String b, String c, String bLabel, String cLabel) {
    final l10n = context.l10n;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: SoStatTile(label: l10n.vchMetricListed, value: a),
        ),
        const SizedBox(width: SoSpace.s8),
        Expanded(
          child: SoStatTile(label: bLabel, value: b),
        ),
        const SizedBox(width: SoSpace.s8),
        Expanded(
          child: SoStatTile(label: cLabel, value: c),
        ),
      ],
    );
  }

  Widget _error(Object e, VoidCallback retry) => SoEmptyState.error(
    key: const Key('vch_error'),
    title: context.l10n.vchLoadFailed,
    message: AsyncValueView.errorMessage(e),
    actionLabel: context.l10n.retry,
    onAction: retry,
  );

  Widget _shopeeBody(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(shopeeVouchersProvider(_shopeeFilter));
    final chips = _ChipRow(
      children: [
        for (final f in ShopeeVoucherFilter.values)
          SoFilterChip(
            key: Key('vch_filter_${f.code}'),
            label: switch (f) {
              ShopeeVoucherFilter.all => l10n.vchAllStatuses,
              ShopeeVoucherFilter.ongoing => l10n.vchStatusOngoing,
              ShopeeVoucherFilter.upcoming => l10n.vchStatusUpcoming,
              ShopeeVoucherFilter.expired => l10n.vchStatusExpired,
            },
            selected: _shopeeFilter == f,
            onSelected: () => setState(() => _shopeeFilter = f),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        chips,
        const SizedBox(height: SoSpace.s12),
        switch (async) {
          AsyncValue(:final value?) when !async.isLoading => () {
            final rows = [
              for (final v in value)
                if (VoucherRules.matches(_query, v.name, v.code)) v,
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _metrics(
                  '${value.length}',
                  '${value.where((v) => v.status == VoucherStatus.ongoing).length}',
                  Formatters.number(
                    value.fold<int>(0, (s, v) => s + v.currentUsage),
                  ),
                  l10n.vchStatusOngoing,
                  l10n.vchMetricUses,
                ),
                const SizedBox(height: SoSpace.s16),
                if (rows.isEmpty)
                  Text(
                    key: const Key('vch_empty'),
                    value.isEmpty ? l10n.vchEmptyShopee : l10n.vchNoMatch,
                    style: context.textTheme.bodyMedium,
                  )
                else
                  SoListGroup(
                    key: const Key('vch_list'),
                    children: [
                      for (final v in rows)
                        _VoucherRow(
                          key: Key('vch_shopee_${v.id}'),
                          title: v.name,
                          code: v.code,
                          lines: [
                            '${shopeeTypeText(l10n, v)} · ${shopeeDiscountText(l10n, v)}',
                            if ((v.minBasketPrice ?? 0) > 0)
                              l10n.vchMinSpend(
                                Formatters.vnd(v.minBasketPrice),
                              ),
                            l10n.vchUsageLine(
                              '${v.currentUsage} / ${v.usageQuantity ?? 1}',
                              Formatters.dateTime(v.endTime),
                            ),
                          ],
                          status: v.status,
                          statusCode: v.statusCode,
                          onTap: () => _openShopee(v),
                        ),
                    ],
                  ),
              ],
            );
          }(),
          AsyncError(:final error) when !async.isLoading => _error(
            error,
            () => ref.invalidate(shopeeVouchersProvider(_shopeeFilter)),
          ),
          _ => const SoSkeletonList(count: 3),
        },
      ],
    );
  }

  Widget _tiktokBody(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(tiktokVouchersProvider);
    return switch (async) {
      AsyncValue(:final value?) when !async.isLoading => () {
        final statuses = {for (final v in value) v.status}.toList()
          ..sort((a, b) => a.index.compareTo(b.index));
        final rows = [
          for (final v in value)
            if ((_tiktokStatus == null || v.status == _tiktokStatus) &&
                VoucherRules.matches(_query, v.title, v.code))
              v,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ChipRow(
              children: [
                SoFilterChip(
                  key: const Key('vch_tt_all'),
                  label: l10n.vchAllStatuses,
                  selected: _tiktokStatus == null,
                  onSelected: () => setState(() => _tiktokStatus = null),
                ),
                for (final s in statuses)
                  SoFilterChip(
                    key: Key('vch_tt_${s.name}'),
                    label: voucherStatusLabel(l10n, s, null),
                    selected: _tiktokStatus == s,
                    onSelected: () => setState(() => _tiktokStatus = s),
                  ),
              ],
            ),
            const SizedBox(height: SoSpace.s12),
            _metrics(
              '${value.length}',
              '${value.where((v) => v.status.live).length}',
              Formatters.number(
                value.fold<int>(0, (s, v) => s + v.redeemedCount),
              ),
              l10n.vchStatusActive,
              l10n.vchMetricRedeemed,
            ),
            const SizedBox(height: SoSpace.s16),
            if (rows.isEmpty)
              Text(
                key: const Key('vch_empty'),
                value.isEmpty ? l10n.vchEmptyTiktok : l10n.vchNoMatch,
                style: context.textTheme.bodyMedium,
              )
            else
              SoListGroup(
                key: const Key('vch_list'),
                children: [
                  for (final v in rows)
                    _VoucherRow(
                      key: Key('vch_tiktok_${v.key}'),
                      title: v.title,
                      code: v.code,
                      lines: [
                        tiktokDiscountText(l10n, v),
                        if ((v.minOrderAmount ?? 0) > 0)
                          l10n.vchMinSpend(Formatters.vnd(v.minOrderAmount)),
                        l10n.vchUsageLine(
                          v.usageLimit == null
                              ? '${v.redeemedCount}'
                              : '${v.redeemedCount} / ${v.usageLimit}',
                          Formatters.dateTime(v.endTime),
                        ),
                      ],
                      status: v.status,
                      statusCode: v.statusCode,
                    ),
                ],
              ),
          ],
        );
      }(),
      AsyncError(:final error) when !async.isLoading => _error(
        error,
        () => ref.invalidate(tiktokVouchersProvider),
      ),
      _ => const SoSkeletonList(count: 3),
    };
  }
}

/// Hàng voucher: tên, mã, các dòng phụ, nhãn trạng thái dưới cùng (không để
/// bên phải để tên dài và chữ lớn không tràn màn hẹp).
class _VoucherRow extends StatelessWidget {
  const _VoucherRow({
    super.key,
    required this.title,
    required this.code,
    required this.lines,
    required this.status,
    this.statusCode,
    this.onTap,
  });

  final String title;
  final String? code;
  final List<String> lines;
  final VoucherStatus status;
  final String? statusCode;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Material(
      color: c.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: SoSpace.card,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.textTheme.titleMedium),
                    if (code != null) ...[
                      const SizedBox(height: SoSpace.s4),
                      SoCodeTag(code!),
                    ],
                    for (final l in lines)
                      Padding(
                        padding: const EdgeInsets.only(top: SoSpace.s4),
                        child: Text(l, style: context.textTheme.bodySmall),
                      ),
                    const SizedBox(height: SoSpace.s8),
                    SoStatusTag(
                      label: voucherStatusLabel(
                        context.l10n,
                        status,
                        statusCode,
                      ),
                      status: voucherTone(status),
                    ),
                  ],
                ),
              ),
              if (onTap != null)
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

/// Hàng chip lọc cuộn ngang (không xuống dòng), như thanh chip M-20.
class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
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
}

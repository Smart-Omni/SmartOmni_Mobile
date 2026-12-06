import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/settlement.dart';
import 'settlement_providers.dart';

/// Lỗi "TikTok Shop chưa kết nối" (web `isTiktokShopDisconnected`).
bool _disconnected(Object e) =>
    e is ApiException &&
    (e.code == 'TIKTOK_NOT_CONNECTED' ||
        (e.code == null && e.statusCode == 409));

/// T-70 Đối soát TikTok Shop (chỉ Tenant Admin như web; chặn ở
/// `resolveRedirect`). Như web `TiktokSettlements`: khoảng ngày (mặc định 30
/// ngày gần nhất), "Ước tính" khi TikTok không cho đọc sao kê, danh sách 20
/// dòng mỗi trang (trang trước / sau theo `pageToken`). Thêm so với web:
/// nút đồng bộ (`POST /finance/sync`) và chạm một đơn ước tính để xem doanh
/// thu đối soát (`GET /finance/escrow/{orderId}`, như hộp thoại tiền về của
/// web ở đơn TikTok).
class SettlementsScreen extends ConsumerStatefulWidget {
  const SettlementsScreen({super.key});

  @override
  ConsumerState<SettlementsScreen> createState() => _SettlementsScreenState();
}

class _SettlementsScreenState extends ConsumerState<SettlementsScreen> {
  late SettlementRange _range = SettlementRules.defaultRange(
    ref.read(clockProvider)(),
  );
  late SettlementRange _draft = _range;
  bool _rangeError = false;

  /// Token của các trang đã mở; phần tử cuối là trang đang xem.
  final List<String?> _tokens = [null];
  bool _syncing = false;

  (SettlementRange, String?) get _key => (_range, _tokens.last);

  Future<void> _pick(bool from) async {
    final current = from ? _draft.from : _draft.to;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: ref.read(clockProvider)(),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _draft = from
          ? (from: picked, to: _draft.to)
          : (from: _draft.from, to: picked);
      _rangeError = false;
    });
  }

  void _apply() {
    if (!SettlementRules.valid(_draft)) {
      setState(() => _rangeError = true);
      return;
    }
    setState(() {
      _rangeError = false;
      _range = _draft;
      _tokens
        ..clear()
        ..add(null);
    });
  }

  Future<void> _sync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    final l10n = context.l10n;
    try {
      final s = await ref.read(settlementRepositoryProvider).sync(_range);
      ref.invalidate(settlementPageProvider);
      if (mounted) {
        showSoToast(context, l10n.stlSynced(s.settled, s.unsettled, s.failed));
      }
    } catch (e) {
      if (mounted) {
        showSoToast(
          context,
          l10n.stlSyncFailed(AsyncValueView.errorMessage(e)),
        );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(settlementPageProvider(_key));
    return SoScaffold(
      onRefresh: () => ref.refresh(settlementPageProvider(_key).future),
      appBar: SoAppBar(
        title: l10n.stlTitle,
        actions: [
          IconButton(
            key: const Key('stl_sync'),
            tooltip: l10n.stlSync,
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
              if (!ref.watch(settlementsUseRemoteProvider)) ...[
                SoMockBanner(
                  key: const Key('stl_mock_banner'),
                  message: l10n.stlMockNote,
                ),
                const SizedBox(height: SoSpace.s12),
              ],
              _rangeCard(context),
              const SizedBox(height: SoSpace.s16),
              switch (async) {
                AsyncValue(:final value?) when !async.isLoading => _page(
                  context,
                  value,
                ),
                AsyncError(:final error) when !async.isLoading =>
                  _disconnected(error)
                      ? SoEmptyState(
                          key: const Key('stl_disconnected'),
                          icon: LucideIcons.unplug,
                          title: l10n.stlDisconnected,
                          actionLabel: l10n.stlConnect,
                          onAction: () =>
                              context.push(Routes.merchantMarketplace),
                        )
                      : SoEmptyState.error(
                          key: const Key('stl_error'),
                          title: l10n.stlLoadFailed,
                          message: AsyncValueView.errorMessage(error),
                          actionLabel: l10n.retry,
                          onAction: () =>
                              ref.invalidate(settlementPageProvider(_key)),
                        ),
                _ => const SoSkeletonList(count: 4),
              },
            ],
          ),
        ),
      ],
    );
  }

  Widget _rangeCard(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: SoSpace.card,
      decoration: SoShape.card(context.soColors),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoListGroup(
            children: [
              SoListRow(
                key: const Key('stl_from'),
                icon: LucideIcons.calendarDays,
                title: l10n.stlFrom,
                subtitle: Formatters.date(_draft.from),
                onTap: () => _pick(true),
              ),
              SoListRow(
                key: const Key('stl_to'),
                icon: LucideIcons.calendarDays,
                title: l10n.stlTo,
                subtitle: Formatters.date(_draft.to),
                onTap: () => _pick(false),
              ),
            ],
          ),
          if (_rangeError)
            Padding(
              padding: const EdgeInsets.only(top: SoSpace.s8),
              child: Text(
                key: const Key('stl_range_error'),
                l10n.stlInvalidRange,
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.soColors.danger,
                ),
              ),
            ),
          const SizedBox(height: SoSpace.s12),
          SoButton.secondary(
            key: const Key('stl_apply'),
            label: l10n.stlApply,
            onPressed: _apply,
          ),
        ],
      ),
    );
  }

  Widget _page(BuildContext context, SettlementPage p) {
    final l10n = context.l10n;
    final page = _tokens.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (p.estimated) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: SoStatusTag(
              key: const Key('stl_estimated'),
              label: l10n.stlEstimated,
              status: SoStatus.warning,
            ),
          ),
          const SizedBox(height: SoSpace.s4),
          Text(l10n.stlEstimatedNote, style: context.textTheme.bodySmall),
          const SizedBox(height: SoSpace.s12),
        ],
        if (p.totals case final t?) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SoStatTile(
                  label: l10n.stlOrders,
                  value: Formatters.number(t.orderCount),
                ),
              ),
              const SizedBox(width: SoSpace.s8),
              Expanded(
                child: SoStatTile(
                  label: l10n.stlTotalAmount,
                  value: Formatters.vnd(t.totalAmount),
                ),
              ),
            ],
          ),
          const SizedBox(height: SoSpace.s16),
        ],
        if (p.rows.isEmpty)
          Text(
            key: const Key('stl_empty'),
            l10n.stlEmpty,
            style: context.textTheme.bodyMedium,
          )
        else
          SoListGroup(
            key: const Key('stl_list'),
            children: [
              for (final r in p.rows)
                _SettlementRowTile(
                  row: r,
                  onTap: p.estimated
                      ? () => showTiktokEscrowSheet(context, r.statementId)
                      : null,
                ),
            ],
          ),
        const SizedBox(height: SoSpace.s12),
        Text(
          key: const Key('stl_page'),
          p.total == null
              ? l10n.stlPage(page)
              : l10n.stlPageWithTotal(page, p.total!),
          textAlign: TextAlign.center,
          style: context.textTheme.bodySmall,
        ),
        const SizedBox(height: SoSpace.s8),
        Row(
          children: [
            Expanded(
              child: SoButton.secondary(
                key: const Key('stl_prev'),
                label: l10n.stlPrev,
                size: SoButtonSize.small,
                onPressed: page == 1
                    ? null
                    : () => setState(() => _tokens.removeLast()),
              ),
            ),
            const SizedBox(width: SoSpace.s8),
            Expanded(
              child: SoButton.secondary(
                key: const Key('stl_next'),
                label: l10n.stlNext,
                size: SoButtonSize.small,
                onPressed: p.nextPageToken == null
                    ? null
                    : () => setState(() => _tokens.add(p.nextPageToken)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SettlementRowTile extends StatelessWidget {
  const _SettlementRowTile({required this.row, this.onTap});

  final SettlementRow row;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.soColors;
    final r = row;
    return Material(
      key: Key('stl_${r.statementId}'),
      color: c.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: SoSpace.card,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.statementId, style: context.soText.code),
                    Text(
                      Formatters.dateTime(r.statementTime),
                      style: context.textTheme.bodySmall,
                    ),
                    if (r.paidTime != null)
                      Text(
                        l10n.stlPaidAt(Formatters.dateTime(r.paidTime)),
                        style: context.textTheme.bodySmall,
                      ),
                    if (r.status case final s?) ...[
                      const SizedBox(height: SoSpace.s4),
                      SoStatusTag(label: s, status: SoStatus.neutral),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: SoSpace.s12),
              Text(
                r.currency == 'VND'
                    ? Formatters.vnd(r.amount)
                    : '${Formatters.number(r.amount ?? 0)} ${r.currency}',
                style: context.soText.money,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Chi tiết doanh thu đối soát" của một đơn TikTok (web
/// `TiktokEscrowDialog`).
Future<void> showTiktokEscrowSheet(BuildContext context, String orderId) =>
    showSoBottomSheet<void>(
      context: context,
      builder: (_) => _EscrowSheet(orderId: orderId),
    );

class _EscrowSheet extends ConsumerWidget {
  const _EscrowSheet({required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(tiktokEscrowProvider(orderId));
    String money(double? v) => v == null ? l10n.stlNoData : Formatters.vnd(v);
    Widget line(String label, String value, {bool strong = false}) => Padding(
      padding: const EdgeInsets.only(top: SoSpace.s8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: context.textTheme.bodySmall)),
          const SizedBox(width: SoSpace.s12),
          Text(
            value,
            style: strong ? context.soText.money : context.textTheme.bodyMedium,
          ),
        ],
      ),
    );
    return SoBottomSheet(
      title: l10n.hubEscrowTitle,
      primary: SoButton.secondary(
        key: const Key('stl_escrow_close'),
        label: l10n.close,
        onPressed: () => Navigator.pop(context),
      ),
      child: Column(
        key: const Key('stl_escrow'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.stlEscrowOrder(orderId),
            style: context.textTheme.bodySmall,
          ),
          switch (async) {
            AsyncValue(:final value?) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                line(l10n.hubEscrowOriginal, money(value.orderOriginalPrice)),
                line(l10n.hubEscrowBuyerPaid, money(value.buyerTotalAmount)),
                line(l10n.stlPlatformDiscount, money(value.platformDiscount)),
                line(l10n.stlSellerDiscount, money(value.sellerDiscount)),
                line(l10n.stlShippingFee, money(value.shippingFee)),
                line(l10n.hubEscrowCommission, money(value.commissionFee)),
                line(l10n.hubEscrowTransaction, money(value.transactionFee)),
                line(l10n.hubEscrowService, money(value.serviceFee)),
                line(l10n.hubEscrowReturnRefund, money(value.refundAmount)),
                line(
                  l10n.hubEscrowPayout,
                  money(value.escrowAmount),
                  strong: true,
                ),
                line(l10n.stlPaymentMethod, value.paymentMethod ?? '—'),
                if (value.feesUnknown) ...[
                  const SizedBox(height: SoSpace.s12),
                  Text(
                    key: const Key('stl_escrow_no_fees'),
                    l10n.stlEscrowNoFees,
                    style: context.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
            AsyncError(:final error) => Padding(
              padding: const EdgeInsets.only(top: SoSpace.s12),
              child: SoBanner(
                key: const Key('stl_escrow_error'),
                tone: SoBannerTone.danger,
                title: l10n.hubEscrowFailed,
                message: AsyncValueView.errorMessage(error),
                actionLabel: l10n.retry,
                onAction: () => ref.invalidate(tiktokEscrowProvider(orderId)),
              ),
            ),
            _ => const Padding(
              padding: EdgeInsets.only(top: SoSpace.s12),
              child: SoSkeletonList(count: 3),
            ),
          },
        ],
      ),
    );
  }
}

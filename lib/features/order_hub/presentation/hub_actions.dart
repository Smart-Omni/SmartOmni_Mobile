import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/fulfilment.dart';
import 'order_hub_providers.dart';

/// Sheet xác nhận một thao tác lên sàn. `true` = đồng ý.
Future<bool> confirmHubAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool danger = false,
  Widget? extra,
}) async {
  final ok = await showSoBottomSheet<bool>(
    context: context,
    builder: (sheet) => SoBottomSheet(
      title: title,
      secondary: SoButton.secondary(
        key: const Key('hub_confirm_cancel'),
        label: sheet.l10n.cancel,
        onPressed: () => Navigator.pop(sheet, false),
      ),
      primary: danger
          ? SoButton.danger(
              key: const Key('hub_confirm_ok'),
              label: confirmLabel,
              onPressed: () => Navigator.pop(sheet, true),
            )
          : SoButton(
              key: const Key('hub_confirm_ok'),
              label: confirmLabel,
              onPressed: () => Navigator.pop(sheet, true),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(message, style: sheet.textTheme.bodyMedium),
          ?extra,
        ],
      ),
    ),
  );
  return ok ?? false;
}

/// "Chuẩn bị hàng" (web `ShipOrderDialog`): tải `shipping-parameter`, chọn
/// Gửi tại bưu cục (mặc định) hoặc Đến lấy hàng (địa chỉ + khung giờ), bấm
/// "Xác nhận giao hàng" thì gọi `ship`. Trả [ShipResult] khi thành công.
Future<ShipResult?> showShipSheet(BuildContext context, String orderSn) =>
    showSoBottomSheet<ShipResult>(
      context: context,
      builder: (_) => _ShipSheet(orderSn: orderSn),
    );

class _ShipSheet extends ConsumerStatefulWidget {
  const _ShipSheet({required this.orderSn});

  final String orderSn;

  @override
  ConsumerState<_ShipSheet> createState() => _ShipSheetState();
}

class _ShipSheetState extends ConsumerState<_ShipSheet> {
  ShipMode _mode = ShipMode.dropoff;
  int? _address;
  String? _slot;
  int? _branch;
  bool _busy = false;
  Object? _error;

  Future<void> _submit(ShippingParameter p) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final request = _mode == ShipMode.pickup
        ? ShipRequest.pickup(addressId: _address!, pickupTimeId: _slot!)
        : ShipRequest.dropoff(branchId: _branch);
    try {
      final result = await ref
          .read(orderHubRepositoryProvider)
          .ship(widget.orderSn, request);
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final params = ref.watch(hubShippingParameterProvider(widget.orderSn));
    final p = params.value;
    final ready =
        p != null &&
        ShipRequest.canSubmit(
          p,
          mode: _mode,
          addressId: _address,
          timeId: _slot,
          branchId: _branch,
        );
    return SoBottomSheet(
      title: l10n.hubPrepare,
      secondary: SoButton.secondary(
        key: const Key('ship_cancel'),
        label: l10n.cancel,
        onPressed: _busy ? null : () => Navigator.pop(context),
      ),
      primary: SoButton(
        key: const Key('ship_submit'),
        label: l10n.hubConfirmShipment,
        loading: _busy,
        onPressed: ready && !_busy ? () => _submit(p) : null,
      ),
      child: switch (params) {
        AsyncData(:final value) => _form(context, value),
        AsyncError(:final error) => SoEmptyState.error(
          key: const Key('ship_params_error'),
          title: l10n.hubShipParamsFailed,
          message: AsyncValueView.errorMessage(error),
          actionLabel: l10n.retry,
          onAction: () =>
              ref.invalidate(hubShippingParameterProvider(widget.orderSn)),
        ),
        _ => const SoSkeletonList(count: 3),
      },
    );
  }

  Widget _form(BuildContext context, ShippingParameter p) {
    final l10n = context.l10n;
    final address = p.pickupAddresses
        .where((a) => a.id == _address)
        .firstOrNull;
    Widget note(String text, {Key? key}) => Padding(
      padding: const EdgeInsets.only(top: SoSpace.s12),
      child: Text(key: key, text, style: context.textTheme.bodySmall),
    );
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: SoSpace.s16, bottom: SoSpace.s8),
      child: Text(text, style: context.soText.title3),
    );
    Widget pick({
      required Key key,
      required String title,
      required bool selected,
      required VoidCallback onTap,
    }) => SoListRow(
      key: key,
      title: title,
      trailing: Icon(
        selected ? LucideIcons.circleCheck : LucideIcons.circle,
        size: SoSize.iconSmall,
        color: selected ? context.soColors.brand : context.soColors.muted,
      ),
      onTap: _busy ? null : onTap,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.hubShopeeOrder(widget.orderSn),
          style: context.textTheme.bodySmall,
        ),
        label(l10n.hubHandoverMethod),
        SoSegmented<ShipMode>(
          key: const Key('ship_mode'),
          segments: [
            SoSegment(value: ShipMode.dropoff, label: l10n.hubModeDropoff),
            SoSegment(value: ShipMode.pickup, label: l10n.hubModePickup),
          ],
          selected: _mode,
          onChanged: (m) => setState(() => _mode = m),
        ),
        if (_mode == ShipMode.pickup) ...[
          if (p.pickupAddresses.isEmpty)
            note(l10n.hubNoPickupAddress, key: const Key('ship_no_address'))
          else ...[
            label(l10n.hubPickupAddress),
            SoListGroup(
              children: [
                for (final a in p.pickupAddresses)
                  pick(
                    key: Key('ship_address_${a.id}'),
                    title: a.address,
                    selected: a.id == _address,
                    onTap: () => setState(() {
                      _address = a.id;
                      _slot = null;
                    }),
                  ),
              ],
            ),
          ],
          if (address != null) ...[
            if (address.slots.isEmpty)
              note(l10n.hubNoPickupSlot, key: const Key('ship_no_slot'))
            else ...[
              label(l10n.hubPickupSlot),
              Wrap(
                spacing: SoSpace.s8,
                runSpacing: SoSpace.s8,
                children: [
                  for (final s in address.slots)
                    SoFilterChip(
                      key: Key('ship_slot_${s.id}'),
                      label: [
                        if (s.date != null) Formatters.date(s.date),
                        s.text,
                      ].join(' · '),
                      selected: s.id == _slot,
                      onSelected: _busy
                          ? null
                          : () => setState(() => _slot = s.id),
                    ),
                ],
              ),
            ],
          ],
        ] else if (p.dropoffBranches.isEmpty)
          note(l10n.hubNoBranchRequired, key: const Key('ship_no_branch'))
        else ...[
          label(l10n.hubDropoffBranch),
          SoListGroup(
            children: [
              for (final b in p.dropoffBranches)
                pick(
                  key: Key('ship_branch_${b.id}'),
                  title: b.address,
                  selected: b.id == _branch,
                  onTap: () => setState(() => _branch = b.id),
                ),
            ],
          ),
        ],
        if (_error case final e?) ...[
          const SizedBox(height: SoSpace.s12),
          SoBanner(
            key: const Key('ship_error'),
            tone: SoBannerTone.danger,
            title: l10n.hubShipFailed,
            message: AsyncValueView.errorMessage(e),
          ),
        ],
      ],
    );
  }
}

/// Thông điệp lỗi của một thao tác; sàn từ chối (`HubActionRejected`) thì
/// dùng [rejected].
String hubActionError(Object e, String rejected) =>
    e is HubActionRejected ? rejected : AsyncValueView.errorMessage(e);

/// "Hủy đơn" của shop (web `CancelOrderDialog`, Shopee): chọn lý do rồi
/// "Xác nhận hủy đơn". Trả `true` khi đã hủy.
Future<bool> showCancelSheet(BuildContext context, String orderSn) async =>
    await showSoBottomSheet<bool>(
      context: context,
      builder: (_) => _CancelSheet(orderSn: orderSn),
    ) ??
    false;

class _CancelSheet extends ConsumerStatefulWidget {
  const _CancelSheet({required this.orderSn});

  final String orderSn;

  @override
  ConsumerState<_CancelSheet> createState() => _CancelSheetState();
}

class _CancelSheetState extends ConsumerState<_CancelSheet> {
  ShopeeCancelReason _reason = ShopeeCancelReason.outOfStock;
  bool _busy = false;
  Object? _error;

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(orderHubRepositoryProvider)
          .cancel(widget.orderSn, _reason);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String label(ShopeeCancelReason r) => switch (r) {
      ShopeeCancelReason.outOfStock => l10n.hubReasonOutOfStock,
      ShopeeCancelReason.undeliverableArea => l10n.hubReasonUndeliverable,
      ShopeeCancelReason.customerRequest => l10n.hubReasonBuyerRequest,
    };
    return SoBottomSheet(
      title: l10n.hubCancelTitle,
      secondary: SoButton.secondary(
        key: const Key('cancel_close'),
        label: l10n.close,
        onPressed: _busy ? null : () => Navigator.pop(context, false),
      ),
      primary: SoButton.danger(
        key: const Key('cancel_submit'),
        label: l10n.hubConfirmCancel,
        loading: _busy,
        onPressed: _busy ? null : _submit,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.hubShopeeOrder(widget.orderSn),
            style: context.textTheme.bodySmall,
          ),
          Padding(
            padding: const EdgeInsets.only(
              top: SoSpace.s16,
              bottom: SoSpace.s8,
            ),
            child: Text(l10n.hubCancelReason, style: context.soText.title3),
          ),
          SoListGroup(
            children: [
              for (final r in ShopeeCancelReason.values)
                SoListRow(
                  key: Key('cancel_reason_${r.code}'),
                  title: label(r),
                  trailing: Icon(
                    r == _reason ? LucideIcons.circleCheck : LucideIcons.circle,
                    size: SoSize.iconSmall,
                    color: r == _reason
                        ? context.soColors.brand
                        : context.soColors.muted,
                  ),
                  onTap: _busy ? null : () => setState(() => _reason = r),
                ),
            ],
          ),
          if (_error case final e?) ...[
            const SizedBox(height: SoSpace.s12),
            SoBanner(
              key: const Key('cancel_error'),
              tone: SoBannerTone.danger,
              title: l10n.hubCancelFailed,
              message: hubActionError(e, l10n.hubCancelRejected),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Tiền về" (web `EscrowDialog`): giá, phí, thực nhận của đơn Shopee.
Future<void> showEscrowSheet(BuildContext context, String orderSn) =>
    showSoBottomSheet<void>(
      context: context,
      builder: (_) => _EscrowSheet(orderSn: orderSn),
    );

class _EscrowSheet extends ConsumerWidget {
  const _EscrowSheet({required this.orderSn});

  final String orderSn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final escrow = ref.watch(hubEscrowProvider(orderSn));
    Widget row(String label, num? value, {Key? key, bool total = false}) {
      final style = total
          ? context.soText.title3
          : context.textTheme.bodyMedium;
      return Padding(
        key: key,
        padding: const EdgeInsets.symmetric(vertical: SoSpace.s8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(label, style: style)),
            const SizedBox(width: SoSpace.s12),
            Text(Formatters.vnd(value ?? 0), style: style),
          ],
        ),
      );
    }

    return SoBottomSheet(
      title: l10n.hubEscrowTitle,
      primary: SoButton.secondary(
        key: const Key('escrow_close'),
        label: l10n.close,
        onPressed: () => Navigator.pop(context),
      ),
      child: switch (escrow) {
        AsyncData(value: final e) => Column(
          key: const Key('escrow_table'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.hubShopeeOrder(orderSn),
              style: context.textTheme.bodySmall,
            ),
            const SizedBox(height: SoSpace.s8),
            row(l10n.hubEscrowOriginal, e.orderOriginalPrice),
            row(l10n.hubEscrowBuyerPaid, e.buyerTotalAmount),
            row(l10n.hubEscrowShippingRebate, e.shopeeShippingRebate),
            row(l10n.hubEscrowCommission, e.commissionFee),
            row(l10n.hubEscrowTransaction, e.sellerTransactionFee),
            row(l10n.hubEscrowService, e.serviceFee),
            row(l10n.hubEscrowReturnShipping, e.reverseShippingFee),
            row(l10n.hubEscrowReturnRefund, e.sellerReturnRefund),
            const Divider(),
            row(
              l10n.hubEscrowPayout,
              e.expectedPayout,
              key: const Key('escrow_payout'),
              total: true,
            ),
          ],
        ),
        AsyncError(:final error) => SoEmptyState.error(
          key: const Key('escrow_error'),
          title: l10n.hubEscrowFailed,
          message: AsyncValueView.errorMessage(error),
          actionLabel: l10n.retry,
          onAction: () => ref.invalidate(hubEscrowProvider(orderSn)),
        ),
        _ => const SoSkeletonList(count: 4),
      },
    );
  }
}

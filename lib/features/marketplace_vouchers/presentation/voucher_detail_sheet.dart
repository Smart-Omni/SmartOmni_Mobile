import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../order_hub/presentation/hub_actions.dart' show confirmHubAction;
import '../domain/marketplace_voucher.dart';
import 'marketplace_voucher_providers.dart';
import 'vouchers_screen.dart';

/// Chi tiết voucher Shopee (tải lại `GET …/vouchers/{id}` để có số liệu mới
/// nhất; lỗi thì hiện dữ liệu của danh sách). Voucher đang diễn ra có nút
/// "Kết thúc voucher" (hỏi lại). Trả câu báo khi đã kết thúc.
Future<String?> showShopeeVoucherSheet(
  BuildContext context,
  ShopeeVoucher voucher,
) => showSoBottomSheet<String>(
  context: context,
  builder: (_) => _Sheet(voucher: voucher),
);

class _Sheet extends ConsumerStatefulWidget {
  const _Sheet({required this.voucher});

  final ShopeeVoucher voucher;

  @override
  ConsumerState<_Sheet> createState() => _SheetState();
}

class _SheetState extends ConsumerState<_Sheet> {
  bool _busy = false;
  Object? _error;

  Future<void> _end(ShopeeVoucher v) async {
    final l10n = context.l10n;
    final ok = await confirmHubAction(
      context,
      title: l10n.vchEndTitle(v.code),
      message: l10n.vchEndMessage,
      confirmLabel: l10n.vchEnd,
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(shopeeVoucherRepositoryProvider).end(v.id);
      if (mounted) Navigator.pop(context, l10n.vchEnded(v.code));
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
    final v =
        ref.watch(shopeeVoucherDetailProvider(widget.voucher.id)).value ??
        widget.voucher;
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: SoSpace.s8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: context.textTheme.bodySmall)),
          const SizedBox(width: SoSpace.s12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: context.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
    return SoBottomSheet(
      title: v.name,
      secondary: v.canEnd
          ? SoButton.secondary(
              key: const Key('vch_sheet_close'),
              label: l10n.close,
              onPressed: _busy ? null : () => Navigator.pop(context),
            )
          : null,
      primary: v.canEnd
          ? SoButton.danger(
              key: const Key('vch_end'),
              label: l10n.vchEnd,
              icon: LucideIcons.square,
              loading: _busy,
              onPressed: () => _end(v),
            )
          : SoButton.secondary(
              key: const Key('vch_sheet_close'),
              label: l10n.close,
              onPressed: () => Navigator.pop(context),
            ),
      child: Column(
        key: Key('vch_sheet_${v.id}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SoCodeTag(v.code),
              const SizedBox(width: SoSpace.s8),
              SoStatusTag(
                label: voucherStatusLabel(l10n, v.status, v.statusCode),
                status: voucherTone(v.status),
              ),
            ],
          ),
          line(l10n.vchFieldType, shopeeTypeText(l10n, v)),
          line(l10n.vchFieldDiscount, shopeeDiscountText(l10n, v)),
          line(
            l10n.vchFieldMinSpend,
            (v.minBasketPrice ?? 0) > 0
                ? Formatters.vnd(v.minBasketPrice)
                : l10n.vchNoMinSpend,
          ),
          line(
            l10n.vchFieldUsage,
            '${v.currentUsage} / ${v.usageQuantity ?? 1}',
          ),
          line(l10n.vchFieldStart, Formatters.dateTime(v.startTime)),
          line(l10n.vchFieldEnd, Formatters.dateTime(v.endTime)),
          if (_error case final e?) ...[
            const SizedBox(height: SoSpace.s12),
            SoBanner(
              key: const Key('vch_end_error'),
              tone: SoBannerTone.danger,
              title: l10n.vchEndFailed,
              message: AsyncValueView.errorMessage(e),
            ),
          ],
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/input_formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/returns_repository.dart';
import '../domain/shopee_return.dart';
import 'returns_providers.dart';

/// Thông điệp lỗi của một thao tác; sàn từ chối (`ReturnActionRejected`)
/// thì dùng [rejected].
String returnActionError(Object e, String rejected) =>
    e is ReturnActionRejected ? rejected : AsyncValueView.errorMessage(e);

/// "Đề xuất hoàn một phần" (web: hộp thoại offer của `ReturnHubDemo`): số
/// tiền > 0 và ≤ số tiền hoàn (gợi ý sẵn một nửa), lý do không bắt buộc.
/// Trả số tiền đã gửi khi thành công.
Future<int?> showOfferSheet(BuildContext context, ShopeeReturn item) =>
    showSoBottomSheet<int>(
      context: context,
      builder: (_) => _OfferSheet(item: item),
    );

class _OfferSheet extends ConsumerStatefulWidget {
  const _OfferSheet({required this.item});

  final ShopeeReturn item;

  @override
  ConsumerState<_OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends ConsumerState<_OfferSheet> {
  late final _amount = TextEditingController(
    text: Formatters.number(
      ReturnRules.suggestedOffer(widget.item.refundAmount),
    ),
  );
  final _reason = TextEditingController();
  OfferError? _invalid;
  bool _busy = false;
  Object? _error;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = context.l10n;
    final amount = VndInputFormatter.parse(_amount.text);
    final invalid = ReturnRules.validateOffer(
      amount?.toDouble(),
      widget.item.refundAmount,
    );
    setState(() {
      _invalid = invalid;
      _error = null;
    });
    if (invalid != null) return;
    setState(() => _busy = true);
    final reason = _reason.text.trim();
    try {
      await ref
          .read(returnsRepositoryProvider)
          .offer(
            widget.item.returnSn,
            amount: amount!,
            reason: reason.isEmpty ? l10n.retOfferDefaultReason : reason,
          );
      if (mounted) Navigator.pop(context, amount);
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
    final max = Formatters.vnd(widget.item.refundAmount);
    return SoBottomSheet(
      title: l10n.retOfferTitle,
      secondary: SoButton.secondary(
        key: const Key('offer_cancel'),
        label: l10n.cancel,
        onPressed: _busy ? null : () => Navigator.pop(context),
      ),
      primary: SoButton(
        key: const Key('offer_submit'),
        label: l10n.retOfferSubmit,
        loading: _busy,
        onPressed: _busy ? null : _submit,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.retOfferHint(widget.item.returnSn, max),
            style: context.textTheme.bodySmall,
          ),
          const SizedBox(height: SoSpace.s16),
          SoTextField(
            key: const Key('offer_amount'),
            label: l10n.retOfferAmount,
            controller: _amount,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            inputFormatters: const [VndInputFormatter()],
            suffixText: '₫',
            textAlign: TextAlign.end,
            errorKey: const Key('offer_amount_error'),
            errorText: switch (_invalid) {
              OfferError.invalid => l10n.retOfferInvalid,
              OfferError.outOfRange => l10n.retOfferOutOfRange(max),
              null => null,
            },
            onChanged: (_) {
              if (_invalid != null) setState(() => _invalid = null);
            },
          ),
          const SizedBox(height: SoSpace.s12),
          SoTextField(
            key: const Key('offer_reason'),
            label: l10n.retOfferReason,
            hint: l10n.retOfferReasonHint,
            controller: _reason,
            enabled: !_busy,
            maxLines: 3,
            inputFormatters: [LengthLimitingTextInputFormatter(500)],
          ),
          if (_error case final e?) ...[
            const SizedBox(height: SoSpace.s12),
            SoBanner(
              key: const Key('offer_error'),
              tone: SoBannerTone.danger,
              title: l10n.retOfferFailed,
              message: returnActionError(e, l10n.retOfferRejected),
            ),
          ],
        ],
      ),
    );
  }
}

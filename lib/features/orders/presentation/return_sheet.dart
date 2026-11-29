import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/design.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/order.dart';
import '../domain/order_rules.dart';
import 'order_ui.dart';
import 'orders_providers.dart';

/// Mở sheet "Ghi nhận hoàn/trả". Trả `true` nếu đã ghi nhận thành công.
Future<bool> showReturnSheet(BuildContext context, Order order) async {
  final ok = await showSoBottomSheet<bool>(
    context: context,
    builder: (_) => ReturnSheet(order: order),
  );
  return ok ?? false;
}

/// M-21 sheet: chọn lý do + ghi chú bắt buộc -> `POST /api/returns`
/// với `reason = "<lý do>: <ghi chú>"`. Không đổi trạng thái đơn trên sàn.
class ReturnSheet extends ConsumerStatefulWidget {
  const ReturnSheet({super.key, required this.order});

  final Order order;

  @override
  ConsumerState<ReturnSheet> createState() => _ReturnSheetState();
}

class _ReturnSheetState extends ConsumerState<ReturnSheet> {
  final _formKey = GlobalKey<FormState>();
  final _noteCtrl = TextEditingController();
  ReturnReason? _reason;
  bool _reasonMissing = false;
  bool _busy = false;
  bool _submitted = false;
  String? _error;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final noteOk = _formKey.currentState!.validate();
    setState(() {
      _submitted = true;
      _reasonMissing = _reason == null;
    });
    if (!noteOk || _reason == null) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(ordersRepositoryProvider)
          .createReturn(
            orderId: widget.order.id,
            reason: _reason!.compose(_noteCtrl.text),
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = AsyncValueView.errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final c = context.soColors;
    return SoBottomSheet(
      title: context.l10n.returnSheetTitle,
      secondary: SoButton.secondary(
        label: context.l10n.cancel,
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
      ),
      primary: SoButton(
        key: const Key('return_submit'),
        label: context.l10n.returnSubmit,
        loading: _busy,
        onPressed: _submit,
      ),
      child: Form(
        key: _formKey,
        // Sau lần bấm Ghi nhận đầu tiên: kiểm tra lại khi gõ để lỗi tự mất.
        autovalidateMode: _submitted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!ref.watch(ordersUseRemoteProvider)) ...[
              SoMockBanner(
                key: const Key('return_mock_banner'),
                message: context.l10n.returnMockNote,
              ),
              const SizedBox(height: SoSpace.s16),
            ],
            Wrap(
              spacing: SoSpace.s8,
              runSpacing: SoSpace.s8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SoChannelTag(platform: o.platform),
                SoCodeTag(o.platformOrderId),
                SoStatusTag(label: o.status.label, status: o.status.soStatus),
              ],
            ),
            const SizedBox(height: SoSpace.s16),
            Text(
              context.l10n.returnReason,
              style: context.textTheme.labelLarge?.copyWith(color: c.ink2),
            ),
            const SizedBox(height: SoSpace.s8),
            Wrap(
              spacing: SoSpace.s8,
              runSpacing: SoSpace.s8,
              children: [
                for (final r in ReturnReason.values)
                  SoFilterChip(
                    key: Key('reason_${r.name}'),
                    label: r.label,
                    selected: _reason == r,
                    onSelected: () => setState(() {
                      _reason = r;
                      _reasonMissing = false;
                    }),
                  ),
              ],
            ),
            if (_reasonMissing) ...[
              const SizedBox(height: SoSpace.s4),
              Text(
                context.l10n.returnReasonRequired,
                key: const Key('return_reason_error'),
                style: context.textTheme.bodySmall?.copyWith(color: c.danger),
              ),
            ],
            const SizedBox(height: SoSpace.s16),
            SoTextField(
              key: const Key('return_note'),
              label: context.l10n.returnNote,
              controller: _noteCtrl,
              hint: context.l10n.returnNoteHint,
              maxLines: 3,
              validator: (v) => v == null || v.trim().isEmpty
                  ? context.l10n.returnNoteRequired
                  : null,
            ),
            const SizedBox(height: SoSpace.s16),
            SoBanner(
              tone: SoBannerTone.info,
              title: context.l10n.returnInternalTitle,
              message: context.l10n.returnInternalMessage,
            ),
            if (_error != null) ...[
              const SizedBox(height: SoSpace.s12),
              SoBanner(
                tone: SoBannerTone.danger,
                title: context.l10n.returnFailed,
                message: _error,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

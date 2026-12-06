import 'package:flutter/material.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../l10n/l10n.dart';
import '../../order_hub/presentation/hub_ui.dart' show HubToneStatus;
import '../domain/shopee_return.dart';

String returnStageLabel(AppLocalizations l10n, ReturnStage s) => switch (s) {
  ReturnStage.needAction => l10n.retStageNeedAction,
  ReturnStage.inTransit => l10n.retStageInTransit,
  ReturnStage.dispute => l10n.retStageDispute,
  ReturnStage.completed => l10n.retStageCompleted,
  ReturnStage.all => l10n.retStageAll,
};

String returnStatusLabel(AppLocalizations l10n, ShopeeReturn r, DateTime now) =>
    switch (ReturnRules.meta(r, now).label) {
      ReturnStatusLabel.awaitingSeller => l10n.retStatusAwaitingSeller,
      ReturnStatusLabel.returningToShop => l10n.retStatusReturningToShop,
      ReturnStatusLabel.deliveredAwaitingConfirm =>
        l10n.retStatusDeliveredAwaitingConfirm,
      ReturnStatusLabel.instantRefund => l10n.retStatusInstantRefund,
      ReturnStatusLabel.underReview => l10n.retStatusUnderReview,
      ReturnStatusLabel.inDispute => l10n.retStatusInDispute,
      ReturnStatusLabel.refundAccepted => l10n.retStatusRefundAccepted,
      ReturnStatusLabel.requestCancelled => l10n.retStatusRequestCancelled,
      ReturnStatusLabel.closed => l10n.retStatusClosed,
      ReturnStatusLabel.raw => r.rawStatus,
    };

/// Tên trạng thái thô của Shopee trong sheet lọc.
String returnRawStatusLabel(AppLocalizations l10n, String status) =>
    switch (status) {
      'REQUESTED' => l10n.retRawREQUESTED,
      'JUDGING' => l10n.retRawJUDGING,
      'PROCESSING' => l10n.retRawPROCESSING,
      'ACCEPTED' => l10n.retRawACCEPTED,
      'SELLER_DISPUTE' => l10n.retRawSELLER_DISPUTE,
      'CLOSED' => l10n.retRawCLOSED,
      'CANCELLED' => l10n.retRawCANCELLED,
      _ => status,
    };

/// "Quá hạn phản hồi", "Còn 18 giờ để phản hồi", "Còn 60 giờ" (web
/// `returns.shopee.sla`).
String returnDueLabel(AppLocalizations l10n, ReturnDue due) {
  if (due.overdue) {
    return due.dispute ? l10n.retDueDisputeOverdue : l10n.retDueResponseOverdue;
  }
  if (!due.urgent) return l10n.retDueLeft(due.hours);
  return due.dispute
      ? l10n.retDueDisputeLeft(due.hours)
      : l10n.retDueRespondLeft(due.hours);
}

/// Lời người mua, thiếu thì mã lý do của sàn.
String returnReasonText(ShopeeReturn r) =>
    r.textReason.isNotEmpty ? r.textReason : r.reason;

/// Nhãn hạn: đỏ khi gấp (≤ 48 giờ hoặc quá hạn), xám khi còn xa.
class ReturnDueTag extends StatelessWidget {
  const ReturnDueTag({super.key, required this.due});

  final ReturnDue due;

  @override
  Widget build(BuildContext context) => SoStatusTag(
    label: returnDueLabel(context.l10n, due),
    status: due.urgent ? SoStatus.danger : SoStatus.neutral,
  );
}

/// Một yêu cầu trong danh sách: [mã hoàn | số tiền hoàn] · [sản phẩm |
/// trạng thái] · lý do · hạn phản hồi / khiếu nại.
class ReturnRow extends StatelessWidget {
  const ReturnRow({
    super.key,
    required this.item,
    required this.now,
    this.inspection,
    this.onTap,
  });

  final ShopeeReturn item;
  final DateTime now;

  /// Nhãn kiểm hàng tại kho (khi có biên bản kho).
  final String? inspection;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final r = item;
    final meta = ReturnRules.meta(r, now);
    final due = ReturnRules.due(r, now);
    final reason = returnReasonText(r);
    return Material(
      color: context.soColors.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: SoSpace.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Flexible(child: SoCodeTag(r.returnSn)),
                  const Spacer(),
                  const SizedBox(width: SoSpace.s12),
                  Text(
                    Formatters.vnd(r.refundAmount),
                    style: context.soText.money,
                  ),
                ],
              ),
              const SizedBox(height: SoSpace.s8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      r.productSummary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.bodyMedium,
                    ),
                  ),
                  const SizedBox(width: SoSpace.s12),
                  Flexible(
                    child: SoStatusTag(
                      label: returnStatusLabel(l10n, r, now),
                      status: meta.tone.soStatus,
                    ),
                  ),
                ],
              ),
              if (reason.isNotEmpty) ...[
                const SizedBox(height: SoSpace.s4),
                Text(
                  l10n.retReasonLine(reason),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.bodySmall,
                ),
              ],
              if (due != null || inspection != null) ...[
                const SizedBox(height: SoSpace.s8),
                Wrap(
                  spacing: SoSpace.s8,
                  runSpacing: SoSpace.s4,
                  children: [
                    if (due != null)
                      ReturnDueTag(
                        key: Key('return_due_${r.returnSn}'),
                        due: due,
                      ),
                    if (inspection case final label?)
                      SoStatusTag(label: label, status: SoStatus.neutral),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../domain/hub_order.dart';

extension HubToneStatus on HubTone {
  SoStatus get soStatus => switch (this) {
    HubTone.neutral => SoStatus.neutral,
    HubTone.info => SoStatus.info,
    HubTone.success => SoStatus.success,
    HubTone.warning => SoStatus.warning,
    HubTone.danger => SoStatus.danger,
  };
}

/// Nhãn nhóm (chip) như web `orders.hub.stages`.
String hubStageLabel(AppLocalizations l10n, HubStage stage) => switch (stage) {
  HubStage.all => l10n.hubStageAll,
  HubStage.toPrepare => l10n.hubStageToPrepare,
  HubStage.readyPickup => l10n.hubStageReadyPickup,
  HubStage.stuck => l10n.hubStageStuck,
  HubStage.cancelRequest => l10n.hubStageCancelRequest,
  HubStage.shipping => l10n.hubStageShipping,
  HubStage.completed => l10n.hubStageCompleted,
  HubStage.cancelled => l10n.hubStageCancelled,
  HubStage.returned => l10n.hubStageReturned,
};

/// Nhãn trạng thái như web (`orders.hub.status`, `orders.tiktok.status`).
/// Trạng thái lạ: hiện nguyên mã của sàn.
String hubStatusLabel(AppLocalizations l10n, HubOrder order) {
  final s = order.rawStatus;
  if (order.platform == Platform.tiktokShop) {
    return switch (s) {
      'UNPAID' => l10n.hubStatusUnpaid,
      'ON_HOLD' => l10n.hubStatusOnHold,
      'AWAITING_SHIPMENT' => l10n.hubStatusReadyToShip,
      'AWAITING_COLLECTION' => l10n.hubStatusAwaitingCollection,
      'PARTIALLY_SHIPPING' => l10n.hubStatusPartiallyShipping,
      'IN_TRANSIT' => l10n.hubStatusShipped,
      'DELIVERED' => l10n.hubStatusDelivered,
      'COMPLETED' => l10n.hubStatusCompleted,
      'CANCELLED' => l10n.hubStatusCancelled,
      _ => s,
    };
  }
  return switch (s) {
    'UNPAID' => l10n.hubStatusUnpaid,
    'READY_TO_SHIP' => l10n.hubStatusReadyToShip,
    'PROCESSED' =>
      order.handedOver ? l10n.hubStatusHandedOver : l10n.hubStatusProcessed,
    'IN_CANCEL' => l10n.hubStatusInCancel,
    'SHIPPED' => l10n.hubStatusShipped,
    'TO_CONFIRM_RECEIVE' => l10n.hubStatusToConfirmReceive,
    'COMPLETED' => l10n.hubStatusCompleted,
    'CANCELLED' => l10n.hubStatusCancelled,
    'TO_RETURN' => l10n.hubStatusToReturn,
    _ => s,
  };
}

/// "Quá hạn 2g 5p", "Còn 3g 10p", "Còn 40p", "Còn 30g" (web `orders.hub.sla`).
String hubSlaLabel(AppLocalizations l10n, HubSla sla) {
  final mins = sla.remaining.inMinutes.abs();
  final h = mins ~/ 60;
  final m = mins % 60;
  if (sla.bucket == SlaBucket.overdue) {
    return h > 0 ? l10n.hubSlaOverdueHm(h, m) : l10n.hubSlaOverdueM(m);
  }
  final left = mins < 1 ? 1 : mins;
  final lh = left ~/ 60;
  final lm = left % 60;
  if (sla.bucket == SlaBucket.normal) return l10n.hubSlaLeftH(lh);
  return lh > 0 ? l10n.hubSlaLeftHm(lh, lm) : l10n.hubSlaLeftM(lm);
}

String hubStuckLabel(AppLocalizations l10n, HubStuck stuck) =>
    switch (stuck.kind) {
      StuckKind.pickup => l10n.hubStuckPickup(stuck.idleHours),
      StuckKind.transit => l10n.hubStuckTransit(stuck.idleHours),
    };

/// Lý do hủy: mã của hệ thống thì dịch, còn lại giữ nguyên (web
/// `cancellationReasonLabel`).
String hubCancelReasonLabel(AppLocalizations l10n, String reason) =>
    switch (reason) {
      'OUT_OF_STOCK' => l10n.hubReasonOutOfStock,
      'UNDELIVERABLE_AREA' => l10n.hubReasonUndeliverable,
      'CUSTOMER_REQUEST' || 'BUYER_REQUESTED' => l10n.hubReasonBuyerRequest,
      _ => reason,
    };

/// Dòng phụ của một đơn: người mua · số sản phẩm · hạn / tồn đọng.
String hubRowMeta(AppLocalizations l10n, HubOrder order, DateTime now) {
  final sla = HubRules.sla(order, now);
  final stuck = HubRules.stuck(order, now);
  return [
    ?order.buyerName,
    l10n.hubItemCount(order.itemCount),
    if (sla != null)
      hubSlaLabel(l10n, sla)
    else if (stuck != null)
      hubStuckLabel(l10n, stuck),
  ].join(' · ');
}

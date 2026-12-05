import 'dart:typed_data';

import '../../../core/models/platform.dart';
import 'fulfilment.dart';
import 'hub_order.dart';

/// Trung tâm đơn hàng: đọc đơn thẳng từ sàn qua integration-service (như web
/// `OrderHubDemo`), không qua `/api/v1/orders`.
abstract class OrderHubRepository {
  /// Shopee: `GET /marketplace-connections/shopee/orders/page?pageSize=&cursor=`.
  /// TikTok: `GET /tiktok/orders?pageSize=&pageToken=`.
  Future<HubPage> fetchPage(Platform platform, {String? cursor});

  /// Shopee: `POST …/shopee/orders/batch-sync?pageSize=50`.
  /// TikTok: `POST /tiktok/orders/sync` `{}`.
  /// Gateway cắt (502/504/hết giờ chờ) → ném `SyncStillRunning`.
  Future<HubSyncResult> sync(Platform platform);

  // Giao hàng Shopee (`…/shopee/orders/{orderSn}/…`).

  /// `GET shipping-parameter`: địa chỉ + khung giờ lấy hàng, bưu cục.
  Future<ShippingParameter> shippingParameter(String orderSn);

  /// `POST ship` → đơn sang PROCESSED, có mã vận đơn.
  Future<ShipResult> ship(String orderSn, ShipRequest request);

  /// `GET shipping-document`: PDF tem vận đơn (AWB 100×150 mm).
  Future<Uint8List> shippingDocument(String orderSn);

  /// `POST handover`: đã giao gói hàng cho đơn vị vận chuyển. Sàn trả
  /// `handedOver: false` → ném `HubActionRejected`.
  Future<void> handover(String orderSn);

  /// `POST cancel` `{ cancelReason }`; `canceled: false` → `HubActionRejected`.
  Future<void> cancel(String orderSn, ShopeeCancelReason reason);

  /// `POST handle-cancellation` `{ operation: ACCEPT | REJECT }`;
  /// `success: false` → `HubActionRejected`.
  Future<void> handleBuyerCancellation(String orderSn, {required bool accept});

  /// `GET escrow`: tiền về của đơn.
  Future<EscrowDetail> escrow(String orderSn);

  /// TikTok `GET /tiktok/orders/{orderId}` (BE trả danh sách, lấy đơn đầu).
  Future<HubOrder> tiktokOrder(String orderId);
}

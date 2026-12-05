import '../../../core/models/platform.dart';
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
}

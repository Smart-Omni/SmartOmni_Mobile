import '../../../core/models/platform.dart';

/// Nhóm xử lý của Trung tâm đơn hàng (giống web `OrderHubDemo`, `STAGE_TABS`).
/// [all] đứng đầu trên mobile (mặc định của web cũng là "Tất cả").
enum HubStage {
  all,
  toPrepare,
  readyPickup,
  stuck,
  cancelRequest,
  shipping,
  completed,
  cancelled,
  returned,
}

/// Cách hiển thị trạng thái (map sang `SoStatus` ở presentation).
enum HubTone { neutral, info, success, warning, danger }

/// Trạng thái thô của sàn + nhóm + thao tác được phép (web `STATUS_META`,
/// `TIKTOK_STATUS_META`).
class HubStatusMeta {
  const HubStatusMeta({
    required this.stage,
    required this.tone,
    this.canPrepare = false,
    this.canCancel = false,
    this.canHandover = false,
    this.isCancelRequest = false,
    this.hasLabel = false,
  });

  /// [HubStage.all] = chỉ hiện ở "Tất cả".
  final HubStage stage;
  final HubTone tone;
  final bool canPrepare;
  final bool canCancel;
  final bool canHandover;
  final bool isCancelRequest;
  final bool hasLabel;

  /// Shopee (`orderStatus` của `ShopeeOrderDetail`). PROCESSED đã bàn giao:
  /// hết Bàn giao và Hủy (web).
  static HubStatusMeta shopee(String status, {bool handedOver = false}) =>
      switch (status) {
        'UNPAID' => const HubStatusMeta(
          stage: HubStage.all,
          tone: HubTone.neutral,
          canCancel: true,
        ),
        'READY_TO_SHIP' => const HubStatusMeta(
          stage: HubStage.toPrepare,
          tone: HubTone.warning,
          canPrepare: true,
          canCancel: true,
        ),
        'PROCESSED' => HubStatusMeta(
          stage: HubStage.readyPickup,
          tone: HubTone.info,
          hasLabel: true,
          canHandover: !handedOver,
          canCancel: !handedOver,
        ),
        'IN_CANCEL' => const HubStatusMeta(
          stage: HubStage.cancelRequest,
          tone: HubTone.danger,
          isCancelRequest: true,
        ),
        'SHIPPED' || 'TO_CONFIRM_RECEIVE' => const HubStatusMeta(
          stage: HubStage.shipping,
          tone: HubTone.info,
          hasLabel: true,
        ),
        'COMPLETED' => const HubStatusMeta(
          stage: HubStage.completed,
          tone: HubTone.success,
        ),
        'CANCELLED' => const HubStatusMeta(
          stage: HubStage.cancelled,
          tone: HubTone.neutral,
        ),
        'TO_RETURN' => const HubStatusMeta(
          stage: HubStage.returned,
          tone: HubTone.danger,
        ),
        _ => const HubStatusMeta(stage: HubStage.all, tone: HubTone.neutral),
      };

  /// TikTok (`order_status`). Trên mobile đơn TikTok chỉ xem + đồng bộ nên
  /// không bật thao tác nào.
  static HubStatusMeta tiktok(String status) => switch (status) {
    'AWAITING_SHIPMENT' => const HubStatusMeta(
      stage: HubStage.toPrepare,
      tone: HubTone.warning,
    ),
    'AWAITING_COLLECTION' => const HubStatusMeta(
      stage: HubStage.readyPickup,
      tone: HubTone.info,
      hasLabel: true,
    ),
    'PARTIALLY_SHIPPING' || 'IN_TRANSIT' => const HubStatusMeta(
      stage: HubStage.shipping,
      tone: HubTone.info,
      hasLabel: true,
    ),
    'DELIVERED' => const HubStatusMeta(
      stage: HubStage.shipping,
      tone: HubTone.info,
    ),
    'COMPLETED' => const HubStatusMeta(
      stage: HubStage.completed,
      tone: HubTone.success,
    ),
    'CANCELLED' => const HubStatusMeta(
      stage: HubStage.cancelled,
      tone: HubTone.neutral,
    ),
    _ => const HubStatusMeta(stage: HubStage.all, tone: HubTone.neutral),
  };
}

class HubOrderItem {
  const HubOrderItem({
    required this.name,
    required this.sku,
    required this.quantity,
    required this.price,
    this.variant,
  });

  final String name;
  final String sku;
  final String? variant;
  final int quantity;

  /// Giá một sản phẩm (sau giảm của sàn nếu có).
  final double price;

  double get amount => price * quantity;
}

/// Một đơn của Trung tâm đơn hàng (Shopee hoặc TikTok Shop).
class HubOrder {
  const HubOrder({
    required this.id,
    required this.platform,
    required this.rawStatus,
    required this.createdAt,
    required this.updatedAt,
    required this.totalAmount,
    this.logisticsStatus,
    this.buyerName,
    this.buyerPhone,
    this.shippingAddress,
    this.carrier,
    this.trackingNumber,
    this.shipBy,
    this.cancelRespondBy,
    this.cancelReason,
    this.paymentCod,
    this.handoverAt,
    this.items = const [],
  });

  /// `orderSn` (Shopee) hoặc `order_id` (TikTok).
  final String id;
  final Platform platform;
  final String rawStatus;
  final String? logisticsStatus;
  final String? buyerName;

  /// Đã che như web (`orderPrivacy.js`).
  final String? buyerPhone;
  final String? shippingAddress;
  final String? carrier;
  final String? trackingNumber;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Hạn giao của sàn (`shipByDate` / `rts_sla_time`).
  final DateTime? shipBy;

  /// Hạn trả lời yêu cầu hủy của người mua (Shopee `cancelRespondBy`).
  final DateTime? cancelRespondBy;

  /// Lý do hủy (của người mua hoặc của sàn).
  final String? cancelReason;

  /// `true` COD, `false` trả trước, `null` không rõ.
  final bool? paymentCod;

  /// Lúc bàn giao cho vận chuyển (Shopee `LOGISTICS_HANDED_OVER` → thời điểm
  /// cập nhật; TikTok `rts_time`).
  final DateTime? handoverAt;
  final double totalAmount;
  final List<HubOrderItem> items;

  bool get handedOver => logisticsStatus == 'LOGISTICS_HANDED_OVER';

  HubOrder copyWith({
    String? rawStatus,
    String? logisticsStatus,
    String? trackingNumber,
    DateTime? updatedAt,
    DateTime? handoverAt,
    String? cancelReason,
  }) => HubOrder(
    id: id,
    platform: platform,
    rawStatus: rawStatus ?? this.rawStatus,
    logisticsStatus: logisticsStatus ?? this.logisticsStatus,
    buyerName: buyerName,
    buyerPhone: buyerPhone,
    shippingAddress: shippingAddress,
    carrier: carrier,
    trackingNumber: trackingNumber ?? this.trackingNumber,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    shipBy: shipBy,
    cancelRespondBy: cancelRespondBy,
    cancelReason: cancelReason ?? this.cancelReason,
    paymentCod: paymentCod,
    handoverAt: handoverAt ?? this.handoverAt,
    totalAmount: totalAmount,
    items: items,
  );

  /// Đã bấm "Bàn giao" trong phiên (lúc [at]) nhưng sàn chưa trả
  /// `LOGISTICS_HANDED_OVER` (web lưu `handoverMap` ở localStorage).
  HubOrder withLocalHandover(DateTime at) =>
      handedOver || rawStatus != 'PROCESSED'
      ? this
      : copyWith(logisticsStatus: 'LOGISTICS_HANDED_OVER', handoverAt: at);

  HubStatusMeta get meta => platform == Platform.shopee
      ? HubStatusMeta.shopee(rawStatus, handedOver: handedOver)
      : HubStatusMeta.tiktok(rawStatus);

  int get itemCount => items.fold(0, (sum, i) => sum + i.quantity);

  /// "In vận đơn" hiện khi sàn đã có tem (web: `hasLabel || trackingNumber`).
  bool get canPrintLabel =>
      platform == Platform.shopee &&
      (meta.hasLabel || (trackingNumber?.isNotEmpty ?? false));

  String get productSummary => switch (items) {
    [] => '',
    [final only] => only.name,
    [final first, ...final rest] => '${first.name} +${rest.length}',
  };
}

/// Mức gấp của hạn giao (web `getSlaStatus`).
enum SlaBucket { overdue, critical, today, normal }

class HubSla {
  const HubSla(this.bucket, this.remaining);

  final SlaBucket bucket;

  /// Còn lại (âm = đã quá hạn).
  final Duration remaining;
}

/// Đơn tồn đọng / nghi thất lạc (web `getStuckInfo`).
enum StuckKind { pickup, transit }

class HubStuck {
  const HubStuck(this.kind, this.idleHours);

  final StuckKind kind;
  final int idleHours;
}

abstract final class HubRules {
  static const pickupStuckHours = 24;
  static const transitStuckHours = 72;

  /// Hạn cần theo dõi: chờ chuẩn bị → hạn giao; yêu cầu hủy → hạn trả lời.
  static HubSla? sla(HubOrder order, DateTime now) {
    final meta = order.meta;
    final deadline = meta.isCancelRequest
        ? order.cancelRespondBy ?? order.shipBy
        : meta.canPrepare || meta.stage == HubStage.toPrepare
        ? order.shipBy
        : null;
    if (deadline == null) return null;
    final left = deadline.difference(now);
    final bucket = left.isNegative
        ? SlaBucket.overdue
        : left < const Duration(hours: 6)
        ? SlaBucket.critical
        : left <= const Duration(hours: 24)
        ? SlaBucket.today
        : SlaBucket.normal;
    return HubSla(bucket, left);
  }

  static HubStuck? stuck(HubOrder order, DateTime now) {
    final tiktok = order.platform == Platform.tiktokShop;
    final waitingPickup = tiktok
        ? order.rawStatus == 'AWAITING_COLLECTION'
        : order.rawStatus == 'PROCESSED';
    if (waitingPickup) {
      final since = order.handoverAt;
      if (since == null) return null;
      final idle = now.difference(since).inHours;
      return idle >= pickupStuckHours ? HubStuck(StuckKind.pickup, idle) : null;
    }
    const shopeeTransit = {'SHIPPED', 'TO_CONFIRM_RECEIVE'};
    const tiktokTransit = {'IN_TRANSIT', 'PARTIALLY_SHIPPING'};
    if ((tiktok ? tiktokTransit : shopeeTransit).contains(order.rawStatus)) {
      final idle = now.difference(order.updatedAt).inHours;
      if (idle >= transitStuckHours) return HubStuck(StuckKind.transit, idle);
    }
    return null;
  }

  static bool inStage(HubOrder order, HubStage stage, DateTime now) =>
      switch (stage) {
        HubStage.all => true,
        HubStage.stuck => stuck(order, now) != null,
        _ => order.meta.stage == stage,
      };

  /// Tìm trong mã đơn, người mua, mã vận đơn, SKU, tên sản phẩm.
  static bool matches(HubOrder order, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final text = [
      order.id,
      order.buyerName ?? '',
      order.trackingNumber ?? '',
      for (final i in order.items) '${i.sku} ${i.name}',
    ].join(' ').toLowerCase();
    return text.contains(q);
  }

  /// Đơn hiện ở [stage] khớp [query], sắp như web: tồn đọng theo số giờ
  /// đứng; yêu cầu hủy theo hạn trả lời; còn lại hạn giao gần nhất trước,
  /// rồi mới nhất trước.
  static List<HubOrder> visible(
    List<HubOrder> orders, {
    required HubStage stage,
    required String query,
    required DateTime now,
  }) {
    final list = [
      for (final o in orders)
        if (inStage(o, stage, now) && matches(o, query)) o,
    ];
    const far = Duration(days: 365 * 100);
    int newest(HubOrder a, HubOrder b) => b.createdAt.compareTo(a.createdAt);
    list.sort(switch (stage) {
      HubStage.stuck =>
        (a, b) =>
            (stuck(b, now)?.idleHours ?? 0) - (stuck(a, now)?.idleHours ?? 0),
      HubStage.cancelRequest => (a, b) {
        final x = a.cancelRespondBy ?? DateTime(9999);
        final y = b.cancelRespondBy ?? DateTime(9999);
        return x.compareTo(y);
      },
      _ => (a, b) {
        final x = sla(a, now)?.remaining ?? far;
        final y = sla(b, now)?.remaining ?? far;
        final c = x.compareTo(y);
        return c != 0 ? c : newest(a, b);
      },
    });
    return list;
  }

  /// Số đơn mỗi nhóm. [statusCounts] (Shopee trang đầu: đếm toàn bộ theo
  /// `orderStatus`) thay số đếm trên các đơn đã tải, trừ "Tồn đọng" luôn
  /// tính trên đơn đã tải (web).
  static Map<HubStage, int> counts(
    List<HubOrder> orders, {
    required DateTime now,
    Map<String, int>? statusCounts,
    Platform platform = Platform.shopee,
  }) {
    final result = {for (final s in HubStage.values) s: 0};
    for (final o in orders) {
      if (stuck(o, now) != null) {
        result[HubStage.stuck] = result[HubStage.stuck]! + 1;
      }
    }
    if (statusCounts != null && platform == Platform.shopee) {
      statusCounts.forEach((status, n) {
        result[HubStage.all] = result[HubStage.all]! + n;
        final stage = HubStatusMeta.shopee(status).stage;
        if (stage != HubStage.all) result[stage] = result[stage]! + n;
      });
      return result;
    }
    for (final o in orders) {
      result[HubStage.all] = result[HubStage.all]! + 1;
      final stage = o.meta.stage;
      if (stage != HubStage.all) result[stage] = result[stage]! + 1;
    }
    return result;
  }

  /// Che số điện thoại như web: `090****567`.
  static String? maskPhone(String? phone) {
    final p = phone?.trim();
    if (p == null || p.isEmpty) return null;
    if (p.contains('*')) return p;
    if (p.length <= 4) return '****';
    if (p.length <= 7) {
      return '${p.substring(0, 2)}****${p.substring(p.length - 2)}';
    }
    return '${p.substring(0, 3)}****${p.substring(p.length - 3)}';
  }

  /// Che địa chỉ như web: bỏ phần trước dấu phẩy đầu (số nhà, đường).
  static String? maskAddress(String? address) {
    final a = address?.trim();
    if (a == null || a.isEmpty) return null;
    if (a.contains('*')) return a;
    final comma = a.indexOf(',');
    if (comma > 0 && comma < a.length - 1) return '******${a.substring(comma)}';
    if (a.length <= 8) return '****';
    return '${a.substring(0, 2)}****${a.substring(a.length - 4)}';
  }
}

/// Một trang đơn từ sàn.
class HubPage {
  const HubPage({
    required this.orders,
    this.nextCursor,
    this.totalCount,
    this.statusCounts,
  });

  final List<HubOrder> orders;

  /// Cursor (Shopee) / `next_page_token` (TikTok); `null` = hết.
  final String? nextCursor;
  final int? totalCount;

  /// Shopee, chỉ trang đầu: số đơn theo `orderStatus` của mọi trang.
  final Map<String, int>? statusCounts;
}

/// Kết quả "Đồng bộ đơn".
sealed class HubSyncResult {
  const HubSyncResult();
}

/// Shopee `batch-sync`: số đơn đã đồng bộ.
class ShopeeOrdersSynced extends HubSyncResult {
  const ShopeeOrdersSynced(this.count);

  final int count;
}

/// TikTok `orders/sync` (`TiktokOrderSyncResponse`).
class TiktokOrdersSynced extends HubSyncResult {
  const TiktokOrdersSynced({
    required this.totalFetched,
    required this.enqueued,
    required this.failed,
  });

  final int totalFetched;
  final int enqueued;
  final int failed;
}

/// Kết quả kiểm hàng hoàn kho (`ReturnInspectionRequest.InspectionResult`).
enum InspectionResult {
  matched('MATCHED'),
  damaged('DAMAGED'),
  swapped('SWAPPED'),
  missingItems('MISSING_ITEMS');

  const InspectionResult(this.code);

  final String code;

  static InspectionResult? fromCode(String? code) =>
      values.where((r) => r.code == code).firstOrNull;
}

class WarehouseReturnItem {
  const WarehouseReturnItem({
    required this.id,
    this.skuId,
    this.externalItemId,
    this.itemName,
    this.quantityReturned,
    this.quantityInspected,
  });

  final int id;

  /// `null`: sản phẩm của sàn chưa khớp SKU nội bộ.
  final int? skuId;
  final String? externalItemId;
  final String? itemName;
  final int? quantityReturned;
  final int? quantityInspected;
}

/// Bản ghi hoàn kho của SmartOmni (`ReturnDetailDto`, snake_case), nối với
/// yêu cầu của sàn qua [externalReturnId] (= `returnSn` của Shopee).
class WarehouseReturn {
  const WarehouseReturn({
    required this.id,
    this.externalReturnId,
    this.platformOrderId,
    this.orderId,
    this.platform,
    this.returnType,
    this.status,
    this.marketplaceStatus,
    this.inspectionResult,
    this.restocked = false,
    this.videoEvidenceUrl,
    this.items = const [],
  });

  final int id;
  final String? externalReturnId;
  final String? platformOrderId;
  final int? orderId;

  /// `SHOPEE`, `TIKTOK_SHOP`…
  final String? platform;

  /// `PHYSICAL_RETURN` (Shopee), `RETURN_AND_REFUND` (TikTok)…
  final String? returnType;
  final String? status;
  final String? marketplaceStatus;

  /// `PENDING` hoặc mã của [InspectionResult].
  final String? inspectionResult;
  final bool restocked;
  final String? videoEvidenceUrl;
  final List<WarehouseReturnItem> items;

  bool get isTiktok => platform == 'TIKTOK_SHOP';

  WarehouseReturn copyWith({
    String? inspectionResult,
    bool? restocked,
    String? status,
    String? videoEvidenceUrl,
    List<WarehouseReturnItem>? items,
  }) => WarehouseReturn(
    id: id,
    externalReturnId: externalReturnId,
    platformOrderId: platformOrderId,
    orderId: orderId,
    platform: platform,
    returnType: returnType,
    status: status ?? this.status,
    marketplaceStatus: marketplaceStatus,
    inspectionResult: inspectionResult ?? this.inspectionResult,
    restocked: restocked ?? this.restocked,
    videoEvidenceUrl: videoEvidenceUrl ?? this.videoEvidenceUrl,
    items: items ?? this.items,
  );
}

/// Lỗi form kiểm hàng.
enum InspectionError { noResult, matchedUnavailable, videoNotHttps }

/// Quy tắc kiểm hàng như web (`warehouseReturns.js`,
/// `ShopeeWarehouseReturns.jsx` `InspectionDialog`).
class WarehouseRules {
  const WarehouseRules._();

  /// Còn chờ kiểm. Shopee: kiện trả hàng thật, đang REQUESTED, chưa nhập lại
  /// kho. TikTok: chỉ kiện người mua đã gửi và chưa có quyết định.
  static bool pending(WarehouseReturn? r) {
    if (r == null || r.inspectionResult != 'PENDING') return false;
    if (r.isTiktok) {
      return r.returnType == 'RETURN_AND_REFUND' &&
          r.marketplaceStatus == 'BUYER_SHIPPED_ITEM';
    }
    return r.platform == 'SHOPEE' &&
        r.returnType == 'PHYSICAL_RETURN' &&
        r.status == 'REQUESTED' &&
        !r.restocked;
  }

  /// TikTok tự cộng tồn khi sàn báo hoàn tiền, kiểm hàng chỉ ghi nhận.
  static bool recordOnly(WarehouseReturn r) => r.isTiktok;

  /// "Khớp hàng" (nhập lại kho) chỉ khi mọi dòng đã có SKU, số lượng hoàn
  /// rõ ràng (> 0, khớp số đã kiểm nếu có) và không trùng SKU.
  static bool canRestock(WarehouseReturn r) {
    final items = r.items;
    if (items.isEmpty) return false;
    final ok = items.every(
      (i) =>
          i.skuId != null &&
          (i.quantityReturned ?? 0) > 0 &&
          (i.quantityInspected == null ||
              i.quantityInspected == i.quantityReturned),
    );
    return ok && items.map((i) => i.skuId).toSet().length == items.length;
  }

  static bool matchedAllowed(WarehouseReturn r) =>
      recordOnly(r) || canRestock(r);

  static InspectionError? validate(
    WarehouseReturn r, {
    required InspectionResult? result,
    required String video,
  }) {
    if (result == null) return InspectionError.noResult;
    if (result == InspectionResult.matched && !matchedAllowed(r)) {
      return InspectionError.matchedUnavailable;
    }
    final v = video.trim();
    if (v.isNotEmpty && !v.toLowerCase().startsWith('https://')) {
      return InspectionError.videoNotHttps;
    }
    return null;
  }

  /// Bản ghi kho của từng yêu cầu (theo `externalReturnId`). Nhiều bản ghi
  /// cùng mã: bản mới nhất thắng (danh sách đến theo id giảm dần), nhưng bản
  /// còn chờ kiểm được ưu tiên.
  static Map<String, WarehouseReturn> byReturn(List<WarehouseReturn> records) {
    final map = <String, WarehouseReturn>{};
    for (final r in records) {
      final key = r.externalReturnId;
      if (key == null) continue;
      final cur = map[key];
      if (cur == null || (pending(r) && !pending(cur))) map[key] = r;
    }
    return map;
  }

  /// Kiện chờ kiểm mà không có yêu cầu tương ứng trong [shownReturnSns]
  /// (web "Đơn hoàn kho chưa khớp yêu cầu").
  static List<WarehouseReturn> unmatched(
    List<WarehouseReturn> records,
    Iterable<String> shownReturnSns,
  ) {
    final map = byReturn(records);
    final shownIds = {
      for (final sn in shownReturnSns)
        if (map[sn] case final r?) r.id,
    };
    return [
      for (final r in records)
        if (pending(r) && !shownIds.contains(r.id)) r,
    ];
  }
}

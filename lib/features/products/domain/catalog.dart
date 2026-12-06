import '../../../core/models/platform.dart';
import '../../../core/network/api_response.dart';
import '../../inventory/domain/inventory_item.dart';

/// Chuỗi rỗng hoặc toàn khoảng trắng coi như không có.
String? _text(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

/// Liên kết một SKU với listing trên sàn (`MarketplaceMappingDto`).
/// SKU chưa liên kết thì BE trả `null` thay cho cả object.
class MarketplaceMapping {
  const MarketplaceMapping({
    required this.platform,
    this.id,
    this.platformItemId,
    this.externalSkuId,
    this.sellerSku,
    this.platformPrice,
    this.currency,
    this.externalStatus,
    this.lastSyncedAt,
    this.productUrl,
  });

  final int? id;
  final Platform platform;
  final String? platformItemId;
  final String? externalSkuId;
  final String? sellerSku;

  /// Giá đang bán trên sàn.
  final double? platformPrice;
  final String? currency;

  /// Trạng thái listing do sàn trả (vd. `NORMAL`, `ACTIVATE`), hiện nguyên văn.
  final String? externalStatus;
  final DateTime? lastSyncedAt;
  final String? productUrl;

  /// [platform]: sàn của trường chứa object (`shopeeMapping` / `tiktokMapping`),
  /// dùng khi JSON không có `platform` hoặc giá trị lạ.
  static MarketplaceMapping? tryParse(Object? json, {Platform? platform}) {
    if (json is! Map<String, dynamic>) return null;
    final raw = _text(json['platform'])?.toUpperCase();
    final parsed = raw == null
        ? null
        : raw.startsWith('TIKTOK')
        ? Platform.tiktokShop
        : raw == 'SHOPEE'
        ? Platform.shopee
        : null;
    final p = platform ?? parsed;
    if (p == null) return null;
    return MarketplaceMapping(
      id: Json.asInt(json['id']),
      platform: p,
      platformItemId: _text(json['platformItemId']),
      externalSkuId: _text(json['externalSkuId']),
      sellerSku: _text(json['sellerSku']),
      platformPrice: Json.asDouble(json['platformPrice']),
      currency: _text(json['currency']),
      externalStatus: _text(json['externalStatus']),
      lastSyncedAt: Json.asDate(json['lastSyncedAt']),
      productUrl: _text(json['productUrl']),
    );
  }
}

/// SKU trong catalog hợp nhất (`UnifiedSkuDto`).
class UnifiedSku {
  const UnifiedSku({
    required this.id,
    required this.skuCode,
    required this.basePrice,
    this.variantName,
    this.costPrice,
    this.availableQuantity = 0,
    this.shopeeMapping,
    this.tiktokMapping,
    this.suggestedMapping,
  });

  final int id;
  final String skuCode;
  final String? variantName;

  /// Giá bán gốc trên SmartOmni.
  final double basePrice;

  /// Giá vốn; `null` = chưa nhập.
  final double? costPrice;

  /// Có thể bán = tồn − giữ chỗ (BE tính sẵn, không âm).
  final int availableQuantity;
  final MarketplaceMapping? shopeeMapping;
  final MarketplaceMapping? tiktokMapping;

  /// Listing BE đoán là của SKU này (ghép nối làm trên web, app chỉ đọc).
  final MarketplaceMapping? suggestedMapping;

  MarketplaceMapping? mappingFor(Platform p) => switch (p) {
    Platform.shopee => shopeeMapping,
    Platform.tiktokShop => tiktokMapping,
  };

  StockLevel get level => stockLevelOf(availableQuantity);

  factory UnifiedSku.fromJson(JsonMap json) => UnifiedSku(
    id: Json.asInt(json['id']) ?? 0,
    skuCode: _text(json['skuCode']) ?? '',
    variantName: _text(json['variantName']),
    basePrice: Json.asDouble(json['basePrice']) ?? 0,
    costPrice: Json.asDouble(json['costPrice']),
    availableQuantity: Json.asInt(json['availableQuantity']) ?? 0,
    shopeeMapping: MarketplaceMapping.tryParse(
      json['shopeeMapping'],
      platform: Platform.shopee,
    ),
    tiktokMapping: MarketplaceMapping.tryParse(
      json['tiktokMapping'],
      platform: Platform.tiktokShop,
    ),
    suggestedMapping: MarketplaceMapping.tryParse(json['suggestedMapping']),
  );

  UnifiedSku withCostPrice(double? value) => UnifiedSku(
    id: id,
    skuCode: skuCode,
    variantName: variantName,
    basePrice: basePrice,
    costPrice: value,
    availableQuantity: availableQuantity,
    shopeeMapping: shopeeMapping,
    tiktokMapping: tiktokMapping,
    suggestedMapping: suggestedMapping,
  );
}

/// Sản phẩm trong catalog hợp nhất (`UnifiedProductDto`): kèm ảnh, tồn khả
/// dụng và liên kết sàn của từng SKU. BE chỉ trả sản phẩm chưa ẩn.
class UnifiedProduct {
  const UnifiedProduct({
    required this.id,
    required this.name,
    this.description,
    this.status,
    this.category,
    this.imageUrl,
    this.shopeeProductUrl,
    this.tiktokProductUrl,
    this.skus = const [],
  });

  final int id;
  final String name;
  final String? description;

  /// `ACTIVE` | `HIDDEN` (BE đã lọc HIDDEN).
  final String? status;
  final String? category;
  final String? imageUrl;
  final String? shopeeProductUrl;
  final String? tiktokProductUrl;
  final List<UnifiedSku> skus;

  double? get minPrice => skus.isEmpty
      ? null
      : skus.map((s) => s.basePrice).reduce((a, b) => a < b ? a : b);

  double? get maxPrice => skus.isEmpty
      ? null
      : skus.map((s) => s.basePrice).reduce((a, b) => a > b ? a : b);

  /// Tổng có thể bán của mọi SKU.
  int get totalAvailable => skus.fold(0, (sum, s) => sum + s.availableQuantity);

  /// Link sản phẩm trên [p]: link cấp sản phẩm, không có thì link của SKU
  /// đầu tiên đã liên kết.
  String? productUrlFor(Platform p) =>
      switch (p) {
        Platform.shopee => shopeeProductUrl,
        Platform.tiktokShop => tiktokProductUrl,
      } ??
      skus.map((s) => s.mappingFor(p)?.productUrl).nonNulls.firstOrNull;

  /// Đã liên kết với [p]: có SKU liên kết hoặc có link sản phẩm.
  bool isLinked(Platform p) =>
      skus.any((s) => s.mappingFor(p) != null) || productUrlFor(p) != null;

  List<Platform> get linkedPlatforms => [
    for (final p in Platform.values)
      if (isLinked(p)) p,
  ];

  /// Mức tồn cả sản phẩm (giống M-30 cũ): mọi SKU hết → hết; có SKU hết
  /// hoặc sắp hết → sắp hết. Không có SKU → `null`.
  StockLevel? get stockLevel {
    if (skus.isEmpty) return null;
    if (skus.every((s) => s.level == StockLevel.out)) return StockLevel.out;
    if (skus.any((s) => s.level != StockLevel.ok)) return StockLevel.low;
    return StockLevel.ok;
  }

  factory UnifiedProduct.fromJson(JsonMap json) => UnifiedProduct(
    id: Json.asInt(json['id']) ?? 0,
    name: _text(json['name']) ?? '',
    description: _text(json['description']),
    status: _text(json['status'])?.toUpperCase(),
    category: _text(json['category']),
    imageUrl: _text(json['imageUrl']),
    shopeeProductUrl: _text(json['shopeeProductUrl']),
    tiktokProductUrl: _text(json['tiktokProductUrl']),
    skus: [
      for (final s in (json['skus'] as List<dynamic>? ?? const []))
        if (s is Map<String, dynamic>) UnifiedSku.fromJson(s),
    ],
  );

  /// Thay giá vốn của SKU [skuId] (sau khi PATCH thành công).
  UnifiedProduct withSkuCost(int skuId, double? costPrice) => UnifiedProduct(
    id: id,
    name: name,
    description: description,
    status: status,
    category: category,
    imageUrl: imageUrl,
    shopeeProductUrl: shopeeProductUrl,
    tiktokProductUrl: tiktokProductUrl,
    skus: [
      for (final s in skus) s.id == skuId ? s.withCostPrice(costPrice) : s,
    ],
  );
}

// ------------------------------------------------------------ Đồng bộ từ sàn

/// Trạng thái một lần đồng bộ (`ImportReport.status`, BE ghi chữ thường).
enum ImportRunStatus {
  running,
  completed,
  completedWithErrors,
  stoppedSkuLimit,
  failed,
  unknown;

  static ImportRunStatus fromBackend(String? value) =>
      switch (value?.trim().toUpperCase()) {
        'RUNNING' => running,
        'COMPLETED' || 'SUCCESS' || 'SUCCEEDED' => completed,
        'COMPLETED_WITH_ERRORS' || 'PARTIAL' => completedWithErrors,
        'STOPPED_SKU_LIMIT' => stoppedSkuLimit,
        'FAILED' || 'ERROR' => failed,
        _ => unknown,
      };
}

/// Bộ đếm của một lần đồng bộ (`RunCounters`).
class ImportCounters {
  const ImportCounters({
    this.pages = 0,
    this.productsSeen = 0,
    this.productsCreated = 0,
    this.productsUpdated = 0,
    this.productsSkipped = 0,
    this.productsFailed = 0,
    this.skusCreated = 0,
    this.skusLinked = 0,
    this.skusConflicted = 0,
    this.skusUnmatched = 0,
  });

  final int pages;
  final int productsSeen;
  final int productsCreated;
  final int productsUpdated;
  final int productsSkipped;
  final int productsFailed;
  final int skusCreated;
  final int skusLinked;
  final int skusConflicted;
  final int skusUnmatched;

  factory ImportCounters.fromJson(Object? json) {
    final m = json is Map<String, dynamic> ? json : const <String, dynamic>{};
    int n(String key) => Json.asInt(m[key]) ?? 0;
    return ImportCounters(
      pages: n('pages'),
      productsSeen: n('productsSeen'),
      productsCreated: n('productsCreated'),
      productsUpdated: n('productsUpdated'),
      productsSkipped: n('productsSkipped'),
      productsFailed: n('productsFailed'),
      skusCreated: n('skusCreated'),
      skusLinked: n('skusLinked'),
      skusConflicted: n('skusConflicted'),
      skusUnmatched: n('skusUnmatched'),
    );
  }
}

/// Mục không thành công trong một lần đồng bộ (`ImportReport.Item`).
class ImportItem {
  const ImportItem({
    required this.outcome,
    this.externalProductId,
    this.externalSkuId,
    this.message,
  });

  final String? externalProductId;
  final String? externalSkuId;

  /// Kết quả do BE đặt (vd. `failed`, `skipped`, `conflict`), hiện nguyên văn.
  final String outcome;
  final String? message;

  factory ImportItem.fromJson(JsonMap json) => ImportItem(
    externalProductId: _text(json['externalProductId']),
    externalSkuId: _text(json['externalSkuId']),
    outcome: _text(json['outcome']) ?? '',
    message: _text(json['message']),
  );
}

/// Một lần đồng bộ sản phẩm từ sàn (`ImportReport`). [platform] do app gắn
/// theo endpoint đã gọi (JSON không có).
class ImportRun {
  const ImportRun({
    required this.runId,
    required this.platform,
    required this.status,
    this.startedAt,
    this.finishedAt,
    this.counters = const ImportCounters(),
    this.skuLimit,
    this.skuLimitReached = false,
    this.errorMessage,
    this.items = const [],
    this.itemsOmitted = 0,
  });

  final int runId;
  final Platform platform;
  final ImportRunStatus status;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final ImportCounters counters;
  final int? skuLimit;
  final bool skuLimitReached;
  final String? errorMessage;
  final List<ImportItem> items;

  /// Số mục lỗi BE không gửi kèm (danh sách bị cắt).
  final int itemsOmitted;

  bool get hitSkuLimit =>
      skuLimitReached || status == ImportRunStatus.stoppedSkuLimit;

  factory ImportRun.fromJson(JsonMap json, Platform platform) => ImportRun(
    runId: Json.asInt(json['runId']) ?? 0,
    platform: platform,
    status: ImportRunStatus.fromBackend(_text(json['status'])),
    startedAt: Json.asDate(json['startedAt']),
    finishedAt: Json.asDate(json['finishedAt']),
    counters: ImportCounters.fromJson(json['counters']),
    skuLimit: Json.asInt(json['skuLimit']),
    skuLimitReached: json['skuLimitReached'] == true,
    errorMessage: _text(json['errorMessage']),
    items: [
      for (final i in (json['items'] as List<dynamic>? ?? const []))
        if (i is Map<String, dynamic>) ImportItem.fromJson(i),
    ],
    itemsOmitted: Json.asInt(json['itemsOmitted']) ?? 0,
  );
}

/// Gateway cắt kết nối trước khi BE đồng bộ xong (Nginx production
/// `proxy_read_timeout` 60s → 504/502, hoặc app hết thời gian chờ). BE vẫn
/// chạy tiếp: không phải lỗi, kết quả xem sau ở Lịch sử đồng bộ.
class SyncStillRunning implements Exception {
  const SyncStillRunning(this.platform);

  final Platform platform;

  @override
  String toString() => 'SyncStillRunning(${platform.name})';
}

/// Kết quả "đồng bộ TikTok" (`TiktokAutoImportReportDto`).
class TiktokAutoImportReport {
  const TiktokAutoImportReport({
    this.shopId,
    this.totalProducts = 0,
    this.totalSkus = 0,
    this.importedCount = 0,
    this.linkedExistingCount = 0,
    this.skippedCount = 0,
    this.status,
  });

  final String? shopId;
  final int totalProducts;
  final int totalSkus;
  final int importedCount;
  final int linkedExistingCount;
  final int skippedCount;

  /// `COMPLETED` | `COMPLETED_WITH_ERRORS` | `STOPPED_SKU_LIMIT`.
  final String? status;

  bool get hitSkuLimit => status?.toUpperCase() == 'STOPPED_SKU_LIMIT';

  factory TiktokAutoImportReport.fromJson(JsonMap json) =>
      TiktokAutoImportReport(
        shopId: _text(json['shopId']),
        totalProducts: Json.asInt(json['totalProducts']) ?? 0,
        totalSkus: Json.asInt(json['totalSkus']) ?? 0,
        importedCount: Json.asInt(json['importedCount']) ?? 0,
        linkedExistingCount: Json.asInt(json['linkedExistingCount']) ?? 0,
        skippedCount: Json.asInt(json['skippedCount']) ?? 0,
        status: _text(json['status']),
      );
}

/// Ghép các lần đồng bộ của nhiều sàn, mới nhất trước (không có giờ bắt đầu
/// thì xếp cuối).
List<ImportRun> mergeImportRuns(Iterable<ImportRun> runs) =>
    runs.toList()..sort((a, b) {
      final x = a.startedAt, y = b.startedAt;
      if (x == null && y == null) return 0;
      if (x == null) return 1;
      if (y == null) return -1;
      return y.compareTo(x);
    });

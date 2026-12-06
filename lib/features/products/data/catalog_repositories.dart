import 'package:dio/dio.dart';

import '../../../core/mock/mock_data.dart';
import '../../../core/models/platform.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../../../core/utils/text_fold.dart';
import '../../../l10n/l10n.dart';
import '../domain/catalog.dart';
import '../domain/catalog_repository.dart';

/// Gọi API thật: catalog-service (`/products/unified`, giá vốn) và
/// integration-service (đồng bộ, lịch sử đồng bộ). Mọi API bọc `ApiResponse`,
/// JSON camelCase.
class CatalogRemoteRepository implements CatalogRepository {
  CatalogRemoteRepository(this._dio);

  final Dio _dio;

  /// Đồng bộ chạy xong mới trả kết quả. Nginx production cắt ở 60s
  /// (`proxy_read_timeout`), chờ dư một chút để nhận được 504 của nó.
  static const syncTimeout = Duration(seconds: 70);

  /// Gọi đồng bộ: 502/504 hoặc hết thời gian chờ phản hồi nghĩa là gateway
  /// bỏ cuộc trong khi BE vẫn chạy → [SyncStillRunning].
  Future<T> _sync<T>(Platform platform, Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (e.type == DioExceptionType.receiveTimeout ||
          status == 502 ||
          status == 504) {
        throw SyncStillRunning(platform);
      }
      throw ApiException.fromDio(e);
    }
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<PageResult<UnifiedProduct>> listUnified({
    int page = 0,
    int size = 20,
    String? search,
  }) => _guard(() async {
    final q = search?.trim();
    final res = await _dio.get<Object?>(
      ApiPaths.productsUnified,
      queryParameters: {
        'page': page,
        'size': size,
        if (q != null && q.isNotEmpty) 'search': q,
      },
    );
    return unwrapResponse(
      res.data,
      (data) => PageResult.fromJson(data, UnifiedProduct.fromJson),
    );
  });

  @override
  Future<UnifiedProduct> getUnified(int id) async {
    // shortcut: BE chưa có GET theo id cho catalog hợp nhất, đi lần lượt các
    // trang 100 sản phẩm (đủ cho cửa hàng nhỏ).
    for (var page = 0; ; page++) {
      final result = await listUnified(page: page, size: 100);
      final found = result.items.where((p) => p.id == id).firstOrNull;
      if (found != null) return found;
      if (!result.hasMore || result.items.isEmpty) break;
    }
    throw ApiException(
      type: ApiErrorType.notFound,
      message: appL10n.productNotFound,
    );
  }

  @override
  Future<double?> updateCostPrice(int skuId, double? costPrice) =>
      _guard(() async {
        final res = await _dio.patch<Object?>(
          ApiPaths.skuCostPrice(skuId),
          data: {'costPrice': costPrice},
        );
        // BE trả entity `ProductSku`; không có thì giữ giá vừa gửi.
        return unwrapResponse(
          res.data,
          (data) => data is Map<String, dynamic>
              ? Json.asDouble(data['costPrice'])
              : costPrice,
        );
      });

  @override
  Future<ImportRun> syncShopee() => _sync(Platform.shopee, () async {
    final res = await _dio.post<Object?>(
      ApiPaths.shopeeProductImport,
      options: Options(receiveTimeout: syncTimeout),
    );
    return unwrapResponse(
      res.data,
      (data) => ImportRun.fromJson(
        data as Map<String, dynamic>? ?? const {},
        Platform.shopee,
      ),
    );
  });

  @override
  Future<TiktokAutoImportReport> syncTiktok() =>
      _sync(Platform.tiktokShop, () async {
        final res = await _dio.post<Object?>(
          ApiPaths.tiktokAutoImport,
          options: Options(receiveTimeout: syncTimeout),
        );
        return unwrapResponse(
          res.data,
          (data) => TiktokAutoImportReport.fromJson(
            data as Map<String, dynamic>? ?? const {},
          ),
        );
      });

  Future<List<ImportRun>> _runs(String path, Platform p, int limit) =>
      _guard(() async {
        final res = await _dio.get<Object?>(
          path,
          queryParameters: {'limit': limit},
        );
        return unwrapResponse(
          res.data,
          (data) => [
            for (final r in (data as List<dynamic>? ?? const []))
              if (r is Map<String, dynamic>) ImportRun.fromJson(r, p),
          ],
        );
      });

  /// Một sàn lỗi (vd. chưa kết nối) vẫn hiện lịch sử của sàn còn lại; cả hai
  /// lỗi thì báo lỗi.
  @override
  Future<List<ImportRun>> importRuns({int limit = 10}) async {
    final results = await Future.wait([
      for (final (path, p) in [
        (ApiPaths.shopeeImportRuns, Platform.shopee),
        (ApiPaths.tiktokImportRuns, Platform.tiktokShop),
      ])
        _runs(path, p, limit).then<Object>((v) => v, onError: (Object e) => e),
    ]);
    final ok = results.whereType<List<ImportRun>>().toList();
    if (ok.isEmpty) throw results.first;
    return mergeImportRuns(ok.expand((r) => r));
  }
}

/// Dữ liệu mẫu: 4 sản phẩm đang bán của [MockData.products] (sản phẩm ẩn
/// không có trong catalog hợp nhất, như BE), 3 có ảnh asset.
class CatalogMockRepository implements CatalogRepository {
  CatalogMockRepository({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    _products.addAll(_seedProducts(_clock()));
    _runs.addAll(_seedRuns(_clock()));
  }

  final DateTime Function() _clock;
  final List<UnifiedProduct> _products = [];
  final List<ImportRun> _runs = [];

  static List<UnifiedProduct> _seedProducts(DateTime now) => [
    for (final (id, name, desc, skus, shopee, tiktok) in MockData.products)
      if (!MockData.hiddenProductIds.contains(id))
        UnifiedProduct(
          id: id,
          name: name,
          description: desc,
          status: 'ACTIVE',
          category: MockData.productCatalogInfo[id]?.$1,
          imageUrl: MockData.productCatalogInfo[id]?.$2,
          shopeeProductUrl: shopee,
          tiktokProductUrl: tiktok,
          skus: [
            for (final (skuId, code, variant, price) in skus)
              UnifiedSku(
                id: skuId,
                skuCode: code,
                variantName: variant,
                basePrice: price,
                costPrice: MockData.skuCostPrices[skuId],
                availableQuantity: switch (MockData.inventory[skuId]) {
                  (final onHand, final held) when onHand > held =>
                    onHand - held,
                  _ => 0,
                },
                shopeeMapping: shopee == null
                    ? null
                    : MarketplaceMapping(
                        id: skuId * 10 + 1,
                        platform: Platform.shopee,
                        platformItemId: '2290$id',
                        externalSkuId: '$skuId',
                        sellerSku: code,
                        platformPrice: price + 5000,
                        currency: 'VND',
                        externalStatus: 'NORMAL',
                        lastSyncedAt: now.subtract(const Duration(minutes: 5)),
                        productUrl: shopee,
                      ),
                tiktokMapping:
                    tiktok == null ||
                        MockData.tiktokUnlinkedSkuIds.contains(skuId)
                    ? null
                    : MarketplaceMapping(
                        id: skuId * 10 + 2,
                        platform: Platform.tiktokShop,
                        platformItemId: '1729$id',
                        externalSkuId: '17${skuId}0',
                        sellerSku: code,
                        platformPrice: price,
                        currency: 'VND',
                        externalStatus: 'ACTIVATE',
                        lastSyncedAt: now.subtract(
                          const Duration(days: 2, hours: 3),
                        ),
                        productUrl: tiktok,
                      ),
              ),
          ],
        ),
  ];

  static List<ImportRun> _seedRuns(DateTime now) => [
    ImportRun(
      runId: 2,
      platform: Platform.shopee,
      status: ImportRunStatus.completedWithErrors,
      startedAt: now.subtract(const Duration(days: 1, minutes: 2)),
      finishedAt: now.subtract(const Duration(days: 1)),
      counters: const ImportCounters(
        pages: 1,
        productsSeen: 5,
        productsUpdated: 4,
        productsFailed: 1,
        skusLinked: 9,
        skusConflicted: 1,
      ),
      items: const [
        ImportItem(
          externalProductId: '22905',
          externalSkuId: '501',
          outcome: 'conflict',
          message: 'Seller SKU KB-HOATIET-DO is linked to another product',
        ),
      ],
      itemsOmitted: 2,
    ),
    ImportRun(
      runId: 1,
      platform: Platform.tiktokShop,
      status: ImportRunStatus.failed,
      startedAt: now.subtract(const Duration(days: 3, hours: 2)),
      finishedAt: now.subtract(const Duration(days: 3, hours: 2)),
      errorMessage: 'TikTok Shop access token expired, reconnect the shop',
    ),
  ];

  @override
  Future<PageResult<UnifiedProduct>> listUnified({
    int page = 0,
    int size = 20,
    String? search,
  }) async {
    await MockDelay.short();
    final q = foldVietnamese(search?.trim() ?? '');
    final all = [
      for (final p in _products.reversed)
        if (q.isEmpty ||
            foldVietnamese(p.name).contains(q) ||
            p.skus.any((s) => foldVietnamese(s.skuCode).contains(q)))
          p,
    ];
    final start = page * size;
    return PageResult(
      items: start >= all.length
          ? const []
          : all.sublist(start, (start + size).clamp(0, all.length)),
      page: page,
      size: size,
      totalElements: all.length,
      totalPages: (all.length / size).ceil(),
    );
  }

  @override
  Future<UnifiedProduct> getUnified(int id) async {
    await MockDelay.short();
    return _products.firstWhere(
      (p) => p.id == id,
      orElse: () => throw ApiException(
        type: ApiErrorType.notFound,
        message: appL10n.productNotFound,
      ),
    );
  }

  @override
  Future<double?> updateCostPrice(int skuId, double? costPrice) async {
    await MockDelay.short();
    final i = _products.indexWhere((p) => p.skus.any((s) => s.id == skuId));
    if (i < 0) {
      throw ApiException(
        type: ApiErrorType.notFound,
        message: appL10n.productNotFound,
      );
    }
    _products[i] = _products[i].withSkuCost(skuId, costPrice);
    return costPrice;
  }

  @override
  Future<ImportRun> syncShopee() async {
    await MockDelay.short();
    final now = _clock();
    final run = ImportRun(
      runId: _runs.fold(0, (m, r) => r.runId > m ? r.runId : m) + 1,
      platform: Platform.shopee,
      status: ImportRunStatus.completed,
      startedAt: now,
      finishedAt: now,
      counters: const ImportCounters(
        pages: 1,
        productsSeen: 4,
        productsUpdated: 4,
        skusLinked: 9,
      ),
    );
    _runs.insert(0, run);
    return run;
  }

  @override
  Future<TiktokAutoImportReport> syncTiktok() async {
    await MockDelay.short();
    return const TiktokAutoImportReport(
      shopId: '7495120036',
      totalProducts: 3,
      totalSkus: 6,
      linkedExistingCount: 5,
      skippedCount: 1,
      status: 'COMPLETED',
    );
  }

  @override
  Future<List<ImportRun>> importRuns({int limit = 10}) async {
    await MockDelay.short();
    return mergeImportRuns(_runs);
  }
}

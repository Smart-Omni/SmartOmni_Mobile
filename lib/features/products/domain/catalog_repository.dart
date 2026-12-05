import '../../../core/network/api_response.dart';
import 'catalog.dart';

/// Catalog hợp nhất của M-30/M-31 (giống trang Sản phẩm trên web): sản phẩm
/// kèm ảnh, tồn khả dụng, liên kết sàn; đồng bộ từ Shopee / TikTok Shop.
abstract class CatalogRepository {
  /// GET /api/v1/products/unified?page=&size=&search=
  Future<PageResult<UnifiedProduct>> listUnified({
    int page = 0,
    int size = 20,
    String? search,
  });

  /// Một sản phẩm (BE không có API theo id: tìm trong các trang của
  /// `/unified`). Dùng khi mở M-31 mà danh sách chưa có sản phẩm đó.
  Future<UnifiedProduct> getUnified(int id);

  /// PATCH /api/v1/products/skus/{skuId}/cost-price `{ costPrice }`.
  /// [costPrice] `null` = xóa giá vốn. Trả giá vốn BE đã lưu.
  Future<double?> updateCostPrice(int skuId, double? costPrice);

  /// POST /api/v1/marketplace-connections/shopee/products/import
  Future<ImportRun> syncShopee();

  /// POST /api/v1/tiktok/catalog/auto-import
  Future<TiktokAutoImportReport> syncTiktok();

  /// Lịch sử đồng bộ của cả hai sàn, mới nhất trước:
  /// GET …/shopee/products/import-runs + GET /api/v1/tiktok/products/import-runs.
  Future<List<ImportRun>> importRuns({int limit = 10});
}

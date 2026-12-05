import 'product.dart';

/// Danh sách sản phẩm kiểu cũ, chỉ còn M-40 dùng (ghép tên vào tồn kho).
/// M-30/M-31 đọc catalog hợp nhất: xem `CatalogRepository`.
abstract class ProductsRepository {
  /// Danh sách sản phẩm của tenant, kèm SKU.
  /// GET /api/v1/products + GET /api/v1/products/skus?productIds=…
  Future<List<Product>> listProducts();
}

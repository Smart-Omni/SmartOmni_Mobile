import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../data/products_repositories.dart';
import '../domain/product.dart';
import '../domain/products_repository.dart';

final productsRepositoryProvider = Provider<ProductsRepository>((ref) {
  return ref.watch(productsUseRemoteProvider)
      ? ProductsRemoteRepository(ref.watch(dioProvider))
      : ProductsMockRepository();
});

/// Danh sách sản phẩm kiểu cũ (`/products` + `/products/skus`), M-40 dùng để
/// ghép tên sản phẩm, biến thể vào tồn kho. M-30/M-31 dùng
/// `catalog_providers.dart`.
///
/// `false`: dữ liệu mẫu.
final productsUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.products),
);

final productsListProvider = FutureProvider.autoDispose<List<Product>>(
  (ref) => ref.watch(productsRepositoryProvider).listProducts(),
);

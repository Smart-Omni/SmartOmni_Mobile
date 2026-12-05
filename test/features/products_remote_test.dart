import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/features/products/data/products_repositories.dart';

import '../helpers/fake_backend.dart';

/// Entity `Product` như BE trả (camelCase).
Map<String, Object?> _product(
  int id,
  String name, {
  String status = 'ACTIVE',
}) => {
  'id': id,
  'tenantId': 3,
  'name': name,
  'description': 'Mô tả $name',
  'status': status,
  'createdBy': 1,
  'createdAt': '2026-11-10T08:00:00Z',
};

/// Entity `ProductSku`.
Map<String, Object?> _sku(int id, int productId, String code, num? price) => {
  'id': id,
  'tenantId': 3,
  'productId': productId,
  'skuCode': code,
  'variantName': null,
  'basePrice': price,
};

/// `Page` mặc định của Spring.
Map<String, Object?> _page(List<Object?> content) => ok({
  'content': content,
  'totalElements': content.length,
  'totalPages': 1,
  'number': 0,
  'size': 100,
  'first': true,
  'last': true,
});

/// BE giả của Catalog Service (danh sách cũ, M-40 dùng để ghép tên SKU).
class _Catalog {
  _Catalog({this.failSkus = false}) {
    backend = FakeBackend(_handle);
  }

  /// `GET /products/skus` trả 500.
  final bool failSkus;

  late final FakeBackend backend;

  final products = [
    _product(1, 'Áo thun'),
    _product(2, 'Quần jean', status: 'HIDDEN'),
    _product(3, 'Mũ len'),
  ];
  final skus = <int, List<Map<String, Object?>>>{
    1: [_sku(11, 1, 'AT-TRANG-M', 159000), _sku(12, 1, 'AT-DEN-M', 149000)],
    2: [_sku(21, 2, 'QJ-29', 389000)],
    3: [_sku(31, 3, 'ML-01', null)],
  };

  Future<(int, Object?)> _handle(RequestOptions o) async {
    final m = RegExp(r'/api/v1/products/(\d+)(/skus)?$').firstMatch(o.path);
    if (o.path == ApiPaths.productSkusBatch) {
      if (failSkus) return (500, apiError('Lỗi máy chủ'));
      // `@RequestParam List<Long> productIds`: "1,2,3".
      final ids = (o.queryParameters['productIds'] as String)
          .split(',')
          .map(int.parse);
      return (200, ok([for (final id in ids) ...?skus[id]]));
    }
    if (m != null && m.group(2) != null) {
      final id = int.parse(m.group(1)!);
      return (200, ok(skus[id] ?? const []));
    }
    if (m != null) {
      final id = int.parse(m.group(1)!);
      return (200, ok(products.firstWhere((p) => p['id'] == id)));
    }
    return (200, _page(products));
  }
}

void main() {
  group('ProductsRemoteRepository.listProducts', () {
    test('đọc Page<Product> + SKU: HIDDEN = đã ẩn, giá "từ" '
        'nhỏ nhất, basePrice null = 0, không có link sàn', () async {
      final catalog = _Catalog();
      final list = await ProductsRemoteRepository(
        fakeDio(catalog.backend),
      ).listProducts();

      final first = catalog.backend.requests.first;
      expect(first.path, ApiPaths.products);
      expect(first.queryParameters, {
        'page': 0,
        'size': 100,
        'sort': 'createdAt,desc',
      });
      expect([for (final p in list) p.id], [1, 2, 3]);
      expect(list[0].skus.map((s) => s.skuCode), ['AT-TRANG-M', 'AT-DEN-M']);
      expect(list[0].minPrice, 149000);
      expect(list[1].active, isFalse);
      expect(list[2].skus.single.basePrice, 0);
      expect(list.every((p) => p.marketplaceUrls.isEmpty), isTrue);
    });

    test('SKU lấy một lần ở /products/skus?productIds=1,2,3, ghép theo '
        'productId; sản phẩm không có SKU thì rỗng', () async {
      final catalog = _Catalog();
      catalog.products.add(_product(4, 'Khăn'));
      final list = await ProductsRemoteRepository(
        fakeDio(catalog.backend),
      ).listProducts();

      expect(catalog.backend.requests, hasLength(2));
      final skuReq = catalog.backend.requests.last;
      expect(skuReq.path, ApiPaths.productSkusBatch);
      expect(skuReq.queryParameters, {'productIds': '1,2,3,4'});
      expect(catalog.backend.calls(ApiPaths.productSkus(1)), 0);
      expect(list.firstWhere((p) => p.id == 2).skus.single.skuCode, 'QJ-29');
      expect(list.firstWhere((p) => p.id == 4).skus, isEmpty);
    });

    test('danh sách sản phẩm rỗng → không gọi /products/skus', () async {
      final catalog = _Catalog()..products.clear();
      final list = await ProductsRemoteRepository(
        fakeDio(catalog.backend),
      ).listProducts();
      expect(list, isEmpty);
      expect(catalog.backend.requests.single.path, ApiPaths.products);
    });

    test('/products/skus lỗi → cả danh sách lỗi', () async {
      final catalog = _Catalog(failSkus: true);
      await expectLater(
        ProductsRemoteRepository(fakeDio(catalog.backend)).listProducts(),
        throwsA(isA<ApiException>()),
      );
    });
  });
}

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show Locale;

import '../../../core/models/platform.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../products/data/products_repositories.dart';
import '../domain/storefront_repository.dart';

/// Câu lỗi tiếng Việt (app chỉ có giao diện tiếng Việt).
AppLocalizations get _l10n => lookupAppLocalizations(const Locale('vi'));

/// C-10 / C-11 gọi catalog công khai của BE `ae83b09` (catalog-service,
/// `PublicStorefrontController`). Không gắn token (`ApiPaths.isPublic`): BE
/// cho vào ẩn danh nhưng vẫn từ chối token hết hạn. 404 (cửa hàng không có /
/// bị khóa, sản phẩm ẩn) báo câu tiếng Việt.
class StorefrontRemoteRepository implements StorefrontRepository {
  StorefrontRemoteRepository(this._dio);

  final Dio _dio;

  @override
  Future<PageResult<StorefrontProduct>> listProducts(
    String subdomain, {
    int page = 0,
    int size = storefrontPageSize,
  }) => _get(
    ApiPaths.storefrontProducts(subdomain),
    query: {'page': page, 'size': size},
    notFound: _l10n.storefrontErrStoreNotFound,
    parse: (data) => PageResult.fromJson(data, StorefrontProduct.fromJson),
  );

  @override
  Future<StorefrontProduct> getProduct(String subdomain, int productId) => _get(
    ApiPaths.storefrontProduct(subdomain, productId),
    notFound: 'Sản phẩm này không còn bán ở cửa hàng.',
    parse: (data) => StorefrontProduct.fromJson(
      data is JsonMap ? data : const <String, dynamic>{},
    ),
  );

  Future<T> _get<T>(
    String path, {
    Map<String, Object>? query,
    required String notFound,
    required T Function(Object? data) parse,
  }) async {
    try {
      final res = await _dio.get<Object?>(path, queryParameters: query);
      return unwrapResponse<T>(res.data, parse);
    } on DioException catch (e) {
      final api = ApiException.fromDio(e);
      if (api.type == ApiErrorType.notFound) {
        throw ApiException(
          type: ApiErrorType.notFound,
          message: notFound,
          statusCode: api.statusCode,
          code: api.code,
        );
      }
      throw api;
    }
  }
}

/// Mock (chỉ chế độ USE_MOCK): `shopdemo` dùng sản phẩm mẫu của Merchant
/// (đang bán); `hoamoc` có bộ riêng, gồm một biến thể hết hàng và một sản
/// phẩm có offer không có link; cửa hàng khác chưa có sản phẩm.
class StorefrontMockRepository implements StorefrontRepository {
  final _shop1 = ProductsMockRepository();

  static const _hoaMoc = [
    StorefrontProduct(
      id: 2001,
      name: 'Son kem lì Hoa Mộc',
      description: 'Lên màu chuẩn, giữ màu 6 giờ.',
      variants: [
        StorefrontVariant(
          id: 200101,
          name: 'Đỏ gạch',
          offers: [
            StorefrontOffer(
              platform: Platform.shopee,
              price: 189000,
              available: true,
              url: 'https://shopee.vn/hoamoc-son-kem',
            ),
          ],
        ),
        StorefrontVariant(
          id: 200102,
          name: 'Hồng đất',
          offers: [
            StorefrontOffer(
              platform: Platform.shopee,
              price: 189000,
              available: false,
              url: 'https://shopee.vn/hoamoc-son-kem',
            ),
          ],
        ),
      ],
    ),
    StorefrontProduct(
      id: 2002,
      name: 'Sữa rửa mặt trà xanh',
      variants: [
        StorefrontVariant(
          id: 200201,
          name: '150 ml',
          offers: [
            StorefrontOffer(
              platform: Platform.shopee,
              price: 129000,
              available: true,
              url: 'https://shopee.vn/hoamoc-srm',
            ),
            StorefrontOffer(
              platform: Platform.tiktokShop,
              price: 125000,
              available: true,
              url: 'https://shop.tiktok.com/hoamoc-srm',
            ),
          ],
        ),
      ],
    ),
    StorefrontProduct(
      id: 2003,
      name: 'Kem chống nắng SPF 50',
      variants: [
        StorefrontVariant(
          id: 200301,
          name: '50 ml',
          offers: [
            StorefrontOffer(
              platform: Platform.tiktokShop,
              price: 245000,
              available: true,
            ),
          ],
        ),
      ],
    ),
  ];

  Future<List<StorefrontProduct>> _products(String subdomain) async =>
      switch (subdomain.toLowerCase()) {
        'shopdemo' => [
          for (final p in await _shop1.listProducts())
            if (p.active)
              StorefrontProduct(
                id: p.id,
                name: p.name,
                description: p.description,
                variants: [
                  for (final s in p.skus)
                    StorefrontVariant(
                      id: s.id,
                      name: s.variantName ?? 'Standard',
                      offers: [
                        for (final MapEntry(key: platform, value: url)
                            in p.marketplaceUrls.entries)
                          StorefrontOffer(
                            platform: platform,
                            price: s.basePrice,
                            available: true,
                            url: url,
                          ),
                      ],
                    ),
                ],
              ),
        ],
        'hoamoc' => _hoaMoc,
        _ => const <StorefrontProduct>[],
      };

  @override
  Future<PageResult<StorefrontProduct>> listProducts(
    String subdomain, {
    int page = 0,
    int size = storefrontPageSize,
  }) async {
    await MockDelay.short();
    final all = await _products(subdomain);
    final items = all.skip(page * size).take(size).toList();
    return PageResult(
      items: items,
      page: page,
      size: size,
      totalElements: all.length,
      totalPages: all.isEmpty ? 0 : (all.length / size).ceil(),
    );
  }

  @override
  Future<StorefrontProduct> getProduct(String subdomain, int productId) async {
    await MockDelay.short();
    return (await _products(subdomain)).firstWhere(
      (p) => p.id == productId,
      orElse: () => throw ApiException(
        type: ApiErrorType.notFound,
        message: _l10n.storefrontErrProductNotFound,
      ),
    );
  }
}

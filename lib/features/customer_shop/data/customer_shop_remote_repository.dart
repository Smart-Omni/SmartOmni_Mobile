import 'package:dio/dio.dart';

import '../../../core/auth/session.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../l10n/l10n.dart';
import '../../auth/data/auth_remote_repository.dart';
import '../domain/customer_shop.dart';

/// Cửa hàng của khách qua BE thật (tài khoản khách dùng chung mọi cửa hàng):
/// - `GET /api/v1/loyalty/me/shops` (order-service, camelCase):
///   `[{ tenantId, subdomain, name, logoUrl, tier, points, locked, joinedAt }]`.
/// - `GET /api/v1/tenants/public/by-subdomain/{subdomain}` (công khai):
///   `{ subdomain, storeName, logoUrl, status, ... }`.
/// - `POST /api/v1/auth/switch-shop { subdomain }` -> `AuthResponse`.
class CustomerShopRemoteRepository implements CustomerShopRepository {
  CustomerShopRemoteRepository(this._dio);

  final Dio _dio;

  /// Một phần tử của `/loyalty/me/shops`. Thiếu `tenantId` thì bỏ.
  static CustomerShop? shopFromJson(Object? json) {
    if (json is! JsonMap) return null;
    final tenantId = Json.asInt(json['tenantId']);
    if (tenantId == null) return null;
    final code = normalizeShopCode(Json.asString(json['subdomain']) ?? '');
    final name = Json.asString(json['name'])?.trim() ?? '';
    final points = Json.asInt(json['points']) ?? 0;
    return CustomerShop(
      tenantId: tenantId,
      code: code,
      name: name.isEmpty ? code : name,
      logoUrl: _blankToNull(json['logoUrl']),
      points: points < 0 ? 0 : points,
      tierName: _blankToNull(json['tier']),
      locked: json['locked'] == true,
    );
  }

  static String? _blankToNull(Object? v) {
    final s = v?.toString().trim();
    return s == null || s.isEmpty ? null : s;
  }

  @override
  Future<List<CustomerShop>> listMyShops() async {
    try {
      final res = await _dio.get<Object?>(ApiPaths.loyaltyMyShops);
      return unwrapResponse<List<CustomerShop>>(
        res.data,
        (data) => [
          for (final e in (data is List ? data : const [])) ?shopFromJson(e),
        ],
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<ShopPreview> previewShop(String code) async {
    final c = normalizeShopCode(code);
    try {
      final res = await _dio.get<Object?>(ApiPaths.publicTenant(c));
      final json = unwrapResponse<JsonMap>(
        res.data,
        (data) => data is JsonMap ? data : const {},
      );
      final status = Json.asString(json['status'])?.toUpperCase();
      if (status != null && status != 'ACTIVE') throw _unavailable();
      final subdomain = _blankToNull(json['subdomain']) ?? c;
      return ShopPreview(
        code: normalizeShopCode(subdomain),
        name: _blankToNull(json['storeName']) ?? subdomain,
        logoUrl: _blankToNull(json['logoUrl']),
      );
    } on DioException catch (e) {
      final error = ApiException.fromDio(e);
      throw switch (error.type) {
        ApiErrorType.notFound => _notFound(error),
        // BE trả 400 "Cửa hàng hiện đang tạm ngưng hoạt động" cho shop khóa.
        ApiErrorType.validation => _unavailable(),
        _ => error,
      };
    }
  }

  @override
  Future<Session> switchShop(String code, {required Session current}) async {
    try {
      final res = await _dio.post<Object?>(
        ApiPaths.switchShop,
        data: {'subdomain': normalizeShopCode(code)},
      );
      return unwrapResponse<Session>(
        res.data,
        (data) => sessionFromAuthResponse(data! as JsonMap),
      );
    } on DioException catch (e) {
      final error = ApiException.fromDio(e);
      throw switch (error.code) {
        'STORE_NOT_FOUND' => _notFound(error),
        'TENANT_LOCKED' => ApiException(
          type: ApiErrorType.forbidden,
          message: appL10n.shopLockedError,
          statusCode: error.statusCode,
          code: error.code,
        ),
        _ => error,
      };
    }
  }

  static ApiException _notFound(ApiException error) => ApiException(
    type: ApiErrorType.notFound,
    message: appL10n.registerErrShopNotFound,
    statusCode: error.statusCode,
    code: error.code ?? 'STORE_NOT_FOUND',
  );

  static ApiException _unavailable() => ApiException(
    type: ApiErrorType.validation,
    message: appL10n.shopUnavailable,
  );
}

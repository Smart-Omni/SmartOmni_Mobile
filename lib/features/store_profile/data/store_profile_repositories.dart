import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../../auth/data/mock_account_store.dart';
import '../../customer_shop/data/customer_shop_mock_repository.dart';
import '../domain/store_profile.dart';

/// `TenantProfileResponse` (camelCase) -> [StoreProfile].
StoreProfile storeProfileFromJson(JsonMap json) {
  String text(Object? v) => v is String ? v : '';
  final company = text(json['companyName']);
  final sf = json['storefront'] is JsonMap
      ? json['storefront'] as JsonMap
      : const <String, Object?>{};
  final features = json['features'] is JsonMap
      ? json['features'] as JsonMap
      : const <String, Object?>{};
  final storeName = text(sf['storeName']);
  final planName = text(features['planName']);
  final planType = text(json['planType']);
  return StoreProfile(
    companyName: company,
    subdomain: text(json['subdomain']),
    planType: planType.isEmpty ? null : planType,
    planName: planName.isEmpty ? null : planName,
    storefront: StorefrontConfig(
      storeName: storeName.trim().isEmpty ? company : storeName,
      logoUrl: text(sf['logoUrl']),
      bannerUrl: text(sf['bannerUrl']),
      primaryColor: text(sf['primaryColor']),
      supportPhone: text(sf['supportPhone']),
      address: text(sf['address']),
    ),
  );
}

class StoreProfileRemoteRepository implements StoreProfileRepository {
  StoreProfileRemoteRepository(this._dio);

  final Dio _dio;

  @override
  Future<StoreProfile> getProfile() async {
    try {
      final res = await _dio.get<Object?>(ApiPaths.tenantsMe);
      return unwrapResponse(
        res.data,
        (d) => storeProfileFromJson(d! as JsonMap),
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<StoreProfile> updateStorefront(StorefrontConfig config) async {
    try {
      final res = await _dio.put<Object?>(
        ApiPaths.tenantsStorefront,
        data: config.toJson(),
      );
      return unwrapResponse(
        res.data,
        (d) => storeProfileFromJson(d! as JsonMap),
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}

/// Hồ sơ cửa hàng mẫu theo cửa hàng mock của phiên; sửa thì giữ trong
/// [MockAccountStore] tới khi tắt app.
class StoreProfileMockRepository implements StoreProfileRepository {
  StoreProfileMockRepository({
    required this.store,
    this.tenantId,
    this.subdomain,
  });

  final MockAccountStore store;
  final int? tenantId;
  final String? subdomain;

  Map<int, StorefrontConfig> get _saved => store.storefronts;

  @override
  Future<StoreProfile> getProfile() async {
    await MockDelay.short();
    return _profile();
  }

  @override
  Future<StoreProfile> updateStorefront(StorefrontConfig config) async {
    await MockDelay.short();
    _saved[tenantId ?? 0] = StorefrontConfig(
      storeName: config.storeName.trim(),
      logoUrl: config.logoUrl.trim(),
      bannerUrl: config.bannerUrl.trim(),
      primaryColor: config.primaryColor.trim(),
      supportPhone: config.supportPhone.trim(),
      address: config.address.trim(),
    );
    return _profile();
  }

  StoreProfile _profile() {
    final shop = CustomerShopMockRepository.all
        .where((s) => s.tenantId == tenantId)
        .firstOrNull;
    final name = shop?.name ?? 'Shop Demo';
    return StoreProfile(
      companyName: name,
      subdomain: subdomain ?? shop?.code ?? '',
      planType: 'PRO',
      planName: 'PRO',
      storefront:
          _saved[tenantId ?? 0] ??
          StorefrontConfig(
            storeName: name,
            logoUrl: shop?.logoUrl ?? '',
            primaryColor: StoreProfileRules.presetColors.first,
            supportPhone: '0901234567',
          ),
    );
  }
}

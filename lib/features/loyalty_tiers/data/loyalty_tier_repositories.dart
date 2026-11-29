import 'package:dio/dio.dart';

import '../../../core/models/platform.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../domain/loyalty_tiers.dart';

/// T-30 gọi `/api/v1/loyalty/tiers` (order-service) và
/// `/api/v1/tiktok/vouchers/batches` (integration-service), BE `ae83b09`.
/// JSON camelCase như DTO Java.
class LoyaltyTierRemoteRepository implements LoyaltyTierRepository {
  LoyaltyTierRemoteRepository(this._dio);

  final Dio _dio;

  @override
  Future<List<TierSetup>> getSetups() => _call(
    () => _dio.get<Object?>(ApiPaths.loyaltyTiers),
    (data) => [
      for (final e in (data is List ? data : const []))
        if (e is JsonMap) ?TierSetup.tryFromJson(e),
    ],
  );

  @override
  Future<TierSetup> save(TierSetup setup, List<TierConfig> tiers) => _call(
    () => _dio.put<Object?>(
      ApiPaths.loyaltyTiers,
      data: {
        'connectionId': setup.connectionId,
        'tiers': [for (final t in tiers) t.toJson(setup.platform)],
      },
    ),
    (data) =>
        (data is JsonMap ? TierSetup.tryFromJson(data) : null) ??
        TierSetup(
          connectionId: setup.connectionId,
          platform: setup.platform,
          shopName: setup.shopName,
          tiers: tiers,
        ),
  );

  @override
  Future<List<TiktokBatch>> tiktokBatches() => _call(
    () => _dio.get<Object?>(ApiPaths.tiktokVoucherBatches),
    (data) => [
      for (final e in (data is List ? data : const []))
        if (e is JsonMap) ?TiktokBatch.tryFromJson(e),
    ],
  );

  Future<T> _call<T>(
    Future<Response<Object?>> Function() request,
    T Function(Object? data) parse,
  ) async {
    try {
      final res = await request();
      return unwrapResponse<T>(res.data, parse);
    } on DioException catch (e) {
      final api = ApiException.fromDio(e);
      if (saveFailureOf(api) case final failure?) throw failure;
      throw api;
    }
  }

  /// Lỗi lưu mốc của BE → [TierSaveFailure]; `null` nếu không phải lỗi mốc.
  /// `INVALID_TIERS` có câu về lô mã TikTok ("TikTok batch …", "No ongoing
  /// TikTok code batch …", "Choose the TikTok code batch …") là lỗi lô mã.
  static TierSaveFailure? saveFailureOf(ApiException e) => switch (e.code) {
    'CONNECTION_NOT_CONNECTED' => TierSaveFailure(
      TierSaveFailureKind.notConnected,
      message: e.message,
    ),
    'INVALID_TIERS' => TierSaveFailure(
      RegExp(r'tiktok', caseSensitive: false).hasMatch(e.message)
          ? TierSaveFailureKind.batch
          : TierSaveFailureKind.invalid,
      message: e.message,
    ),
    _ => null,
  };
}

/// Mock: Shopee và TikTok Shop đều đang kết nối, chưa có mốc (để thử "Dùng
/// gợi ý"); TikTok có 3 lô mã mẫu, lô Diamond đã hết mã.
class LoyaltyTierMockRepository implements LoyaltyTierRepository {
  LoyaltyTierMockRepository();

  var _nextId = 900;
  final Map<int, TierSetup> _setups = {
    1: const TierSetup(
      connectionId: 1,
      platform: Platform.shopee,
      shopName: 'Shop Demo Official',
      provisioningMode: 'api',
      suggested: suggestedTiers,
    ),
    2: const TierSetup(
      connectionId: 2,
      platform: Platform.tiktokShop,
      shopName: 'Shop Demo',
      provisioningMode: 'import',
      suggested: suggestedTiers,
    ),
  };

  static const batches = [
    TiktokBatch(
      title: 'Gold',
      discountType: 'PERCENT_OFF',
      discountValue: 10,
      freeCodes: 40,
    ),
    TiktokBatch(
      title: 'Platinum',
      discountType: 'PERCENT_OFF',
      discountValue: 20,
      freeCodes: 15,
    ),
    TiktokBatch(
      title: 'Diamond',
      discountType: 'PERCENT_OFF',
      discountValue: 30,
    ),
    TiktokBatch(
      title: 'Freeship 30K',
      discountType: 'FIXED_AMOUNT',
      discountValue: 30000,
      freeCodes: 100,
    ),
  ];

  @override
  Future<List<TierSetup>> getSetups() async {
    await MockDelay.short();
    return _setups.values.toList();
  }

  @override
  Future<TierSetup> save(TierSetup setup, List<TierConfig> tiers) async {
    await MockDelay.short();
    final saved = TierSetup(
      connectionId: setup.connectionId,
      platform: setup.platform,
      shopName: setup.shopName,
      provisioningMode: setup.provisioningMode,
      suggested: setup.suggested,
      tiers: [
        for (final t in tiers)
          TierConfig(
            campaignId: t.campaignId ?? _nextId++,
            name: t.name,
            requiredPoints: t.requiredPoints,
            discountPercent: t.discountPercent,
            tiktokBatchTitle: t.tiktokBatchTitle,
            quantity: 1000,
            availableQuantity: 1000,
          ),
      ],
    );
    _setups[setup.connectionId] = saved;
    return saved;
  }

  @override
  Future<List<TiktokBatch>> tiktokBatches() async {
    await MockDelay.short();
    return batches;
  }
}

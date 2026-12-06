import 'package:dio/dio.dart';

import '../../../core/models/platform.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../domain/voucher_request.dart';

String? _text(Object? v) => switch (v?.toString().trim()) {
  final s? when s.isNotEmpty => s,
  _ => null,
};

VoucherRequest voucherRequestFromJson(JsonMap j) => VoucherRequest(
  id: Json.asInt(j['id']) ?? 0,
  campaignName: _text(j['campaignName']) ?? '—',
  status: RewardStatus.fromCode(_text(j['status'])),
  statusCode: _text(j['status']),
  platform: rewardPlatform(_text(j['platform'])),
  shopName: _text(j['shopName']),
  customerId: Json.asInt(j['customerId']),
  discountPercent: Json.asDouble(j['discountPercent']),
  code: _text(j['code']),
  failureReason: _text(j['failureReason']),
  requestedAt: Json.asDate(j['requestedAt']),
  issuedAt: Json.asDate(j['issuedAt']),
);

class VoucherRequestRemoteRepository implements VoucherRequestRepository {
  VoucherRequestRemoteRepository(this._dio);

  final Dio _dio;

  @override
  Future<List<VoucherRequest>> list() async {
    try {
      final res = await _dio.get<Object?>(ApiPaths.loyaltyRewardRequestsAdmin);
      return unwrapResponse(
        res.data,
        (d) => [
          if (d case final List<Object?> l)
            for (final j in l.whereType<JsonMap>()) voucherRequestFromJson(j),
        ],
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}

class VoucherRequestMockRepository implements VoucherRequestRepository {
  VoucherRequestMockRepository({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  @override
  Future<List<VoucherRequest>> list() async {
    await MockDelay.short();
    final now = _clock();
    DateTime ago(int h) => now.subtract(Duration(hours: h));
    return [
      VoucherRequest(
        id: 41,
        campaignName: 'Hạng Vàng – giảm 10%',
        status: RewardStatus.issued,
        statusCode: 'ISSUED',
        platform: Platform.shopee,
        shopName: 'Mỹ phẩm Hà Linh',
        customerId: 1024,
        discountPercent: 10,
        code: 'SOVIP',
        requestedAt: ago(3),
        issuedAt: ago(3),
      ),
      VoucherRequest(
        id: 40,
        campaignName: 'Hạng Bạc – giảm 5%',
        status: RewardStatus.processing,
        statusCode: 'PROCESSING',
        platform: Platform.tiktokShop,
        shopName: 'Hà Linh Official',
        customerId: 1031,
        discountPercent: 5,
        requestedAt: ago(5),
      ),
      VoucherRequest(
        id: 38,
        campaignName: 'Hạng Vàng – giảm 10%',
        status: RewardStatus.failed,
        statusCode: 'FAILED',
        platform: Platform.tiktokShop,
        shopName: 'Hà Linh Official',
        customerId: 987,
        discountPercent: 10,
        failureReason: 'Hết mã trong lô voucher TikTok Shop',
        requestedAt: ago(26),
      ),
      VoucherRequest(
        id: 35,
        campaignName: 'Hạng Kim cương – giảm 15%',
        status: RewardStatus.issued,
        statusCode: 'ISSUED',
        platform: Platform.shopee,
        shopName: 'Mỹ phẩm Hà Linh',
        customerId: 512,
        discountPercent: 15,
        code: 'KC15A',
        requestedAt: ago(50),
        issuedAt: ago(49),
      ),
    ];
  }
}

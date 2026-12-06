import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../domain/shop_health.dart';
import 'shop_health_json.dart';

/// ai-service `GET /api/v1/ai/insights/health` (TENANT_ADMIN, MANAGER).
class ShopHealthRemoteRepository implements ShopHealthRepository {
  ShopHealthRemoteRepository(this._dio);

  final Dio _dio;

  @override
  Future<ShopHealth> fetch() async {
    try {
      final res = await _dio.get<Object?>(ApiPaths.shopHealth);
      return unwrapResponse(res.data, shopHealthFromJson);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}

/// Dữ liệu mẫu: Shopee 3 điểm Sao Quả Tạ (nguy cơ), LSR 6,8% (chú ý), NFR
/// ổn; TikTok LDR 2,1%, SFCR ổn, chưa có dữ liệu trễ mốc nhận hàng.
class ShopHealthMockRepository implements ShopHealthRepository {
  ShopHealthMockRepository({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  @override
  Future<ShopHealth> fetch() async {
    await MockDelay.short();
    final now = _clock();
    return ShopHealth(
      updatedAt: now,
      totalDueSoon: 5,
      shopee: ShopeeHealth(
        state: 'AVAILABLE',
        connected: true,
        quarterLabel: 'Q4/2026',
        weekLabel: '23/11 – 29/11',
        penaltyPoints: 3,
        penaltyEvents: [
          PenaltyEvent(
            referenceId: 1,
            label: 'Giao hàng trễ',
            points: 2,
            issuedAt: now.subtract(const Duration(days: 12)),
          ),
          PenaltyEvent(
            referenceId: 2,
            label: 'Đơn không thành công',
            points: 1,
            issuedAt: now.subtract(const Duration(days: 30)),
          ),
        ],
        ongoingPunishments: 1,
        lsr: const RateMetric(
          current: 6.8,
          last: 4.1,
          target: 10,
          comparator: '<',
          affectedCount: 7,
        ),
        nfr: const RateMetric(
          current: 1.2,
          last: 0.9,
          target: 10,
          comparator: '<',
          affectedCount: 1,
        ),
        dueSoon: 3,
        lateOrdersCount: 1,
      ),
      tiktok: const TiktokHealth(
        state: 'ESTIMATED',
        connected: true,
        windowLabel: '7 ngày gần nhất',
        checkedOrders: 96,
        estimatedLdr: 2.1,
        lateDispatchCount: 2,
        sfcrState: 'ESTIMATED',
        estimatedSfcr: 1.0,
        sfcrOrders: 1,
        collectionDelayState: 'MISSING_FIELDS',
        dueSoon: 2,
      ),
    );
  }
}

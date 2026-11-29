import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../domain/sales_insights.dart';
import '../../../l10n/l10n.dart';

/// `GET /api/v1/ai/insights/sales?periodDays=` (ai-service, BE `ae83b09`).
/// BE lấy cửa hàng từ JWT; kỳ tính theo giờ Việt Nam, kết thúc hôm nay.
class SalesInsightsRemoteRepository implements SalesInsightsRepository {
  SalesInsightsRemoteRepository(this._dio);

  final Dio _dio;

  @override
  Future<SalesInsights> fetch(InsightsPeriod period) =>
      _get({'periodDays': period.days});

  @override
  Future<SalesInsights> fetchRange(DateTime from, DateTime to) => _get({
    'from': from.toUtc().toIso8601String(),
    'to': to.toUtc().toIso8601String(),
  });

  Future<SalesInsights> _get(Map<String, Object> query) async {
    try {
      final res = await _dio.get<Object?>(
        ApiPaths.salesInsights,
        queryParameters: query,
      );
      return unwrapResponse<SalesInsights>(
        res.data,
        (data) => SalesInsights.fromJson(
          data is JsonMap ? data : const <String, dynamic>{},
        ),
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}

String _two(int v) => v.toString().padLeft(2, '0');

/// Nhãn như BE: 7 ngày → "dd"; kỳ dài → "dd/MM–dd/MM" (6 nhóm).
String _label(InsightsPeriod period, int i, int points) {
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, now.day - period.days + 1);
  if (period == InsightsPeriod.days7) {
    return _two(start.add(Duration(days: i)).day);
  }
  final from = start.add(Duration(days: i * period.days ~/ points));
  final to = start.add(
    Duration(
      days: i == points - 1
          ? period.days - 1
          : (i + 1) * period.days ~/ points - 1,
    ),
  );
  return '${_two(from.day)}/${_two(from.month)}–'
      '${_two(to.day)}/${_two(to.month)}';
}

/// Dữ liệu mẫu cho chế độ mock: số tăng theo độ dài kỳ, TikTok chưa có ảnh
/// chụp phí từ sàn (`estimated`, các phí `null`).
class SalesInsightsMockRepository implements SalesInsightsRepository {
  const SalesInsightsMockRepository();

  /// Mock chỉ cần tổng doanh thu cho ô "Doanh thu hôm nay".
  @override
  Future<SalesInsights> fetchRange(DateTime from, DateTime to) async {
    await MockDelay.short();
    return const SalesInsights(
      periodDays: 1,
      totalSales: 3870000,
      totalOrders: 12,
      shopee: ChannelInsights(connected: true),
      tiktok: ChannelInsights(connected: true),
    );
  }

  @override
  Future<SalesInsights> fetch(InsightsPeriod period) async {
    await MockDelay.short();
    final k = period.days / 7;
    final points = period == InsightsPeriod.days7 ? 7 : 6;
    const shopeeDays = [2.1, 2.65, 1.98, 3.12, 2.89, 3.41, 3.87];
    const tiktokDays = [1.2, 0.9, 1.5, 1.1, 1.8, 1.4, 1.42];
    final chart = [
      for (var i = 0; i < points; i++)
        SalesPoint(
          label: _label(period, i, points),
          shopeeSales: shopeeDays[i] * 1e6 * k / (points / 7),
          tiktokSales: tiktokDays[i] * 1e6 * k / (points / 7),
        ),
    ];
    double sum(double? Function(SalesPoint) f) =>
        chart.fold(0, (t, p) => t + (f(p) ?? 0));
    final shopeeSales = sum((p) => p.shopeeSales);
    final tiktokSales = sum((p) => p.tiktokSales);
    final shopeeOrders = (86 * k).round();
    final tiktokOrders = (41 * k).round();
    return SalesInsights(
      periodDays: period.days,
      periodLabel: appL10n.mockPeriodLabel(period.label),
      currency: 'VND',
      totalSales: shopeeSales + tiktokSales,
      totalOrders: shopeeOrders + tiktokOrders,
      totalRefunds: 420000 * k,
      shopee: ChannelInsights(
        connected: true,
        shopName: 'Shop Demo Official',
        sales: shopeeSales,
        orders: shopeeOrders,
        aov: shopeeSales / shopeeOrders,
        refunds: 300000 * k,
        cancelRate: 4.2,
        trendPct: 12.4,
        deductions: Deductions(
          platformFees: shopeeSales * 0.08,
          sellerShippingCost: 150000 * k,
          buyerRefunds: 300000 * k,
          totalDeductions: shopeeSales * 0.08 + 450000 * k,
          receivedEstimate: shopeeSales * 0.92 - 450000 * k,
        ),
        products: [
          TopProduct(
            skuId: 11,
            sku: 'AT-TRANG-L',
            name: 'Áo thun basic · Trắng/L',
            units: (40 * k).round(),
            sales: 7.6e6 * k,
            mapped: true,
          ),
          TopProduct(
            skuId: 31,
            sku: 'QJ-31',
            name: 'Quần jean · Size 31',
            units: (12 * k).round(),
            sales: 4.2e6 * k,
            mapped: true,
          ),
          TopProduct(
            skuId: 41,
            sku: 'TOTE-01',
            name: 'Túi tote canvas',
            units: (15 * k).round(),
            sales: 2.1e6 * k,
            mapped: true,
          ),
        ],
      ),
      tiktok: ChannelInsights(
        connected: true,
        shopName: 'Shop Demo',
        sales: tiktokSales,
        orders: tiktokOrders,
        aov: tiktokSales / tiktokOrders,
        refunds: 120000 * k,
        cancelRate: 7.5,
        trendPct: -3.1,
        deductions: Deductions(
          buyerRefunds: 120000 * k,
          totalDeductions: 120000 * k,
          receivedEstimate: tiktokSales - 120000 * k,
          estimated: true,
        ),
        products: [
          TopProduct(
            skuId: 11,
            sku: 'AT-TRANG-L',
            name: 'Áo thun basic · Trắng/L',
            units: (18 * k).round(),
            sales: 3.4e6 * k,
            mapped: true,
          ),
          TopProduct(
            sku: 'TT-889120',
            name: 'Mũ len (TikTok)',
            units: (9 * k).round(),
            sales: 1.3e6 * k,
            mapped: false,
          ),
        ],
      ),
      chart: chart,
    );
  }
}

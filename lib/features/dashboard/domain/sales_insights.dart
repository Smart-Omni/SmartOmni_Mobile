import '../../../core/models/platform.dart';
import '../../../core/network/api_response.dart';
import '../../../l10n/l10n.dart';

/// Kỳ M-10 Admin cho chọn. BE (`SalesInsightsService`, `ae83b09`) nhận
/// 7/30/60/90/180/365/730/1095; app chỉ mở 3 kỳ.
enum InsightsPeriod {
  days7(7),
  days30(30),
  days90(90);

  const InsightsPeriod(this.days);

  final int days;

  String get label => appL10n.periodDays(days);
}

/// `GET /api/v1/ai/insights/sales` (record `SalesInsightsResponse`, camelCase).
///
/// Số tiền là `BigDecimal` của BE, đọc thành `double?`: thiếu / `null` thì
/// giữ `null` (hiện "—"), không coi là 0.
class SalesInsights {
  const SalesInsights({
    required this.periodDays,
    this.periodLabel,
    this.currency,
    this.generatedAt,
    this.totalSales,
    this.totalOrders,
    this.totalRefunds,
    required this.shopee,
    required this.tiktok,
    this.chart = const [],
  });

  final int periodDays;

  /// Vd. "23/11/2026 – 29/11/2026" (giờ Việt Nam).
  final String? periodLabel;
  final String? currency;
  final DateTime? generatedAt;
  final double? totalSales;
  final int? totalOrders;
  final double? totalRefunds;
  final ChannelInsights shopee;
  final ChannelInsights tiktok;

  /// Mỗi điểm là một nhóm ngày: 7 ngày → 7 điểm (nhãn "dd"), 30/90 ngày →
  /// 6 điểm (nhãn "dd/MM–dd/MM").
  final List<SalesPoint> chart;

  ChannelInsights channel(Platform p) => switch (p) {
    Platform.shopee => shopee,
    Platform.tiktokShop => tiktok,
  };

  /// Giá trị trung bình đơn cả hai sàn. Không có đơn hoặc thiếu số thì `null`.
  double? get averageOrderValue {
    final sales = totalSales;
    final orders = totalOrders;
    if (sales == null || orders == null || orders <= 0) return null;
    return sales / orders;
  }

  factory SalesInsights.fromJson(JsonMap json) => SalesInsights(
    periodDays: Json.asInt(json['periodDays']) ?? 0,
    periodLabel: Json.asString(json['periodLabel']),
    currency: Json.asString(json['currency']),
    generatedAt: DateTime.tryParse(json['generatedAt']?.toString() ?? ''),
    totalSales: Json.asDouble(json['totalSales']),
    totalOrders: Json.asInt(json['totalOrders']),
    totalRefunds: Json.asDouble(json['totalRefunds']),
    shopee: ChannelInsights.fromJson(json['shopee']),
    tiktok: ChannelInsights.fromJson(json['tiktok']),
    chart: [
      for (final e in json['chart'] as List<dynamic>? ?? const [])
        if (e is JsonMap) SalesPoint.fromJson(e),
    ],
  );
}

/// Một sàn trong [SalesInsights] (`ChannelSalesInsights`).
class ChannelInsights {
  const ChannelInsights({
    required this.connected,
    this.shopName,
    this.sales,
    this.orders,
    this.aov,
    this.refunds,
    this.cancelRate,
    this.trendPct,
    this.deductions,
    this.products = const [],
  });

  /// BE: có kết nối `status = 'connected'` trong `marketplace_connections`.
  final bool connected;
  final String? shopName;
  final double? sales;

  /// Đơn tính doanh thu (bỏ `pending`, `cancelled`).
  final int? orders;
  final double? aov;
  final double? refunds;

  /// Phần trăm (12.5 = 12,5%), không phải tỉ lệ 0..1.
  final double? cancelRate;

  /// % so với kỳ trước. BE trả `null` khi kỳ trước không có doanh thu.
  final double? trendPct;
  final Deductions? deductions;

  /// BE trả tối đa 10, sắp theo doanh thu giảm dần.
  final List<TopProduct> products;

  /// Có số liệu để hiện (kể cả khi đã ngắt kết nối nhưng còn đơn trong kỳ).
  bool get hasData => (orders ?? 0) > 0 || (sales ?? 0) > 0;

  factory ChannelInsights.fromJson(Object? raw) {
    final json = raw is JsonMap ? raw : const <String, dynamic>{};
    return ChannelInsights(
      connected: json['connected'] == true,
      shopName: Json.asString(json['shopName']),
      sales: Json.asDouble(json['sales']),
      orders: Json.asInt(json['orders']),
      aov: Json.asDouble(json['aov']),
      refunds: Json.asDouble(json['refunds']),
      cancelRate: Json.asDouble(json['cancelRate']),
      trendPct: Json.asDouble(json['trendPct']),
      deductions: json['deductions'] is JsonMap
          ? Deductions.fromJson(json['deductions'] as JsonMap)
          : null,
      products: [
        for (final e in json['products'] as List<dynamic>? ?? const [])
          if (e is JsonMap) TopProduct.fromJson(e),
      ],
    );
  }
}

/// Khoản trừ của một sàn (`DeductionsBreakdown`). Chưa có ảnh chụp tài chính
/// từ sàn thì BE để `null` các phí và `estimated = true`.
class Deductions {
  const Deductions({
    this.platformFees,
    this.sellerShippingCost,
    this.buyerRefunds,
    this.reverseShippingFee,
    this.otherAdjustments,
    this.totalDeductions,
    this.receivedEstimate,
    this.estimated = false,
  });

  final double? platformFees;
  final double? sellerShippingCost;
  final double? buyerRefunds;
  final double? reverseShippingFee;
  final double? otherAdjustments;
  final double? totalDeductions;

  /// Số tiền dự kiến nhận = doanh thu − tổng khoản trừ (BE không cho âm).
  final double? receivedEstimate;

  /// `true`: có phí ước tính (hoặc chưa có dữ liệu phí) → ghi "ước tính".
  final bool estimated;

  factory Deductions.fromJson(JsonMap json) => Deductions(
    platformFees: Json.asDouble(json['platformFees']),
    sellerShippingCost: Json.asDouble(json['sellerShippingCost']),
    buyerRefunds: Json.asDouble(json['buyerRefunds']),
    reverseShippingFee: Json.asDouble(json['reverseShippingFee']),
    otherAdjustments: Json.asDouble(json['otherAdjustments']),
    totalDeductions: Json.asDouble(json['totalDeductions']),
    receivedEstimate: Json.asDouble(json['receivedEstimate']),
    estimated: json['estimated'] == true,
  );
}

/// Sản phẩm bán chạy (`TopProductItem`). [mapped] `false`: dòng đơn chưa
/// đối chiếu được với SKU trong SmartOmni ([skuId] `null`).
class TopProduct {
  const TopProduct({
    this.skuId,
    this.sku,
    this.name,
    required this.units,
    this.sales,
    required this.mapped,
  });

  final int? skuId;
  final String? sku;
  final String? name;
  final int units;
  final double? sales;
  final bool mapped;

  factory TopProduct.fromJson(JsonMap json) => TopProduct(
    skuId: Json.asInt(json['skuId']),
    sku: Json.asString(json['sku']),
    name: Json.asString(json['name']),
    units: Json.asInt(json['units']) ?? 0,
    sales: Json.asDouble(json['sales']),
    mapped: json['mapped'] == true,
  );
}

/// Một điểm biểu đồ (`TrendPoint`).
class SalesPoint {
  const SalesPoint({required this.label, this.shopeeSales, this.tiktokSales});

  final String label;
  final double? shopeeSales;
  final double? tiktokSales;

  double? sales(Platform p) => switch (p) {
    Platform.shopee => shopeeSales,
    Platform.tiktokShop => tiktokSales,
  };

  factory SalesPoint.fromJson(JsonMap json) => SalesPoint(
    label: Json.asString(json['label']) ?? '',
    shopeeSales: Json.asDouble(json['shopeeSales']),
    tiktokSales: Json.asDouble(json['tiktokSales']),
  );
}

/// Top [limit] sản phẩm của cả hai sàn, theo doanh thu giảm dần.
///
/// Cùng SKU ([TopProduct.skuId]) ở hai sàn thì cộng lại; dòng chưa liên kết
/// gộp theo mã + tên. Doanh thu `null` cộng như "không biết": cả nhóm đều
/// `null` thì giữ `null` và xếp cuối.
List<TopProduct> topProducts(SalesInsights insights, {int limit = 5}) {
  final list = _mergeProducts(insights)
    ..sort((a, b) {
      final sa = a.sales;
      final sb = b.sales;
      if (sa == null || sb == null) {
        if (sa == sb) return b.units.compareTo(a.units);
        return sa == null ? 1 : -1;
      }
      final bySales = sb.compareTo(sa);
      return bySales != 0 ? bySales : b.units.compareTo(a.units);
    });
  return list.take(limit).toList();
}

/// Top [limit] theo **số lượng** đã bán (bản Manager, không có số tiền):
/// gộp hai sàn như [topProducts], nhiều trước, cùng số theo tên.
List<TopProduct> topProductsByUnits(SalesInsights insights, {int limit = 5}) {
  final list = _mergeProducts(insights)
    ..sort((a, b) {
      final byUnits = b.units.compareTo(a.units);
      if (byUnits != 0) return byUnits;
      return (a.name ?? a.sku ?? '').toLowerCase().compareTo(
        (b.name ?? b.sku ?? '').toLowerCase(),
      );
    });
  return list.take(limit).toList();
}

List<TopProduct> _mergeProducts(SalesInsights insights) {
  final merged = <String, TopProduct>{};
  for (final p in [...insights.shopee.products, ...insights.tiktok.products]) {
    final key = p.mapped && p.skuId != null
        ? 'sku:${p.skuId}'
        : 'raw:${p.sku}|${p.name}';
    final prev = merged[key];
    merged[key] = prev == null
        ? p
        : TopProduct(
            skuId: prev.skuId,
            sku: prev.sku ?? p.sku,
            name: prev.name ?? p.name,
            units: prev.units + p.units,
            sales: prev.sales == null && p.sales == null
                ? null
                : (prev.sales ?? 0) + (p.sales ?? 0),
            mapped: prev.mapped,
          );
  }
  return merged.values.toList();
}

/// Giờ Việt Nam (Asia/Ho_Chi_Minh) luôn là UTC+7, không đổi giờ mùa hè.
const _vnOffset = Duration(hours: 7);

/// Từ 00:00 hôm nay (giờ Việt Nam) tới [now], dạng UTC để gửi BE làm
/// `Instant`. BE đòi `to` sau `from`: đúng 00:00 thì lùi `from` 1 giây không
/// được, nên đẩy `to` thêm 1 giây.
({DateTime from, DateTime to}) todayRangeVn(DateTime now) {
  final utc = now.toUtc();
  final vn = utc.add(_vnOffset);
  final from = DateTime.utc(vn.year, vn.month, vn.day).subtract(_vnOffset);
  final to = utc.isAfter(from) ? utc : from.add(const Duration(seconds: 1));
  return (from: from, to: to);
}

abstract class SalesInsightsRepository {
  /// `GET /api/v1/ai/insights/sales?periodDays=` (TENANT_ADMIN, MANAGER).
  Future<SalesInsights> fetch(InsightsPeriod period);

  /// `GET /api/v1/ai/insights/sales?from=&to=` (Instant UTC). Dùng cho ô
  /// "Doanh thu hôm nay" ([todayRangeVn]).
  Future<SalesInsights> fetchRange(DateTime from, DateTime to);
}

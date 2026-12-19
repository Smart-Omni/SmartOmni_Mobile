import '../../../core/network/api_response.dart';
import 'forecast_quality.dart';

export 'forecast_quality.dart';

/// Dự báo nhu cầu theo ngày cho 1 SKU (entity `demand_forecasts`).
class DemandForecast {
  const DemandForecast({
    required this.forecastDate,
    required this.predictedQuantity,
    this.recommendedReorderQty,
    this.modelVersionId,
    this.sourceKnown = false,
  });

  final DateTime forecastDate;
  final int predictedQuantity;
  final int? recommendedReorderQty;

  /// Phiên bản mô hình ML tạo dòng này; `null` là dự báo theo tốc độ bán.
  final int? modelVersionId;

  /// BE có trả trường `modelVersionId` (kể cả `null`): biết được nguồn.
  final bool sourceKnown;

  /// Entity `DemandForecast` của BE (camelCase, `forecastDate` dạng
  /// "2026-11-12"). Không đọc được ngày thì trả `null` (bỏ dòng đó).
  static DemandForecast? tryFromJson(JsonMap json) {
    final date = Json.asDate(json['forecastDate']);
    if (date == null) return null;
    return DemandForecast(
      forecastDate: date,
      predictedQuantity: Json.asInt(json['predictedQuantity']) ?? 0,
      recommendedReorderQty: Json.asInt(json['recommendedReorderQty']),
      modelVersionId: Json.asInt(json['modelVersionId']),
      sourceKnown: json.containsKey('modelVersionId'),
    );
  }
}

abstract class AiRepository {
  /// GET /api/v1/ai/forecast/{skuId}. BE trả mọi dòng của SKU, không sắp xếp
  /// (có thể gồm ngày đã qua): lọc bằng [upcomingForecast].
  Future<List<DemandForecast>> forecastForSku(int skuId);

  /// GET /api/v1/ai/forecast/summary: chất lượng mô hình đang dùng.
  Future<ForecastSummary> forecastSummary();

  /// POST /api/v1/ai/forecast/run: huấn luyện lại. Gateway cắt thì ném
  /// [ForecastStillTraining].
  Future<ForecastRunResult> runForecast();
}

/// Nguồn của dự báo một SKU: `null` khi BE không cho biết.
({bool ml, int? versionId})? forecastSource(Iterable<DemandForecast> days) {
  final known = days.where((d) => d.sourceKnown);
  if (known.isEmpty) return null;
  final id = known.map((d) => d.modelVersionId).nonNulls.firstOrNull;
  return (ml: id != null, versionId: id);
}

/// Số ngày M-51 hiển thị.
const forecastDays = 7;

/// Dự báo từ [today] trở đi, sắp xếp theo ngày, tối đa [forecastDays] ngày.
List<DemandForecast> upcomingForecast(
  Iterable<DemandForecast> days,
  DateTime today,
) {
  final start = DateTime(today.year, today.month, today.day);
  return ([...days.where((d) => !d.forecastDate.isBefore(start))]
        ..sort((a, b) => a.forecastDate.compareTo(b.forecastDate)))
      .take(forecastDays)
      .toList();
}

/// Tổng hợp cho thẻ số liệu M-51.
///
/// [reorder]: số lớn nhất của `recommendedReorderQty` trong các ngày (0 nếu
/// không ngày nào gợi ý). TODO(api): hỏi BE số này là theo từng ngày hay đã
/// lũy kế; nếu theo từng ngày thì phải cộng thay vì lấy lớn nhất.
({int predicted, int reorder}) summarizeForecast(
  Iterable<DemandForecast> days,
) {
  var predicted = 0;
  var reorder = 0;
  for (final d in days) {
    predicted += d.predictedQuantity;
    final r = d.recommendedReorderQty ?? 0;
    if (r > reorder) reorder = r;
  }
  return (predicted: predicted, reorder: reorder);
}

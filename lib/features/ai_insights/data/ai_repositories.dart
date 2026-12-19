import 'package:dio/dio.dart';

import '../../../core/mock/mock_data.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../domain/demand_forecast.dart';

/// `GET /api/v1/ai/forecast/{skuId}?from=yyyy-MM-dd&days=`: BE `3eb89ec` lọc
/// theo khoảng ngày và sắp xếp tăng dần; app vẫn lọc / sắp lại bằng
/// [upcomingForecast] cho chắc.
class AiRemoteRepository implements AiRepository {
  AiRemoteRepository(this._dio, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final Dio _dio;
  final DateTime Function() _clock;

  /// Số ngày xin BE (M-51 chỉ hiện [forecastDays] ngày đầu).
  static const requestDays = 14;

  @override
  Future<List<DemandForecast>> forecastForSku(int skuId) async {
    final today = _clock();
    final from =
        '${today.year.toString().padLeft(4, '0')}-'
        '${today.month.toString().padLeft(2, '0')}-'
        '${today.day.toString().padLeft(2, '0')}';
    try {
      final res = await _dio.get<Object?>(
        ApiPaths.forecast(skuId),
        queryParameters: {'from': from, 'days': requestDays},
      );
      return unwrapResponse<List<DemandForecast>>(
        res.data,
        (data) => [
          for (final e in (data as List<dynamic>? ?? const []))
            ?DemandForecast.tryFromJson(e as JsonMap),
        ],
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Huấn luyện chạy xong mới trả. Nginx cắt ở 60s: chờ dư để nhận 504.
  static const runTimeout = Duration(seconds: 70);

  @override
  Future<ForecastSummary> forecastSummary() async {
    try {
      final res = await _dio.get<Object?>(ApiPaths.forecastSummary);
      return unwrapResponse(
        res.data,
        (d) => d is JsonMap
            ? ForecastSummary.fromJson(d)
            : const ForecastSummary(),
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<ForecastRunResult> runForecast() async {
    try {
      final res = await _dio.post<Object?>(
        ApiPaths.forecastRun,
        options: Options(receiveTimeout: runTimeout),
      );
      final body = res.data;
      final message = body is JsonMap ? body['message']?.toString() : null;
      return unwrapResponse(res.data, (d) {
        final j = d is JsonMap ? d : const <String, Object?>{};
        return ForecastRunResult(
          // BE: `null` cũng coi là đã bật (như message của controller).
          activated: j['activated'] != false,
          message: (message?.trim().isEmpty ?? true) ? null : message!.trim(),
          versionNumber: j['versionNumber']?.toString(),
          rollbackReason: j['rollbackReason']?.toString(),
        );
      });
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (e.type == DioExceptionType.receiveTimeout ||
          status == 502 ||
          status == 504) {
        throw const ForecastStillTraining();
      }
      throw ApiException.fromDio(e);
    }
  }
}

class AiMockRepository implements AiRepository {
  AiMockRepository({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  @override
  Future<List<DemandForecast>> forecastForSku(int skuId) async {
    await MockDelay.short();
    final stock = MockData.inventory[skuId]?.$1 ?? 10;
    return [
      for (var d = 1; d <= 7; d++)
        DemandForecast(
          forecastDate: _clock().add(Duration(days: d)),
          predictedQuantity: 2 + (skuId + d) % 5,
          recommendedReorderQty: stock < 10 && d == 1 ? 30 : null,
          modelVersionId: 3,
          sourceKnown: true,
        ),
    ];
  }

  int _runs = 0;

  @override
  Future<ForecastSummary> forecastSummary() async {
    await MockDelay.short();
    final today = _clock();
    final day = DateTime(today.year, today.month, today.day);
    return ForecastSummary(
      hasActiveModel: true,
      staleThresholdDays: 14,
      modelVersionId: 3,
      versionNumber: 'v${3 + _runs}',
      algorithm: 'LightGBM',
      status: 'ACTIVE',
      trainedAt: today.subtract(const Duration(days: 2)),
      rmse: 1.84,
      mae: 1.21,
      wape: 18.6,
      accuracyPct: 81.4,
      baselineRmse: 2.37,
      baselineMae: 1.65,
      baselineWape: 25.2,
      rmseImprovementPct: 22.4,
      trainingRows: 5320,
      skuCount: 38,
      historyDays: 140,
      featureImportance: const [
        ('lag_7', 0.31),
        ('rolling_mean_14', 0.24),
        ('day_of_week', 0.17),
      ],
      backtest: [
        for (final (i, (actual, predicted)) in const [
          (9.0, 10.0),
          (12.0, 11.0),
          (14.0, 13.0),
          (11.0, 12.0),
          (8.0, 9.0),
          (10.0, 10.0),
          (15.0, 14.0),
          (17.0, 15.0),
          (13.0, 14.0),
          (10.0, 11.0),
          (9.0, 10.0),
          (12.0, 12.0),
          (16.0, 15.0),
          (18.0, 16.0),
        ].indexed)
          BacktestPoint(
            date: day.subtract(Duration(days: 14 - i)),
            actual: actual,
            predicted: predicted,
            baseline: 12,
          ),
      ],
      latestAttempt: ForecastAttempt(
        versionNumber: 'v${3 + _runs}',
        status: 'ACTIVE',
        trainedAt: today.subtract(const Duration(days: 2)),
      ),
    );
  }

  @override
  Future<ForecastRunResult> runForecast() async {
    await MockDelay.short();
    _runs++;
    return ForecastRunResult(
      activated: true,
      message: 'Đã huấn luyện và kích hoạt mô hình dự báo nhu cầu.',
      versionNumber: 'v${3 + _runs}',
    );
  }
}

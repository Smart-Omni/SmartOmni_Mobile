import '../../../core/network/api_response.dart';

/// Một điểm backtest: ngày, bán thực tế, mô hình dự báo, mô hình cơ sở.
class BacktestPoint {
  const BacktestPoint({
    required this.date,
    this.actual,
    this.predicted,
    this.baseline,
  });

  final DateTime date;
  final double? actual;
  final double? predicted;
  final double? baseline;
}

/// Lần huấn luyện gần nhất (có thể đã bị rollback).
class ForecastAttempt {
  const ForecastAttempt({
    this.versionNumber,
    this.status,
    this.rollbackReason,
    this.trainedAt,
  });

  final String? versionNumber;

  /// `TRAINING`, `ACTIVE`, `ROLLED_BACK`.
  final String? status;

  /// `WORSE_THAN_BASELINE`, `WORSE_THAN_ACTIVE`, `MISSING_RMSE`… (mã BE).
  final String? rollbackReason;
  final DateTime? trainedAt;

  bool get rolledBack =>
      (status?.toUpperCase().contains('ROLL') ?? false) ||
      (status == null && rollbackReason != null);
}

/// `GET /api/v1/ai/forecast/summary` (`ForecastSummaryResponse`).
/// Thiếu trường nào thì `null` / rỗng, không lỗi.
class ForecastSummary {
  const ForecastSummary({
    this.hasActiveModel = false,
    this.stale = false,
    this.staleThresholdDays,
    this.modelVersionId,
    this.versionNumber,
    this.algorithm,
    this.status,
    this.trainedAt,
    this.rmse,
    this.mae,
    this.wape,
    this.accuracyPct,
    this.baselineRmse,
    this.baselineMae,
    this.baselineWape,
    this.rmseImprovementPct,
    this.trainingRows,
    this.skuCount,
    this.historyDays,
    this.featureImportance = const [],
    this.backtest = const [],
    this.latestAttempt,
  });

  final bool hasActiveModel;

  /// Mô hình đang dùng đã quá [staleThresholdDays] ngày chưa huấn luyện lại.
  final bool stale;
  final int? staleThresholdDays;
  final int? modelVersionId;
  final String? versionNumber;
  final String? algorithm;
  final String? status;
  final DateTime? trainedAt;
  final double? rmse;
  final double? mae;

  /// WAPE (%), càng thấp càng tốt. `accuracyPct = 100 − wape`.
  final double? wape;
  final double? accuracyPct;
  final double? baselineRmse;
  final double? baselineMae;
  final double? baselineWape;

  /// RMSE tốt hơn mô hình cơ sở bao nhiêu % (âm là kém hơn).
  final double? rmseImprovementPct;
  final int? trainingRows;
  final int? skuCount;
  final int? historyDays;
  final List<(String, double)> featureImportance;
  final List<BacktestPoint> backtest;
  final ForecastAttempt? latestAttempt;

  /// Mô hình giảm sai số (WAPE) bao nhiêu % so với mô hình cơ sở:
  /// `(baselineWape − wape) / baselineWape × 100`, làm tròn 1 số lẻ (âm là
  /// kém hơn). `null` khi thiếu số liệu hoặc `baselineWape <= 0`.
  double? get wapeReductionPct => switch ((wape, baselineWape)) {
    (final w?, final b?) when b > 0 => ((b - w) / b * 1000).round() / 10,
    _ => null,
  };

  /// WAPE trên 100%: dữ liệu bán còn thưa, % sai số dễ cao.
  bool get sparseSales => (wape ?? 0) > 100;

  /// Lần huấn luyện gần nhất bị rollback (giữ mô hình cũ).
  bool get lastAttemptRolledBack => latestAttempt?.rolledBack ?? false;

  static ForecastSummary fromJson(JsonMap j) {
    final attempt = j['latestAttempt'];
    return ForecastSummary(
      hasActiveModel: j['hasActiveModel'] == true,
      stale: j['stale'] == true,
      staleThresholdDays: Json.asInt(j['staleThresholdDays']),
      modelVersionId: Json.asInt(j['modelVersionId']),
      versionNumber: _text(j['versionNumber']),
      algorithm: _text(j['algorithm']),
      status: _text(j['status']),
      trainedAt: Json.asDate(j['trainedAt']),
      rmse: Json.asDouble(j['rmse']),
      mae: Json.asDouble(j['mae']),
      wape: Json.asDouble(j['wape']),
      accuracyPct: Json.asDouble(j['accuracyPct']),
      baselineRmse: Json.asDouble(j['baselineRmse']),
      baselineMae: Json.asDouble(j['baselineMae']),
      baselineWape: Json.asDouble(j['baselineWape']),
      rmseImprovementPct: Json.asDouble(j['rmseImprovementPct']),
      trainingRows: Json.asInt(j['trainingRows']),
      skuCount: Json.asInt(j['skuCount']),
      historyDays: Json.asInt(j['historyDays']),
      featureImportance: [
        for (final f in _maps(j['featureImportance']))
          if ((_text(f['feature']), Json.asDouble(f['importance'])) case (
            final name?,
            final v?,
          ))
            (name, v),
      ],
      backtest: [
        for (final p in _maps(j['backtestSeries']))
          if (Json.asDate(p['date']) case final date?)
            BacktestPoint(
              date: date,
              actual: Json.asDouble(p['actual']),
              predicted: Json.asDouble(p['predicted']),
              baseline: Json.asDouble(p['baseline']),
            ),
      ]..sort((a, b) => a.date.compareTo(b.date)),
      latestAttempt: attempt is JsonMap
          ? ForecastAttempt(
              versionNumber: _text(attempt['versionNumber']),
              status: _text(attempt['status']),
              rollbackReason: _text(attempt['rollbackReason']),
              trainedAt: Json.asDate(attempt['trainedAt']),
            )
          : null,
    );
  }
}

/// Kết quả `POST /api/v1/ai/forecast/run`.
class ForecastRunResult {
  const ForecastRunResult({
    required this.activated,
    this.versionNumber,
    this.rollbackReason,
  });

  /// `true`: mô hình mới đã bật; `false`: đã rollback, giữ mô hình cũ.
  final bool activated;

  final String? versionNumber;
  final String? rollbackReason;
}

/// Gateway cắt (502/504/hết giờ chờ) trong khi BE vẫn huấn luyện.
class ForecastStillTraining implements Exception {
  const ForecastStillTraining();
}

String? _text(Object? v) => switch (v?.toString().trim()) {
  final s? when s.isNotEmpty => s,
  _ => null,
};

List<JsonMap> _maps(Object? v) => [
  if (v case final List<Object?> l) ...l.whereType<JsonMap>(),
];

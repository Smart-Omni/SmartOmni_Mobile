import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../l10n/l10n.dart';
import '../domain/demand_forecast.dart';
import 'ai_screens.dart';

/// Chất lượng mô hình đang dùng (Tenant Admin, Manager).
final forecastSummaryProvider = FutureProvider.autoDispose<ForecastSummary>(
  (ref) => ref.watch(aiRepositoryProvider).forecastSummary(),
);

/// Lý do rollback BE trả là mã: đổi sang chữ, mã lạ thì hiện nguyên.
String rollbackReasonLabel(AppLocalizations l10n, String? code) =>
    switch (code?.toUpperCase()) {
      null => '—',
      'WORSE_THAN_BASELINE' => l10n.fqReasonWorseThanBaseline,
      'WORSE_THAN_ACTIVE' => l10n.fqReasonWorseThanActive,
      'MISSING_RMSE' => l10n.fqReasonMissingRmse,
      'SUPERSEDED_BY_NEWER_MODEL' => l10n.fqReasonSuperseded,
      _ => code!,
    };

/// Thẻ "Chất lượng mô hình dự báo" đầu M-51: % giảm sai số so với mô hình
/// cơ sở, WAPE (kèm chú thích khi WAPE > 100%), % cải thiện RMSE, ngày huấn luyện / số SKU / số ngày lịch
/// sử, tag "Cũ", dòng rollback, biểu đồ backtest; nút "Huấn luyện lại".
class ForecastQualityCard extends ConsumerStatefulWidget {
  const ForecastQualityCard({super.key, this.onRetrained});

  /// Sau khi huấn luyện lại xong (để tải lại dự báo SKU).
  final VoidCallback? onRetrained;

  @override
  ConsumerState<ForecastQualityCard> createState() =>
      _ForecastQualityCardState();
}

class _ForecastQualityCardState extends ConsumerState<ForecastQualityCard> {
  bool _running = false;

  Future<void> _retrain() async {
    final l10n = context.l10n;
    final ok = await showSoBottomSheet<bool>(
      context: context,
      builder: (sheet) => SoBottomSheet(
        title: l10n.fqRetrainTitle,
        secondary: SoButton.secondary(
          label: l10n.cancel,
          onPressed: () => Navigator.pop(sheet, false),
        ),
        primary: SoButton(
          key: const Key('fq_retrain_confirm'),
          label: l10n.fqRetrain,
          onPressed: () => Navigator.pop(sheet, true),
        ),
        child: Text(l10n.fqRetrainMessage, style: context.textTheme.bodyMedium),
      ),
    );
    if (!(ok ?? false) || !mounted) return;
    setState(() => _running = true);
    String message;
    try {
      final r = await ref.read(aiRepositoryProvider).runForecast();
      // Chữ của app theo `activated`, không dùng `message` của BE.
      message = switch (r) {
        ForecastRunResult(activated: true) => l10n.fqRetrainActivated,
        ForecastRunResult(:final rollbackReason?) =>
          l10n.fqRetrainRolledBackReason(
            rollbackReasonLabel(l10n, rollbackReason),
          ),
        _ => l10n.fqRetrainRolledBack,
      };
      ref.invalidate(forecastSummaryProvider);
      widget.onRetrained?.call();
    } on ForecastStillTraining {
      message = l10n.fqStillTraining;
    } on ApiException catch (e) {
      message = e.message;
    } catch (_) {
      message = l10n.errRequestFailed;
    }
    if (!mounted) return;
    setState(() => _running = false);
    showSoToast(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(forecastSummaryProvider);
    // Gói không có tính năng: M-51 đã báo "chỉ có ở gói Pro".
    if (async.error case ApiException(code: featureNotAvailableCode)) {
      return const SizedBox.shrink();
    }
    final c = context.soColors;
    final l10n = context.l10n;
    final Widget body = switch (async) {
      AsyncValue(:final value?) when !async.isLoading => _Body(summary: value),
      AsyncError(:final error) => Row(
        children: [
          Expanded(
            child: Text(
              error is ApiException ? error.message : l10n.fqLoadFailed,
              key: const Key('fq_error'),
              style: context.textTheme.bodySmall?.copyWith(color: c.ink2),
            ),
          ),
          SoButton.ghost(
            label: l10n.retry,
            size: SoButtonSize.small,
            onPressed: () => ref.invalidate(forecastSummaryProvider),
          ),
        ],
      ),
      _ => const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SoSkeleton(width: 200, height: 20),
          SizedBox(height: SoSpace.s8),
          SoSkeleton(height: 48),
        ],
      ),
    };
    final stale = async.value?.stale ?? false;
    return Container(
      key: const Key('forecast_quality'),
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(l10n.fqTitle, style: context.textTheme.titleMedium),
              ),
              if (stale)
                SoStatusTag(
                  key: const Key('fq_stale'),
                  label: l10n.fqStale,
                  status: SoStatus.warning,
                ),
            ],
          ),
          const SizedBox(height: SoSpace.s12),
          body,
          if (async.hasValue) ...[
            const SizedBox(height: SoSpace.s12),
            Align(
              alignment: Alignment.centerLeft,
              child: SoButton.secondary(
                key: const Key('fq_retrain'),
                label: l10n.fqRetrain,
                icon: LucideIcons.refreshCw,
                size: SoButtonSize.small,
                loading: _running,
                onPressed: _running ? null : _retrain,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.summary});

  final ForecastSummary summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final l10n = context.l10n;
    final c = context.soColors;
    final small = context.textTheme.bodySmall?.copyWith(color: c.ink2);
    final rollback = s.lastAttemptRolledBack
        ? Padding(
            padding: const EdgeInsets.only(top: SoSpace.s8),
            child: Text(
              l10n.fqRolledBack(
                rollbackReasonLabel(l10n, s.latestAttempt?.rollbackReason),
              ),
              key: const Key('fq_rollback'),
              style: context.textTheme.bodySmall?.copyWith(color: c.warning),
            ),
          )
        : null;
    if (!s.hasActiveModel) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.fqNoModel,
            key: const Key('fq_no_model'),
            style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
          ),
          ?rollback,
        ],
      );
    }
    Widget metric(String key, String label, String value, String? note) =>
        Expanded(
          child: Column(
            key: Key('fq_$key'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: small),
              const SizedBox(height: SoSpace.s4),
              Text(value, style: context.soText.metricSm),
              if (note != null) Text(note, style: small),
            ],
          ),
        );
    final info = [
      if (s.trainedAt != null) l10n.fqTrainedAt(Formatters.date(s.trainedAt)),
      if (s.skuCount != null) l10n.fqSkus(s.skuCount!),
      if (s.historyDays != null) l10n.fqHistoryDays(s.historyDays!),
    ];
    final model = [?s.versionNumber, ?s.algorithm].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            metric(
              'reduction',
              l10n.fqWapeReduction,
              Formatters.percentValue(s.wapeReductionPct),
              null,
            ),
            const SizedBox(width: SoSpace.s12),
            metric(
              'wape',
              l10n.fqWape,
              Formatters.percentValue(s.wape),
              s.baselineWape == null
                  ? null
                  : l10n.fqBaseline(Formatters.percentValue(s.baselineWape)),
            ),
            const SizedBox(width: SoSpace.s12),
            metric(
              'rmse',
              l10n.fqRmseImprovement,
              Formatters.percentValue(s.rmseImprovementPct, signed: true),
              null,
            ),
          ],
        ),
        if (s.sparseSales) ...[
          const SizedBox(height: SoSpace.s8),
          Text(
            l10n.fqSparseNote,
            key: const Key('fq_sparse_note'),
            style: context.textTheme.bodySmall?.copyWith(color: c.muted),
          ),
        ],
        if (info.isNotEmpty || model.isNotEmpty) ...[
          const SizedBox(height: SoSpace.s8),
          Text(
            [model, ...info].where((t) => t.isNotEmpty).join(' · '),
            key: const Key('fq_info'),
            style: small,
          ),
        ],
        if (s.stale && s.staleThresholdDays != null)
          Text(l10n.fqStaleNote(s.staleThresholdDays!), style: small),
        ?rollback,
        if (s.backtest.length >= 2) ...[
          const SizedBox(height: SoSpace.s12),
          _BacktestChart(points: s.backtest),
          const SizedBox(height: SoSpace.s4),
          Row(
            children: [
              _Legend(color: c.muted, label: l10n.fqActual),
              const SizedBox(width: SoSpace.s16),
              _Legend(color: c.brand, label: l10n.fqPredicted),
            ],
          ),
        ],
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 12, height: 2, color: color),
      const SizedBox(width: SoSpace.s4),
      Text(label, style: context.textTheme.bodySmall),
    ],
  );
}

/// Biểu đồ đường nhỏ: bán thực tế và dự báo theo ngày backtest.
class _BacktestChart extends StatelessWidget {
  const _BacktestChart({required this.points});

  final List<BacktestPoint> points;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Semantics(
      label: context.l10n.fqChartLabel(points.length),
      child: SizedBox(
        key: const Key('fq_chart'),
        height: 72,
        width: double.infinity,
        child: CustomPaint(
          painter: _LinePainter(
            series: [
              ([for (final p in points) p.actual], c.muted),
              ([for (final p in points) p.predicted], c.brand),
            ],
            grid: c.fillStrong,
          ),
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({required this.series, required this.grid});

  final List<(List<double?>, Color)> series;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    final values = [for (final (s, _) in series) ...s.nonNulls];
    if (values.isEmpty) return;
    var lo = values.reduce((a, b) => a < b ? a : b);
    var hi = values.reduce((a, b) => a > b ? a : b);
    if (hi - lo < 1e-9) {
      lo -= 1;
      hi += 1;
    }
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()
        ..color = grid
        ..strokeWidth = 1,
    );
    for (final (s, color) in series) {
      if (s.length < 2) continue;
      final dx = size.width / (s.length - 1);
      final path = Path();
      var started = false;
      for (final (i, v) in s.indexed) {
        if (v == null) {
          started = false;
          continue;
        }
        final p = Offset(
          i * dx,
          size.height - 2 - (v - lo) / (hi - lo) * (size.height - 4),
        );
        started ? path.lineTo(p.dx, p.dy) : path.moveTo(p.dx, p.dy);
        started = true;
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.series != series || old.grid != grid;
}

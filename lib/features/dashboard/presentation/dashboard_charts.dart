import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/utils/formatters.dart';
import '../domain/sales_insights.dart';
import '../../../l10n/l10n.dart';

/// Thẻ đặc (SoShape.card), dùng cho các thẻ số liệu của M-10.
class DashboardCard extends StatelessWidget {
  const DashboardCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Container(
      padding: const EdgeInsets.all(SoSpace.s16),
      decoration: SoShape.card(c),
      child: child,
    );
  }
}

/// Doanh thu theo ngày, 2 đường: Shopee (brand, liền) và TikTok Shop (ink2,
/// nét đứt). Màu sàn chỉ ở chấm 8px của [SoChannelTag] trong chú thích
/// (DESIGN.md mục 2); hai đường phân biệt bằng màu brand/ink2 và kiểu nét.
///
/// Điểm có doanh thu `null` thì đường bị ngắt tại đó (không vẽ như 0).
class SalesLineChart extends StatelessWidget {
  const SalesLineChart({super.key, required this.points});

  final List<SalesPoint> points;

  static const _height = 132.0;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final values = [
      for (final p in points) ...[?p.shopeeSales, ?p.tiktokSales],
    ];
    final max = values.fold<double>(0, math.max);
    final labelStyle = context.textTheme.bodySmall?.copyWith(color: c.ink2);
    // Nhãn dài ("01/11–05/11") thì chỉ ghi điểm đầu và cuối.
    final showAll =
        points.length <= 7 && points.every((p) => p.label.length <= 3);
    final description = [
      for (final p in points)
        '${p.label}: Shopee ${Formatters.vnd(p.shopeeSales)}, '
            'TikTok Shop ${Formatters.vnd(p.tiktokSales)}',
    ].join('; ');

    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: SoSpace.s16,
            runSpacing: SoSpace.s4,
            children: [
              for (final p in Platform.values)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CustomPaint(
                      size: const Size(20, 8),
                      painter: _LegendPainter(
                        color: _lineColor(c, p),
                        dashed: p == Platform.tiktokShop,
                      ),
                    ),
                    const SizedBox(width: SoSpace.s4),
                    SoChannelTag(platform: p),
                  ],
                ),
            ],
          ),
          const SizedBox(height: SoSpace.s12),
          if (points.isEmpty || max <= 0)
            SizedBox(
              height: _height,
              child: Center(
                child: Text(
                  context.l10n.dashNoRevenue,
                  key: const Key('sales_chart_empty'),
                  style: labelStyle,
                ),
              ),
            )
          else ...[
            Text(Formatters.compactVnd(max), style: labelStyle),
            const SizedBox(height: SoSpace.s4),
            Semantics(
              label: context.l10n.dashChartSemantics(description),
              excludeSemantics: true,
              child: CustomPaint(
                key: const Key('sales_chart'),
                size: const Size(double.infinity, _height),
                painter: _LinePainter(
                  points: points,
                  max: max,
                  grid: c.fillStrong,
                  colors: {
                    for (final p in Platform.values) p: _lineColor(c, p),
                  },
                ),
              ),
            ),
            const SizedBox(height: SoSpace.s8),
            if (showAll)
              Row(
                children: [
                  for (final p in points)
                    Expanded(
                      child: Text(
                        p.label,
                        textAlign: TextAlign.center,
                        style: labelStyle,
                      ),
                    ),
                ],
              )
            else
              Row(
                children: [
                  Text(points.first.label, style: labelStyle),
                  const Spacer(),
                  Text(points.last.label, style: labelStyle),
                ],
              ),
          ],
        ],
      ),
    );
  }

  static Color _lineColor(SoColors c, Platform p) => switch (p) {
    Platform.shopee => c.brand,
    Platform.tiktokShop => c.ink2,
  };
}

Path _dashed(Path source, {double dash = 5, double gap = 4}) {
  final out = Path();
  for (final PathMetric m in source.computeMetrics()) {
    var d = 0.0;
    while (d < m.length) {
      out.addPath(m.extractPath(d, math.min(d + dash, m.length)), Offset.zero);
      d += dash + gap;
    }
  }
  return out;
}

class _LegendPainter extends CustomPainter {
  _LegendPainter({required this.color, required this.dashed});

  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final path = Path()
      ..moveTo(0, y)
      ..lineTo(size.width, y);
    canvas.drawPath(
      dashed ? _dashed(path, dash: 4, gap: 3) : path,
      Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_LegendPainter old) =>
      old.color != color || old.dashed != dashed;
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.points,
    required this.max,
    required this.grid,
    required this.colors,
  });

  final List<SalesPoint> points;
  final double max;
  final Color grid;
  final Map<Platform, Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final f in [0.0, 0.5, 1.0]) {
      final y = size.height * f;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    // Mỗi điểm nằm giữa cột của nó, khớp với hàng nhãn bên dưới.
    final step = size.width / points.length;
    Offset at(int i, double v) => Offset(
      step * (i + 0.5),
      size.height - (v / max) * (size.height - 4) - 2,
    );

    for (final p in Platform.values) {
      final color = colors[p]!;
      final path = Path();
      var drawing = false;
      for (var i = 0; i < points.length; i++) {
        final v = points[i].sales(p);
        if (v == null) {
          drawing = false;
          continue;
        }
        final o = at(i, v);
        drawing ? path.lineTo(o.dx, o.dy) : path.moveTo(o.dx, o.dy);
        drawing = true;
        canvas.drawCircle(o, 2.5, Paint()..color = color);
      }
      canvas.drawPath(
        p == Platform.tiktokShop ? _dashed(path) : path,
        Paint()
          ..color = color
          ..strokeWidth = p == Platform.shopee ? 2.5 : 2
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.points != points || old.max != max || old.colors != colors;
}

/// Top sản phẩm bán chạy (đã gộp hai sàn): tên, mã SKU hoặc "chưa liên kết
/// SKU", số đã bán, doanh thu. [showSales] `false` (bản Manager): không có
/// số tiền, số đã bán đứng bên phải.
class TopProductsList extends StatelessWidget {
  const TopProductsList({
    super.key,
    required this.products,
    this.showSales = true,
  });

  final List<TopProduct> products;
  final bool showSales;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    if (products.isEmpty) {
      return SoListGroup(
        children: [
          Padding(
            padding: SoSpace.card,
            child: Text(
              context.l10n.dashNoProductsSold,
              key: const Key('top_products_empty'),
            ),
          ),
        ],
      );
    }
    return SoListGroup(
      children: [
        for (final (i, p) in products.indexed)
          Padding(
            key: Key('top_product_$i'),
            padding: SoSpace.card,
            // Dòng 1: tên · doanh thu. Dòng 2 (cả bề ngang): mã SKU hoặc
            // "chưa liên kết SKU" · số đã bán.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        p.name ?? p.sku ?? context.l10n.productFallbackName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: SoSpace.s12),
                    if (showSales)
                      Text(Formatters.vnd(p.sales), style: context.soText.money)
                    else
                      Text(
                        context.l10n.dashUnitsSold(Formatters.number(p.units)),
                        key: Key('top_units_$i'),
                        style: context.soText.metricSm,
                      ),
                  ],
                ),
                const SizedBox(height: SoSpace.s4),
                Wrap(
                  spacing: SoSpace.s8,
                  runSpacing: SoSpace.s4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (p.mapped && p.sku != null)
                      SoCodeTag(p.sku!)
                    else if (!p.mapped)
                      SoStatusTag(
                        key: Key('top_unmapped_$i'),
                        label: context.l10n.dashSkuNotLinked,
                        status: SoStatus.warning,
                      ),
                    if (showSales)
                      Text(
                        context.l10n.dashUnitsSold(Formatters.number(p.units)),
                        style: context.textTheme.bodySmall?.copyWith(
                          color: c.ink2,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

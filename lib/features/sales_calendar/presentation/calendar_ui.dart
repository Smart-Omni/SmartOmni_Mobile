import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../l10n/l10n.dart';
import '../domain/sales_calendar.dart';

String calPlatformLabel(AppLocalizations l10n, CalendarPlatform p) =>
    switch (p) {
      CalendarPlatform.shopee => 'Shopee',
      CalendarPlatform.tiktok => 'TikTok Shop',
      CalendarPlatform.both => l10n.calBothPlatforms,
    };

/// "12/12/2026" hoặc "25/12/2026 – 27/12/2026".
String calDateRange(DateTime start, DateTime end) =>
    CalendarRules.day(start) == CalendarRules.day(end)
    ? Formatters.date(start)
    : '${Formatters.date(start)} – ${Formatters.date(end)}';

/// "Tháng 12, 2026" / "December 2026".
String calMonthLabel(AppLocalizations l10n, int year, int month) =>
    l10n.calMonthTitle(
      month,
      year,
      DateFormat('MMMM', 'en_US').format(DateTime(year, month)),
    );

/// "+85%" / "+12,5%".
String calUplift(double? pct) =>
    pct == null ? '—' : Formatters.percentValue(pct, signed: pct > 0);

/// Màu chấm của sự kiện trên lưới (sự kiện shop một màu riêng).
Color calDotColor(SoColors c, CalendarEvent e) {
  if (e.source == CalendarSource.shop) return c.info;
  return switch (e.platform) {
    CalendarPlatform.shopee => c.shopee,
    CalendarPlatform.tiktok => c.tiktok,
    CalendarPlatform.both => c.ink,
  };
}

/// Nhãn bên phải hàng sự kiện: quyết định, đang chạy trên sàn, shop tạo.
Widget? calEventTag(AppLocalizations l10n, CalendarEvent e) => switch (e) {
  CalendarEvent(source: CalendarSource.live) => SoStatusTag(
    label: l10n.calLive,
    status: SoStatus.info,
  ),
  CalendarEvent(source: CalendarSource.shop) => SoStatusTag(
    label: l10n.calShopCreated,
    status: SoStatus.brand,
  ),
  CalendarEvent(decision: CalendarDecision.join) => SoStatusTag(
    label: l10n.calJoin,
    status: SoStatus.success,
  ),
  CalendarEvent(decision: CalendarDecision.skip) => SoStatusTag(
    label: l10n.calSkip,
    status: SoStatus.neutral,
  ),
  _ => null,
};

/// Hàng sự kiện trong danh sách tháng / ngày.
class CalendarEventRow extends StatelessWidget {
  const CalendarEventRow({super.key, required this.event, this.onTap});

  final CalendarEvent event;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.soColors;
    final tag = calEventTag(l10n, event);
    // Nhãn nằm dưới dòng phụ (không ở bên phải) để tên dài và chữ lớn không
    // tràn trên màn hẹp.
    return Material(
      color: c.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: SoSpace.card,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: SoSpace.s12),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: calDotColor(c, event),
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox.square(dimension: 8),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(event.name, style: context.textTheme.titleMedium),
                    Text(
                      '${calPlatformLabel(l10n, event.platform)} · '
                      '${calDateRange(event.startDate, event.endDate)}',
                      style: context.textTheme.bodySmall,
                    ),
                    if (tag != null) ...[
                      const SizedBox(height: SoSpace.s4),
                      tag,
                    ],
                  ],
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                size: SoSize.iconSmall,
                color: c.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chấm tròn + chữ của chú giải.
class CalendarLegend extends StatelessWidget {
  const CalendarLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.soColors;
    Widget item(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: const SizedBox.square(dimension: 8),
        ),
        const SizedBox(width: SoSpace.s4),
        Text(label, style: context.textTheme.bodySmall),
      ],
    );
    return Wrap(
      spacing: SoSpace.s12,
      runSpacing: SoSpace.s4,
      children: [
        item(c.shopee, l10n.calLegendShopee),
        item(c.tiktok, l10n.calLegendTiktok),
        item(c.ink, l10n.calLegendBoth),
        item(c.info, l10n.calLegendShop),
      ],
    );
  }
}

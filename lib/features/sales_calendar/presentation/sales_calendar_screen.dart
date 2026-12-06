import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../data/calendar_json.dart';
import '../domain/sales_calendar.dart';
import 'calendar_event_sheet.dart';
import 'calendar_ui.dart';
import 'sales_calendar_providers.dart';
import 'shop_event_form.dart';

/// M-71 Lịch bán hàng & sự kiện (Tenant Admin, Manager), như web
/// `ApiSalesCalendar.jsx`: chuyển tháng, lưới tháng (chấm màu theo sàn),
/// danh sách sự kiện của tháng hoặc của ngày đang chọn, mốc theo mùa. Chạm
/// sự kiện mở chi tiết: dự báo, Tham gia / Không tham gia với mốc sàn.
class SalesCalendarScreen extends ConsumerStatefulWidget {
  const SalesCalendarScreen({super.key});

  @override
  ConsumerState<SalesCalendarScreen> createState() =>
      _SalesCalendarScreenState();
}

class _SalesCalendarScreenState extends ConsumerState<SalesCalendarScreen> {
  late int _year;
  late int _month;

  /// Ngày đang chọn; `null`: xem cả tháng.
  DateTime? _selected;

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockProvider)();
    _year = now.year;
    _month = now.month;
  }

  (int, int) get _ym => (_year, _month);

  void _shift(int delta) {
    final (y, m) = CalendarRules.shift(_year, _month, delta);
    setState(() {
      _year = y;
      _month = m;
      _selected = null;
    });
  }

  Future<void> _open(CalendarEvent e) async {
    final result = await showCalendarEventSheet(context, e);
    if (result == null || !mounted) return;
    if (result.edit) return _form(editing: e);
    ref.invalidate(calendarMonthProvider(_ym));
    if (result.message case final m?) showSoToast(context, m);
  }

  /// Thêm (điền sẵn ngày đang chọn) hoặc sửa sự kiện shop; lưu xong lịch
  /// nhảy tới tháng của ngày bắt đầu (như web).
  Future<void> _form({CalendarEvent? editing}) async {
    final saved = await showShopEventForm(
      context,
      editing: editing,
      date: editing == null ? _selected : null,
    );
    if (saved == null || !mounted) return;
    ref.invalidate(calendarMonthProvider(_ym));
    final start = saved.start;
    setState(() {
      _year = start.year;
      _month = start.month;
      _selected = null;
    });
    ref.invalidate(calendarMonthProvider(_ym));
    showSoToast(context, saved.message);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(calendarMonthProvider(_ym));
    final mock = !ref.watch(salesCalendarUseRemoteProvider);
    final today = CalendarRules.day(ref.watch(clockProvider)());
    final data = async.value;
    final events = data == null || async.isLoading
        ? const <CalendarEvent>[]
        : data.events;
    final byDate = CalendarRules.byDate(events, _year, _month);
    final list = _selected == null
        ? CalendarRules.inMonth(events, _year, _month)
        : (byDate[_selected] ?? const <CalendarEvent>[]);

    return SoScaffold(
      onRefresh: () => ref.refresh(calendarMonthProvider(_ym).future),
      appBar: SoAppBar(
        title: l10n.calTitle,
        actions: [
          IconButton(
            key: const Key('cal_add'),
            tooltip: l10n.calAddEvent,
            icon: const Icon(LucideIcons.plus),
            onPressed: () => _form(),
          ),
        ],
      ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (mock) ...[
                SoMockBanner(
                  key: const Key('cal_mock_banner'),
                  message: l10n.calMockNote,
                ),
                const SizedBox(height: SoSpace.s12),
              ],
              Container(
                padding: SoSpace.card,
                decoration: SoShape.card(context.soColors),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          key: const Key('cal_prev'),
                          tooltip: l10n.calPrevMonth,
                          icon: const Icon(LucideIcons.chevronLeft),
                          onPressed: () => _shift(-1),
                        ),
                        Expanded(
                          child: Text(
                            key: const Key('cal_month'),
                            calMonthLabel(l10n, _year, _month),
                            textAlign: TextAlign.center,
                            style: context.soText.title3,
                          ),
                        ),
                        IconButton(
                          key: const Key('cal_next'),
                          tooltip: l10n.calNextMonth,
                          icon: const Icon(LucideIcons.chevronRight),
                          onPressed: () => _shift(1),
                        ),
                      ],
                    ),
                    const SizedBox(height: SoSpace.s8),
                    switch (async) {
                      AsyncError(:final error) when !async.isLoading =>
                        SoEmptyState.error(
                          key: const Key('cal_error'),
                          title: l10n.calLoadFailed,
                          message: AsyncValueView.errorMessage(error),
                          actionLabel: l10n.retry,
                          onAction: () =>
                              ref.invalidate(calendarMonthProvider(_ym)),
                        ),
                      _ => _MonthGrid(
                        year: _year,
                        month: _month,
                        byDate: byDate,
                        today: today,
                        selected: _selected,
                        onTap: (d) => setState(
                          () => _selected = d == _selected ? null : d,
                        ),
                      ),
                    },
                    const SizedBox(height: SoSpace.s12),
                    const CalendarLegend(),
                  ],
                ),
              ),
              if (data != null && !async.isLoading && !async.hasError) ...[
                Padding(
                  padding: const EdgeInsets.only(
                    top: SoSpace.group,
                    bottom: SoSpace.s8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          key: const Key('cal_list_title'),
                          _selected == null
                              ? l10n.calMonthEvents(list.length)
                              : l10n.calDayEvents(
                                  Formatters.date(_selected),
                                  list.length,
                                ),
                          style: context.soText.title3,
                        ),
                      ),
                      if (_selected != null)
                        SoButton.ghost(
                          key: const Key('cal_show_month'),
                          label: l10n.calShowMonth,
                          size: SoButtonSize.small,
                          onPressed: () => setState(() => _selected = null),
                        ),
                    ],
                  ),
                ),
                if (list.isEmpty)
                  Text(
                    key: const Key('cal_empty'),
                    l10n.calNoEvents,
                    style: context.textTheme.bodySmall,
                  )
                else
                  SoListGroup(
                    key: const Key('cal_list'),
                    children: [
                      for (final e in list)
                        CalendarEventRow(
                          key: Key('cal_event_${e.eventKey}'),
                          event: e,
                          onTap: () => _open(e),
                        ),
                    ],
                  ),
                if (data.seasonNotes.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(
                      top: SoSpace.group,
                      bottom: SoSpace.s8,
                    ),
                    child: Text(
                      l10n.calSeasonNotes,
                      style: context.soText.title3,
                    ),
                  ),
                  SoListGroup(
                    children: [
                      for (final n in data.seasonNotes)
                        SoListRow(
                          key: Key('cal_season_${n.eventKey}'),
                          icon: LucideIcons.sparkles,
                          title: n.name,
                          subtitle: calPlatformLabel(l10n, n.platform),
                          onTap: () =>
                              _open(n.toEvent(DateTime(_year, _month))),
                        ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Lưới tháng: hàng thứ (T2…CN), mỗi ô là ngày + tối đa 3 chấm sự kiện.
/// Hôm nay có viền, ngày đang chọn nền đen.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.year,
    required this.month,
    required this.byDate,
    required this.today,
    required this.selected,
    required this.onTap,
  });

  final int year;
  final int month;
  final Map<DateTime, List<CalendarEvent>> byDate;
  final DateTime today;
  final DateTime? selected;
  final ValueChanged<DateTime> onTap;

  static const _maxDots = 3;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final cells = CalendarRules.cells(year, month);
    // 7 ngày liền nhau bắt đầu thứ Hai để lấy tên thứ.
    final monday = DateTime(2026, 11, 30);
    return Column(
      key: const Key('cal_grid'),
      children: [
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Text(
                  Formatters.weekday(monday.add(Duration(days: i))),
                  textAlign: TextAlign.center,
                  style: context.textTheme.bodySmall,
                ),
              ),
          ],
        ),
        const SizedBox(height: SoSpace.s4),
        for (var w = 0; w < cells.length; w += 7)
          Row(
            children: [
              for (final d in cells.sublist(w, w + 7))
                Expanded(
                  child: d == null
                      ? const SizedBox(height: 48)
                      : _DayCell(
                          day: d,
                          events: byDate[d] ?? const [],
                          isToday: d == today,
                          isSelected: d == selected,
                          onTap: () => onTap(d),
                          colors: c,
                        ),
                ),
            ],
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.events,
    required this.isToday,
    required this.isSelected,
    required this.onTap,
    required this.colors,
  });

  final DateTime day;
  final List<CalendarEvent> events;
  final bool isToday;
  final bool isSelected;
  final VoidCallback onTap;
  final SoColors colors;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final dots = events.take(_MonthGrid._maxDots).toList();
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${Formatters.date(day)}, ${events.length}',
      child: InkWell(
        key: Key('cal_day_${calendarDateJson(day)}'),
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected ? c.brand : null,
                  border: isToday && !isSelected
                      ? Border.all(color: c.brand)
                      : null,
                ),
                child: Text(
                  '${day.day}',
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: isSelected ? c.onBrand : c.ink,
                    fontWeight: isToday ? FontWeight.w700 : null,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                height: 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final e in dots)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: calDotColor(c, e),
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox.square(dimension: 5),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

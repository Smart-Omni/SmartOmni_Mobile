import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/clock.dart';
import '../data/sales_calendar_repositories.dart';
import '../domain/sales_calendar.dart';

/// `false`: M-71 là dữ liệu mẫu, màn hiện `SoMockBanner`.
final salesCalendarUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.salesCalendar),
);

final salesCalendarRepositoryProvider = Provider<SalesCalendarRepository>(
  (ref) => ref.watch(salesCalendarUseRemoteProvider)
      ? SalesCalendarRemoteRepository(ref.watch(dioProvider))
      : SalesCalendarMockRepository(clock: ref.watch(clockProvider)),
);

/// Lịch của một tháng `(năm, tháng)`.
final calendarMonthProvider = FutureProvider.autoDispose
    .family<CalendarMonth, (int, int)>(
      (ref, ym) =>
          ref.watch(salesCalendarRepositoryProvider).month(ym.$1, ym.$2),
    );

/// Hiệu quả thực tế của một sự kiện (theo `eventKey`).
final calendarImpactProvider = FutureProvider.autoDispose
    .family<EventImpact, String>(
      (ref, key) => ref.watch(salesCalendarRepositoryProvider).impact(key),
    );

/// Khối "Sắp tới" của Tổng quan: sự kiện gần nhất của tháng này, không có
/// thì tháng sau. Dùng lại [calendarMonthProvider] (cùng tháng với M-71 thì
/// không gọi lại API).
final nextCalendarEventProvider = FutureProvider.autoDispose<CalendarEvent?>((
  ref,
) async {
  final now = ref.watch(clockProvider)();
  final current = await ref.watch(
    calendarMonthProvider((now.year, now.month)).future,
  );
  if (CalendarRules.next(current.events, now) case final e?) return e;
  final (y, m) = CalendarRules.shift(now.year, now.month, 1);
  final following = await ref.watch(calendarMonthProvider((y, m)).future);
  return CalendarRules.next(following.events, now);
});

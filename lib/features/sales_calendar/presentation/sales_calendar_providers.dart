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

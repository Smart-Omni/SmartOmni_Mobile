import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../domain/sales_calendar.dart';
import 'calendar_json.dart';

/// ai-service `/api/v1/ai/calendar` (TENANT_ADMIN, MANAGER; gói FREE và
/// PRO đều dùng được).
class SalesCalendarRemoteRepository implements SalesCalendarRepository {
  SalesCalendarRemoteRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<CalendarMonth> month(int year, int month) => _guard(() async {
    final res = await _dio.get<Object?>(
      ApiPaths.calendarMonth,
      queryParameters: {'year': year, 'month': month},
    );
    return unwrapResponse(
      res.data,
      (d) => calendarMonthFromJson(d, year, month),
    );
  });

  @override
  Future<void> setDecision(
    String templateKey, {
    required CalendarDecision decision,
    double? upliftPct,
    String? notes,
  }) => _guard(() async {
    final res = await _dio.put<Object?>(
      ApiPaths.calendarDecision(templateKey),
      data: {
        'decision': decision.code,
        'expectedUpliftPct': upliftPct,
        'notes': notes,
      },
    );
    unwrapResponse(res.data, (_) {});
  });

  @override
  Future<void> clearDecision(String templateKey) => _guard(() async {
    final res = await _dio.delete<Object?>(
      ApiPaths.calendarDecision(templateKey),
    );
    unwrapResponse(res.data, (_) {});
  });

  @override
  Future<void> createEvent(ShopEventDraft draft) => _guard(() async {
    final res = await _dio.post<Object?>(
      ApiPaths.calendarEvents,
      data: draft.toJson(calendarDateJson),
    );
    unwrapResponse(res.data, (_) {});
  });

  @override
  Future<void> updateEvent(int id, ShopEventDraft draft) => _guard(() async {
    final res = await _dio.put<Object?>(
      ApiPaths.calendarEvent(id),
      data: draft.toJson(calendarDateJson),
    );
    unwrapResponse(res.data, (_) {});
  });

  @override
  Future<void> deleteEvent(int id) => _guard(() async {
    final res = await _dio.delete<Object?>(ApiPaths.calendarEvent(id));
    unwrapResponse(res.data, (_) {});
  });

  @override
  Future<EventImpact> impact(String eventKey) => _guard(() async {
    final res = await _dio.get<Object?>(ApiPaths.calendarImpact(eventKey));
    return unwrapResponse(res.data, eventImpactFromJson);
  });
}

/// Dữ liệu mẫu theo tháng đang xem: ngày đôi của Shopee và TikTok Shop (cùng
/// ngày), Ngày lương (25–27, cả hai sàn), một khuyến mãi đang chạy trên sàn
/// (chỉ tháng hiện tại), sự kiện shop tạo và mốc theo mùa (tháng 11, 12, 1).
class SalesCalendarMockRepository implements SalesCalendarRepository {
  SalesCalendarMockRepository({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    final t = _today;
    _shop.add(
      CalendarEvent(
        eventKey: 'shop-1',
        id: 1,
        name: 'Livestream ra mắt bộ sưu tập',
        source: CalendarSource.shop,
        platform: CalendarPlatform.tiktok,
        eventType: 'Livestream',
        startDate: DateTime(t.year, t.month, 18),
        endDate: DateTime(t.year, t.month, 18),
        discountPercent: 15,
        details: 'Đẩy serum và kem chống nắng',
        prediction: const UpliftPrediction(
          predictedUpliftPct: 40,
          basis: ForecastBasis.peakProfile,
          baselineDailyUnits: 40,
          estimatedDailyUnits: 56,
        ),
      ),
    );
  }

  final DateTime Function() _clock;

  DateTime get _today => CalendarRules.day(_clock());

  final _decisions = <String, (CalendarDecision, double?)>{};
  final _shop = <CalendarEvent>[];

  /// Quyết định đã lưu (cho test).
  Map<String, (CalendarDecision, double?)> get decisions =>
      Map.unmodifiable(_decisions);

  List<CalendarEvent> get shopEvents => List.unmodifiable(_shop);

  CalendarEvent _dated(CalendarEvent e) {
    final t = _today;
    return CalendarEvent(
      eventKey: e.eventKey,
      id: e.id,
      templateKey: e.templateKey,
      name: e.name,
      source: e.source,
      platform: e.platform,
      kind: e.kind,
      eventType: e.eventType,
      startDate: e.startDate,
      endDate: e.endDate,
      discountPercent: e.discountPercent,
      expectedUpliftPct: e.expectedUpliftPct,
      effectiveUpliftPct: e.expectedUpliftPct ?? e.effectiveUpliftPct,
      prediction: e.prediction,
      appliesToSkus: e.appliesToSkus,
      skuIds: e.skuIds,
      details: e.details,
      decision: e.decision,
      isPast: e.endDate.isBefore(t),
      isOngoing: !e.startDate.isAfter(t) && !e.endDate.isBefore(t),
    );
  }

  CalendarEvent _template(
    String key,
    String name,
    CalendarPlatform platform,
    DateTime start,
    DateTime end,
    UpliftPrediction prediction,
  ) {
    final d = _decisions[key];
    return _dated(
      CalendarEvent(
        eventKey: 'platform:$key',
        templateKey: key,
        name: name,
        source: CalendarSource.platform,
        platform: platform,
        kind: 'MEGA_SALE',
        eventType: 'Chiến dịch sàn',
        startDate: start,
        endDate: end,
        expectedUpliftPct: d?.$2,
        effectiveUpliftPct: d?.$2 ?? prediction.predictedUpliftPct,
        prediction: prediction,
        decision: d?.$1,
      ),
    );
  }

  @override
  Future<CalendarMonth> month(int year, int month) async {
    await MockDelay.short();
    final t = _today;
    const doubleDay = UpliftPrediction(
      predictedUpliftPct: 85,
      confidence: ForecastConfidence.high,
      basis: ForecastBasis.sameType,
      sampleEventCount: 2,
      sampleEventNames: ['11.11', '10.10'],
      baselineDailyUnits: 40,
      estimatedDailyUnits: 74,
    );
    const payday = UpliftPrediction(
      predictedUpliftPct: 30,
      confidence: ForecastConfidence.medium,
      basis: ForecastBasis.peakProfile,
      baselineDailyUnits: 40,
      estimatedDailyUnits: 52,
    );
    final dd = DateTime(year, month, month);
    final events = [
      _template(
        'shopee-$month.$month',
        'Shopee $month.$month Sale',
        CalendarPlatform.shopee,
        dd,
        dd,
        doubleDay,
      ),
      _template(
        'tiktok-$month.$month',
        'TikTok Shop $month.$month',
        CalendarPlatform.tiktok,
        dd,
        dd,
        doubleDay,
      ),
      _template(
        'payday-$month',
        'Ngày lương',
        CalendarPlatform.both,
        DateTime(year, month, 25),
        DateTime(year, month, 27),
        payday,
      ),
      if (year == t.year && month == t.month)
        _dated(
          CalendarEvent(
            eventKey: 'live:flash',
            name: 'Flash Sale trên Shopee',
            source: CalendarSource.live,
            platform: CalendarPlatform.shopee,
            startDate: t.subtract(const Duration(days: 1)),
            endDate: t.add(const Duration(days: 2)),
          ),
        ),
      for (final e in _shop) _dated(e),
    ];
    return CalendarMonth(
      year: year,
      month: month,
      seasonNotes: [
        if (month == 11 || month == 12 || month == 1)
          SeasonNote(
            eventKey: 'season:year-end-$month',
            templateKey: 'season-year-end',
            name: 'Mùa mua sắm cuối năm',
            startDate: DateTime(year, month),
            endDate: DateTime(year, month + 1, 0),
            kind: 'SEASON',
          ),
      ],
      events: CalendarRules.inMonth(events, year, month),
    );
  }

  @override
  Future<void> setDecision(
    String templateKey, {
    required CalendarDecision decision,
    double? upliftPct,
    String? notes,
  }) async {
    await MockDelay.short();
    _decisions[templateKey] = (decision, upliftPct);
  }

  @override
  Future<void> clearDecision(String templateKey) async {
    await MockDelay.short();
    _decisions.remove(templateKey);
  }

  int _nextId = 2;

  CalendarEvent _fromDraft(int id, ShopEventDraft d) => CalendarEvent(
    eventKey: 'shop-$id',
    id: id,
    name: d.name.trim(),
    source: CalendarSource.shop,
    platform: d.platform,
    eventType: d.eventType.code,
    startDate: CalendarRules.day(d.startDate),
    endDate: CalendarRules.day(d.endDate ?? d.startDate),
    discountPercent: d.discountPercent,
    expectedUpliftPct: d.upliftPct,
    appliesToSkus: d.appliesToSkus,
    skuIds: d.appliesToSkus ? d.skuIds : const [],
    details: d.toJson(calendarDateJson)['details'] as String?,
    prediction: const UpliftPrediction(
      predictedUpliftPct: 25,
      basis: ForecastBasis.peakProfile,
    ),
  );

  @override
  Future<void> createEvent(ShopEventDraft draft) async {
    await MockDelay.short();
    _shop.add(_fromDraft(_nextId++, draft));
  }

  @override
  Future<void> updateEvent(int id, ShopEventDraft draft) async {
    await MockDelay.short();
    final i = _shop.indexWhere((e) => e.id == id);
    if (i < 0) throw StateError('Không tìm thấy sự kiện shop #$id');
    _shop[i] = _fromDraft(id, draft);
  }

  @override
  Future<void> deleteEvent(int id) async {
    await MockDelay.short();
    _shop.removeWhere((e) => e.id == id);
  }

  /// Sự kiện đã qua / đang diễn ra: doanh số mẫu, tăng 42% so với ngày
  /// thường; sự kiện shop chưa có đơn: chưa đủ dữ liệu đối chiếu.
  @override
  Future<EventImpact> impact(String eventKey) async {
    await MockDelay.short();
    if (eventKey.startsWith('shop-')) {
      return const EventImpact(available: false);
    }
    return const EventImpact(
      available: true,
      baselineDays: 28,
      eventRevenue: 18450000,
      eventOrders: 64,
      eventUnits: 92,
      eventDailyRevenue: 6150000,
      baselineDailyRevenue: 4330000,
      revenueUpliftPct: 42,
      ordersUpliftPct: 35,
      topSkus: [
        ImpactSku(
          skuId: 11,
          skuCode: 'SRM-VC30',
          name: 'Serum Vitamin C',
          units: 31,
        ),
        ImpactSku(
          skuId: 12,
          skuCode: 'KCN-50',
          name: 'Kem chống nắng',
          units: 22,
        ),
      ],
    );
  }
}

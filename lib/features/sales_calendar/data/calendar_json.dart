import '../../../core/network/api_response.dart';
import '../domain/sales_calendar.dart';

String? _text(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

/// `LocalDate` của BE (`2026-12-12`) → ngày lịch, không đổi múi giờ.
DateTime? calendarDate(Object? v) {
  final s = _text(v);
  if (s == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (m == null) return null;
  return DateTime(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
  );
}

/// Ngày gửi BE: `yyyy-MM-dd`.
String calendarDateJson(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

UpliftPrediction? _prediction(Object? v) {
  if (v is! JsonMap) return null;
  return UpliftPrediction(
    predictedUpliftPct: Json.asDouble(v['predictedUpliftPct']),
    confidence: switch (_text(v['confidence'])) {
      'HIGH' => ForecastConfidence.high,
      'MEDIUM' => ForecastConfidence.medium,
      _ => ForecastConfidence.low,
    },
    basis: switch (_text(v['source'])) {
      'HISTORICAL_SAME_TYPE' => ForecastBasis.sameType,
      'STORE_PEAK_PROFILE' => ForecastBasis.peakProfile,
      _ => ForecastBasis.benchmark,
    },
    sampleEventCount: Json.asInt(v['sampleEventCount']) ?? 0,
    sampleEventNames: [
      if (v['sampleEventNames'] case final List<Object?> l)
        for (final n in l) ?_text(n),
    ],
    baselineDailyUnits: Json.asDouble(v['baselineDailyUnits']),
    estimatedDailyUnits: Json.asDouble(v['estimatedDailyUnits']),
  );
}

/// `CalendarEventItem`. `isPast` / `isOngoing` là tên thành phần record của
/// BE (Jackson), đọc thêm `past` / `ongoing` cho chắc.
CalendarEvent? calendarEventFromJson(JsonMap j) {
  final start = calendarDate(j['startDate']);
  final key = _text(j['eventKey']);
  if (start == null || key == null) return null;
  return CalendarEvent(
    eventKey: key,
    id: Json.asInt(j['id']),
    templateKey: _text(j['templateKey']),
    source: CalendarSource.fromCode(_text(j['source'])),
    name: _text(j['name']) ?? key,
    platform: CalendarPlatform.fromCode(_text(j['platform'])),
    kind: _text(j['kind']),
    eventType: _text(j['eventType']),
    startDate: start,
    endDate: calendarDate(j['endDate']) ?? start,
    discountPercent: Json.asDouble(j['discountPercent']),
    expectedUpliftPct: Json.asDouble(j['expectedUpliftPct']),
    effectiveUpliftPct: Json.asDouble(j['effectiveUpliftPct']),
    prediction: _prediction(j['prediction']),
    appliesToSkus: _text(j['appliesTo'])?.toUpperCase() == 'SKU',
    skuIds: [
      if (j['skuIds'] case final List<Object?> l)
        for (final x in l) ?Json.asInt(x),
    ],
    details: _text(j['details']),
    decision: CalendarDecision.fromCode(_text(j['decision'])),
    isPast: (j['isPast'] ?? j['past']) == true,
    isOngoing: (j['isOngoing'] ?? j['ongoing']) == true,
  );
}

CalendarMonth calendarMonthFromJson(Object? data, int year, int month) {
  final j = data is JsonMap ? data : const <String, dynamic>{};
  return CalendarMonth(
    year: Json.asInt(j['year']) ?? year,
    month: Json.asInt(j['month']) ?? month,
    seasonNotes: [
      if (j['seasonNotes'] case final List<Object?> l)
        for (final n in l.whereType<JsonMap>())
          if (_text(n['eventKey']) case final key?)
            SeasonNote(
              eventKey: key,
              templateKey: _text(n['templateKey']),
              name: _text(n['name']) ?? key,
              platform: CalendarPlatform.fromCode(_text(n['platform'])),
              startDate: calendarDate(n['startDate']),
              endDate: calendarDate(n['endDate']),
              kind: _text(n['kind']),
            ),
    ],
    events: [
      if (j['events'] case final List<Object?> l)
        for (final e in l.whereType<JsonMap>()) ?calendarEventFromJson(e),
    ],
  );
}

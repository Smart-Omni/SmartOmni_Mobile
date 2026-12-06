/// Lịch bán hàng & sự kiện (`/api/v1/ai/calendar`, như web
/// `ApiSalesCalendar.jsx`).
library;

/// Nguồn sự kiện: mốc sàn gợi ý (template), sự kiện shop tạo, khuyến mãi
/// đang chạy trên sàn (chỉ đọc).
enum CalendarSource {
  platform,
  shop,
  live,
  unknown;

  static CalendarSource fromCode(String? code) => switch (code) {
    'platform' => platform,
    'shop' => shop,
    'marketplace_live' => live,
    _ => unknown,
  };
}

/// Sàn áp dụng. BE: `SHOPEE`, `TIKTOK_SHOP`, `BOTH`.
enum CalendarPlatform {
  both('BOTH'),
  shopee('SHOPEE'),
  tiktok('TIKTOK_SHOP');

  const CalendarPlatform(this.code);

  final String code;

  static CalendarPlatform fromCode(String? code) =>
      values.where((p) => p.code == code).firstOrNull ?? both;

  /// Sự kiện có tính cho sàn [p] không (`BOTH` tính cho cả hai).
  bool includes(CalendarPlatform p) => this == both || this == p;
}

enum CalendarDecision {
  join('JOIN'),
  skip('SKIP');

  const CalendarDecision(this.code);

  final String code;

  static CalendarDecision? fromCode(String? code) =>
      values.where((d) => d.code == code).firstOrNull;
}

/// Độ tin cậy của dự báo (`HIGH`, `MEDIUM`, còn lại: tham khảo).
enum ForecastConfidence { high, medium, low }

/// Cơ sở dự báo: cùng loại sự kiện trước đây, biên độ cao điểm của shop,
/// hoặc mốc tham khảo thị trường.
enum ForecastBasis { sameType, peakProfile, benchmark }

class UpliftPrediction {
  const UpliftPrediction({
    this.predictedUpliftPct,
    this.confidence = ForecastConfidence.low,
    this.basis = ForecastBasis.benchmark,
    this.sampleEventCount = 0,
    this.sampleEventNames = const [],
    this.baselineDailyUnits,
    this.estimatedDailyUnits,
  });

  final double? predictedUpliftPct;
  final ForecastConfidence confidence;
  final ForecastBasis basis;
  final int sampleEventCount;
  final List<String> sampleEventNames;
  final double? baselineDailyUnits;
  final double? estimatedDailyUnits;
}

/// Một sự kiện trên lịch (`CalendarEventItem`). Ngày là ngày lịch (không
/// giờ), theo giờ Việt Nam.
class CalendarEvent {
  const CalendarEvent({
    required this.eventKey,
    required this.name,
    required this.source,
    required this.startDate,
    required this.endDate,
    this.id,
    this.templateKey,
    this.platform = CalendarPlatform.both,
    this.kind,
    this.eventType,
    this.discountPercent,
    this.expectedUpliftPct,
    this.effectiveUpliftPct,
    this.prediction,
    this.appliesToSkus = false,
    this.skuIds = const [],
    this.details,
    this.decision,
    this.isPast = false,
    this.isOngoing = false,
  });

  final String eventKey;

  /// Id sự kiện shop (sửa / xóa); `null` với mốc sàn.
  final int? id;

  /// Khóa mốc sàn (quyết định Tham gia / Không tham gia).
  final String? templateKey;
  final CalendarSource source;
  final String name;
  final CalendarPlatform platform;
  final String? kind;
  final String? eventType;
  final DateTime startDate;
  final DateTime endDate;
  final double? discountPercent;

  /// Mức tăng nhu cầu shop tự đặt (ghi đè dự báo).
  final double? expectedUpliftPct;

  /// Mức đang áp dụng (BE đã chọn giữa ghi đè và dự báo).
  final double? effectiveUpliftPct;
  final UpliftPrediction? prediction;

  /// `true`: chỉ áp dụng cho [skuIds]; `false`: mọi sản phẩm.
  final bool appliesToSkus;
  final List<int> skuIds;
  final String? details;
  final CalendarDecision? decision;
  final bool isPast;
  final bool isOngoing;
}

/// Mốc theo mùa của tháng (tham khảo, không nằm trên lưới).
class SeasonNote {
  const SeasonNote({
    required this.eventKey,
    required this.name,
    this.templateKey,
    this.platform = CalendarPlatform.both,
    this.startDate,
    this.endDate,
    this.kind,
  });

  final String eventKey;
  final String? templateKey;
  final String name;
  final CalendarPlatform platform;
  final DateTime? startDate;
  final DateTime? endDate;
  final String? kind;

  /// Mở chi tiết như một mốc sàn (web `setSelectedEvent({...note,
  /// source: 'platform'})`).
  CalendarEvent toEvent(DateTime fallback) => CalendarEvent(
    eventKey: eventKey,
    templateKey: templateKey,
    name: name,
    source: CalendarSource.platform,
    platform: platform,
    kind: kind,
    startDate: startDate ?? fallback,
    endDate: endDate ?? startDate ?? fallback,
  );
}

class CalendarMonth {
  const CalendarMonth({
    required this.year,
    required this.month,
    this.seasonNotes = const [],
    this.events = const [],
  });

  final int year;
  final int month;
  final List<SeasonNote> seasonNotes;
  final List<CalendarEvent> events;
}

/// Lỗi ô "Ghi đè mức tăng nhu cầu".
enum UpliftError { notNumber, outOfRange }

class CalendarRules {
  const CalendarRules._();

  /// BE nhận mức tăng nhu cầu 0–500%.
  static const maxUplift = 500.0;

  static DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Tháng sau khi dịch [delta] tháng.
  static (int, int) shift(int year, int month, int delta) {
    final d = DateTime(year, month + delta);
    return (d.year, d.month);
  }

  /// Ô của lưới tháng, tuần bắt đầu thứ Hai; `null` là ô trống đầu / cuối.
  static List<DateTime?> cells(int year, int month) {
    final first = DateTime(year, month);
    final offset = (first.weekday + 6) % 7;
    final days = DateTime(year, month + 1, 0).day;
    final out = <DateTime?>[
      for (var i = 0; i < offset; i++) null,
      for (var d = 1; d <= days; d++) DateTime(year, month, d),
    ];
    while (out.length % 7 != 0) {
      out.add(null);
    }
    return out;
  }

  /// Sự kiện theo từng ngày của tháng (sự kiện nhiều ngày có mặt ở mọi ngày
  /// nằm trong tháng), như web `eventsByDate`.
  static Map<DateTime, List<CalendarEvent>> byDate(
    List<CalendarEvent> events,
    int year,
    int month,
  ) {
    final start = DateTime(year, month);
    final end = DateTime(year, month + 1, 0);
    final map = <DateTime, List<CalendarEvent>>{};
    for (final e in events) {
      if (e.endDate.isBefore(start) || e.startDate.isAfter(end)) continue;
      var d = e.startDate.isBefore(start) ? start : day(e.startDate);
      final last = e.endDate.isAfter(end) ? end : day(e.endDate);
      while (!d.isAfter(last)) {
        (map[d] ??= []).add(e);
        d = DateTime(d.year, d.month, d.day + 1);
      }
    }
    return map;
  }

  /// Sự kiện chạm tháng (mỗi `eventKey` một lần), sớm trước, cùng ngày theo
  /// tên.
  static List<CalendarEvent> inMonth(
    List<CalendarEvent> events,
    int year,
    int month,
  ) {
    final start = DateTime(year, month);
    final end = DateTime(year, month + 1, 0);
    final seen = <String>{};
    final list = [
      for (final e in events)
        if (!e.endDate.isBefore(start) &&
            !e.startDate.isAfter(end) &&
            seen.add(e.eventKey))
          e,
    ];
    list.sort((a, b) {
      final c = a.startDate.compareTo(b.startDate);
      return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  /// Mốc sàn có thể chọn Tham gia / Không tham gia.
  static bool canDecide(CalendarEvent e) =>
      e.source == CalendarSource.platform && e.templateKey != null;

  /// Khuyến mãi đang chạy trên sàn: chỉ đọc.
  static bool readOnly(CalendarEvent e) => e.source == CalendarSource.live;

  /// Khối dự báo: sự kiện chưa qua, không phải khuyến mãi đang chạy.
  static bool showsForecast(CalendarEvent e) => !e.isPast && !readOnly(e);

  /// Hiệu quả thực tế: sự kiện đã qua hoặc đang diễn ra.
  static bool showsImpact(CalendarEvent e) =>
      (e.isPast || e.isOngoing) && !readOnly(e);

  /// Sự kiện shop tạo: sửa / xóa được.
  static bool editable(CalendarEvent e) =>
      e.source == CalendarSource.shop && e.id != null;

  /// Mức tăng đang dùng: BE đã tính → shop đặt → dự báo.
  static double? effectiveUplift(CalendarEvent e) =>
      e.effectiveUpliftPct ??
      e.expectedUpliftPct ??
      e.prediction?.predictedUpliftPct;

  /// Ô ghi đè (để trống = dự báo tự động): `(giá trị, lỗi)`.
  static (double?, UpliftError?) parseUplift(String text) {
    final t = text.trim().replaceAll(',', '.');
    if (t.isEmpty) return (null, null);
    final v = double.tryParse(t);
    if (v == null) return (null, UpliftError.notNumber);
    if (v < 0 || v > maxUplift) return (null, UpliftError.outOfRange);
    return (v, null);
  }
}

abstract interface class SalesCalendarRepository {
  /// `GET /api/v1/ai/calendar/month?year&month` (tháng 1–12).
  Future<CalendarMonth> month(int year, int month);

  /// `PUT …/decisions/{templateKey}` `{ decision, expectedUpliftPct, notes }`.
  Future<void> setDecision(
    String templateKey, {
    required CalendarDecision decision,
    double? upliftPct,
    String? notes,
  });

  /// `DELETE …/decisions/{templateKey}`.
  Future<void> clearDecision(String templateKey);
}

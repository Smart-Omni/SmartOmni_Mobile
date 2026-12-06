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

  /// Sự kiện gần nhất chưa kết thúc tính từ [today] (khối "Sắp tới" của
  /// Tổng quan): bỏ sự kiện đã qua và mốc sàn đã chọn Không tham gia; đang
  /// diễn ra đứng trước, rồi bắt đầu sớm nhất, cùng ngày theo tên.
  static CalendarEvent? next(List<CalendarEvent> events, DateTime today) {
    final d = day(today);
    final list = [
      for (final e in events)
        if (!e.isPast &&
            !day(e.endDate).isBefore(d) &&
            e.decision != CalendarDecision.skip)
          e,
    ];
    if (list.isEmpty) return null;
    list.sort((a, b) {
      final c = a.startDate.compareTo(b.startDate);
      return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list.first;
  }

  /// Số ngày từ [today] tới ngày bắt đầu; ≤ 0 là đang diễn ra.
  static int daysUntil(CalendarEvent e, DateTime today) =>
      day(e.startDate).difference(day(today)).inDays;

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

  /// `POST /api/v1/ai/calendar/events` → sự kiện vừa tạo.
  Future<void> createEvent(ShopEventDraft draft);

  /// `PUT …/events/{id}`.
  Future<void> updateEvent(int id, ShopEventDraft draft);

  /// `DELETE …/events/{id}`.
  Future<void> deleteEvent(int id);

  /// `GET …/events/{eventKey}/impact`: hiệu quả thực tế so với ngày thường.
  Future<EventImpact> impact(String eventKey);
}

/// Loại sự kiện của form (web): giá trị gửi BE luôn tiếng Việt như web.
enum ShopEventType {
  livestream('Livestream'),
  promotion('Khuyến mãi riêng'),
  campaign('Chiến dịch sàn'),
  launch('Ra mắt sản phẩm'),
  other('Khác');

  const ShopEventType(this.code);

  final String code;

  /// Loại lạ (BE nhận chữ tự do) xếp vào "Khác".
  static ShopEventType fromCode(String? code) =>
      values.where((t) => t.code == code).firstOrNull ??
      (code == null ? promotion : other);
}

/// Dữ liệu form "Thêm đợt sale riêng" / "Chỉnh sửa đợt sale"
/// (`UpsertShopEventRequest`).
class ShopEventDraft {
  const ShopEventDraft({
    required this.name,
    required this.startDate,
    this.endDate,
    this.platform = CalendarPlatform.both,
    this.eventType = ShopEventType.livestream,
    this.discountPercent,
    this.upliftPct,
    this.appliesToSkus = false,
    this.skuIds = const [],
    this.details,
  });

  /// Điền sẵn từ sự kiện shop đang sửa.
  factory ShopEventDraft.of(CalendarEvent e) => ShopEventDraft(
    name: e.name,
    startDate: e.startDate,
    endDate: e.endDate,
    platform: e.platform,
    eventType: ShopEventType.fromCode(e.eventType),
    discountPercent: e.discountPercent,
    upliftPct: e.expectedUpliftPct,
    appliesToSkus: e.appliesToSkus,
    skuIds: e.skuIds,
    details: e.details,
  );

  final String name;
  final DateTime startDate;

  /// Trống: một ngày (= [startDate]).
  final DateTime? endDate;
  final CalendarPlatform platform;
  final ShopEventType eventType;
  final double? discountPercent;
  final double? upliftPct;
  final bool appliesToSkus;
  final List<int> skuIds;
  final String? details;

  /// Body như web `saveEvent`.
  Map<String, Object?> toJson(String Function(DateTime) date) => {
    'name': name.trim(),
    'platform': platform.code,
    'eventType': eventType.code,
    'startDate': date(startDate),
    'endDate': date(endDate ?? startDate),
    'discountPercent': discountPercent,
    'expectedUpliftPct': upliftPct,
    'appliesTo': appliesToSkus ? 'SKU' : 'ALL',
    'skuIds': appliesToSkus ? skuIds : const <int>[],
    'details': switch (details?.trim()) {
      final d? when d.isNotEmpty => d,
      _ => null,
    },
  };
}

/// Lỗi form sự kiện shop (BE cũng chặn các lỗi này).
enum ShopEventError {
  noName,
  nameTooLong,
  noStart,
  endBeforeStart,
  discountRange,
  upliftRange,
  noSkus,
  detailsTooLong,
}

class ShopEventRules {
  const ShopEventRules._();

  static const maxName = 100;

  /// Web giới hạn ghi chú 300 ký tự (BE 500).
  static const maxDetails = 300;

  /// Kiểm form. [discount], [uplift] là chữ trong ô (trống = không gửi).
  static Set<ShopEventError> validate({
    required String name,
    required DateTime? start,
    required DateTime? end,
    required String discount,
    required String uplift,
    required bool appliesToSkus,
    required List<int> skuIds,
    required String details,
  }) {
    final n = name.trim();
    final d = discount.trim().replaceAll(',', '.');
    final dv = d.isEmpty ? 0.0 : double.tryParse(d);
    return {
      if (n.isEmpty) ShopEventError.noName,
      if (n.length > maxName) ShopEventError.nameTooLong,
      if (start == null) ShopEventError.noStart,
      if (start != null && end != null && end.isBefore(start))
        ShopEventError.endBeforeStart,
      if (dv == null || dv < 0 || dv > 100) ShopEventError.discountRange,
      if (CalendarRules.parseUplift(uplift).$2 != null)
        ShopEventError.upliftRange,
      if (appliesToSkus && skuIds.isEmpty) ShopEventError.noSkus,
      if (details.trim().length > maxDetails) ShopEventError.detailsTooLong,
    };
  }

  static double? number(String text) {
    final t = text.trim().replaceAll(',', '.');
    return t.isEmpty ? null : double.tryParse(t);
  }
}

class ImpactSku {
  const ImpactSku({
    this.skuId,
    this.skuCode,
    this.name,
    this.units = 0,
    this.revenue,
  });

  final int? skuId;
  final String? skuCode;
  final String? name;
  final int units;
  final double? revenue;
}

/// Hiệu quả thực tế của sự kiện đã qua / đang diễn ra so với ngày thường
/// (`EventImpactResponse`).
class EventImpact {
  const EventImpact({
    required this.available,
    this.partialBaseline = false,
    this.baselineDays = 0,
    this.eventRevenue,
    this.eventOrders = 0,
    this.eventUnits = 0,
    this.eventDailyRevenue,
    this.baselineDailyRevenue,
    this.revenueUpliftPct,
    this.ordersUpliftPct,
    this.topSkus = const [],
  });

  /// `state = AVAILABLE`; `false`: chưa có đơn trong kỳ để đối chiếu.
  final bool available;

  /// Nền so sánh chưa đủ ngày (`baselineQuality = PARTIAL`).
  final bool partialBaseline;
  final int baselineDays;
  final double? eventRevenue;
  final int eventOrders;
  final int eventUnits;
  final double? eventDailyRevenue;
  final double? baselineDailyRevenue;
  final double? revenueUpliftPct;
  final double? ordersUpliftPct;
  final List<ImpactSku> topSkus;
}

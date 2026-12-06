/// Sức khỏe gian hàng (`GET /api/v1/ai/insights/health`, như web
/// `ApiShopHealth.jsx`). Shopee lấy từ API Sức khỏe tài khoản của sàn;
/// TikTok là ước tính của SmartOmni từ dữ liệu đơn.
class ShopHealth {
  const ShopHealth({
    this.updatedAt,
    this.totalDueSoon = 0,
    this.shopee,
    this.tiktok,
  });

  final DateTime? updatedAt;

  /// Đơn mở đã quá hạn hoặc tới hạn giao trong 24 giờ (cả hai sàn).
  final int totalDueSoon;
  final ShopeeHealth? shopee;
  final TiktokHealth? tiktok;
}

/// Một tỷ lệ của Shopee (LSR, NFR) theo tuần đánh giá.
class RateMetric {
  const RateMetric({
    this.current,
    this.last,
    this.target,
    this.comparator,
    this.affectedCount,
  });

  final double? current;
  final double? last;
  final double? target;

  /// `<`, `<=`… như Shopee trả.
  final String? comparator;
  final int? affectedCount;
}

class PenaltyEvent {
  const PenaltyEvent({
    required this.referenceId,
    required this.label,
    required this.points,
    this.issuedAt,
  });

  final int referenceId;
  final String label;
  final int points;
  final DateTime? issuedAt;
}

class ShopeeHealth {
  const ShopeeHealth({
    this.state,
    this.unavailableReason,
    this.connected = false,
    this.quarterLabel,
    this.weekLabel,
    this.penaltyPoints,
    this.penaltyEvents = const [],
    this.ongoingPunishments = 0,
    this.lsr,
    this.nfr,
    this.dueSoon = 0,
    this.lateOrdersCount = 0,
  });

  /// `AVAILABLE` hoặc trạng thái lỗi của BE.
  final String? state;
  final String? unavailableReason;
  final bool connected;
  final String? quarterLabel;
  final String? weekLabel;

  /// Điểm Sao Quả Tạ cộng dồn trong quý.
  final int? penaltyPoints;
  final List<PenaltyEvent> penaltyEvents;

  /// Số hạn chế (punishment) đang áp dụng.
  final int ongoingPunishments;
  final RateMetric? lsr;
  final RateMetric? nfr;
  final int dueSoon;
  final int lateOrdersCount;

  bool get available => state == 'AVAILABLE';
}

class TiktokHealth {
  const TiktokHealth({
    this.state,
    this.unavailableReason,
    this.connected = false,
    this.windowLabel,
    this.checkedOrders = 0,
    this.estimatedLdr,
    this.lateDispatchCount = 0,
    this.sfcrState,
    this.estimatedSfcr,
    this.sfcrOrders = 0,
    this.collectionDelayState,
    this.collectionDelayRate,
    this.lateCollectionCount = 0,
    this.dueSoon = 0,
  });

  final String? state;
  final String? unavailableReason;
  final bool connected;
  final String? windowLabel;
  final int checkedOrders;
  final double? estimatedLdr;
  final int lateDispatchCount;

  /// `ESTIMATED` khi đã có dữ liệu tính SFCR.
  final String? sfcrState;
  final double? estimatedSfcr;
  final int sfcrOrders;
  final String? collectionDelayState;
  final double? collectionDelayRate;
  final int lateCollectionCount;
  final int dueSoon;

  /// Như web: đã kết nối và BE không báo `UNAVAILABLE`.
  bool get available => connected && state != 'UNAVAILABLE';
  bool get sfcrEstimated => sfcrState == 'ESTIMATED';
  bool get collectionEstimated => collectionDelayState == 'ESTIMATED';
}

/// Mức của một chỉ số (web `penaltyTone`, `rateTone`).
enum HealthTone { healthy, warning, danger }

/// Các chỉ số trên màn, mỗi cái có giải thích (web `buildHints`).
enum HealthCheck {
  shopeePenalty,
  shopeeLsr,
  shopeeNfr,
  tiktokLdr,
  tiktokSfcr,
  tiktokCollection,
  dueSoon,
}

/// Một chỉ số đang đọc được, kèm mức.
class HealthReading {
  const HealthReading(this.check, this.tone);

  final HealthCheck check;
  final HealthTone tone;

  bool get needsAttention => tone != HealthTone.healthy;
}

class HealthRules {
  const HealthRules._();

  /// Mục tiêu mặc định khi BE không trả (Shopee LSR/NFR < 10%).
  static const shopeeTarget = 10.0;

  /// Mục tiêu TikTok VN: LDR < 4%, SFCR < 2,5%; trễ mốc nhận hàng 5% (chẩn
  /// đoán của SmartOmni).
  static const tiktokLdrTarget = 4.0;
  static const tiktokSfcrTarget = 2.5;
  static const tiktokCollectionTarget = 5.0;

  /// 0 điểm: ổn; 1–2: chú ý; từ 3 (bắt đầu bị hạn chế đặc quyền): nguy cơ.
  static HealthTone? penaltyTone(int? points) {
    if (points == null) return null;
    if (points <= 0) return HealthTone.healthy;
    if (points <= 2) return HealthTone.warning;
    return HealthTone.danger;
  }

  /// ≥ mục tiêu: nguy cơ; ≥ 60% mục tiêu: chú ý.
  static HealthTone? rateTone(double? value, double? target) {
    if (value == null || value.isNaN) return null;
    final limit = (target == null || target == 0) ? shopeeTarget : target;
    if (value >= limit) return HealthTone.danger;
    if (value >= limit * 0.6) return HealthTone.warning;
    return HealthTone.healthy;
  }

  /// Độ dài thanh tỷ lệ (0…1) như web: `giá trị × 5%`, tối thiểu 3% khi > 0.
  static double barFraction(double? value) {
    final v = value ?? 0;
    if (v <= 0) return 0;
    return (v * 5).clamp(3, 100) / 100;
  }

  /// Các chỉ số đọc được của [h] (bỏ chỉ số sàn chưa có dữ liệu), mục cần
  /// chú ý lên đầu: nguy cơ → chú ý → ổn, cùng mức giữ thứ tự của web.
  static List<HealthReading> readings(ShopHealth h) {
    final out = <HealthReading>[];
    void add(HealthCheck c, HealthTone? t) {
      if (t != null) out.add(HealthReading(c, t));
    }

    if (h.shopee case final s? when s.available) {
      add(HealthCheck.shopeePenalty, penaltyTone(s.penaltyPoints));
      add(
        HealthCheck.shopeeLsr,
        rateTone(s.lsr?.current, s.lsr?.target ?? shopeeTarget),
      );
      add(
        HealthCheck.shopeeNfr,
        rateTone(s.nfr?.current, s.nfr?.target ?? shopeeTarget),
      );
    }
    if (h.tiktok case final t? when t.available) {
      add(HealthCheck.tiktokLdr, rateTone(t.estimatedLdr, tiktokLdrTarget));
      if (t.sfcrEstimated) {
        add(
          HealthCheck.tiktokSfcr,
          rateTone(t.estimatedSfcr, tiktokSfcrTarget),
        );
      }
      if (t.collectionEstimated) {
        add(
          HealthCheck.tiktokCollection,
          rateTone(t.collectionDelayRate, tiktokCollectionTarget),
        );
      }
    }
    add(
      HealthCheck.dueSoon,
      h.totalDueSoon > 0 ? HealthTone.warning : HealthTone.healthy,
    );
    return severityOrder(out);
  }

  /// Sắp ổn định theo mức: nguy cơ trước, rồi chú ý, rồi ổn.
  static List<HealthReading> severityOrder(List<HealthReading> list) {
    int rank(HealthTone t) => switch (t) {
      HealthTone.danger => 0,
      HealthTone.warning => 1,
      HealthTone.healthy => 2,
    };
    final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])];
    indexed.sort((a, b) {
      final r = rank(a.$2.tone).compareTo(rank(b.$2.tone));
      return r != 0 ? r : a.$1.compareTo(b.$1);
    });
    return [for (final (_, r) in indexed) r];
  }

  /// Thẻ sàn nào có mục nặng hơn thì lên trước (`true`: TikTok trước).
  static bool tiktokFirst(List<HealthReading> readings) {
    int worst(bool Function(HealthCheck) of) {
      var w = 3;
      for (final r in readings.where((r) => of(r.check))) {
        final rank = switch (r.tone) {
          HealthTone.danger => 0,
          HealthTone.warning => 1,
          HealthTone.healthy => 2,
        };
        if (rank < w) w = rank;
      }
      return w;
    }

    bool isTiktok(HealthCheck c) => c.name.startsWith('tiktok');
    bool isShopee(HealthCheck c) => c.name.startsWith('shopee');
    return worst(isTiktok) < worst(isShopee);
  }
}

abstract interface class ShopHealthRepository {
  Future<ShopHealth> fetch();
}

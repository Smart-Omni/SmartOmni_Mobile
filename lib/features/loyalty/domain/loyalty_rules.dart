/// Quy tắc điểm và hạng của SmartOmni (docs/project-context.md của backend),
/// khớp `LoyaltyTierCalculator` và `LoyaltyCustomerService` của BE `e808fca`:
/// Standard < 500, Gold >= 500, Platinum >= 1.000, Diamond >= 1.500;
/// 1 điểm cho mỗi 1.000 ₫ (làm tròn xuống).
///
/// Đặt logic ở đây (không nằm trong UI) để dễ viết unit test.
/// Backend là nơi quyết định cuối cùng; app dùng các hàm này để hiển thị
/// trước cho khách (vd: "đơn này sẽ được ~520 điểm").
library;

import '../../../l10n/l10n.dart';

enum LoyaltyTier {
  standard('Standard', 0),
  gold('Gold', 500),
  platinum('Platinum', 1000),
  diamond('Diamond', 1500);

  const LoyaltyTier(this.label, this.minPoints);

  final String label;

  /// Số điểm tích lũy tối thiểu để đạt hạng.
  final int minPoints;

  /// Đọc `tier` / `nextTier` của BE (`LoyaltyTierCalculator`: "Standard",
  /// "Gold", "Platinum", "Diamond"; không phân biệt hoa thường; "Silver" là
  /// tên cũ của Gold). Shop cấu hình mốc riêng thì BE trả tên mốc (tên tự
  /// đặt): tên lạ, `null` hay chuỗi rỗng trả `null`. Tên để hiện lấy ở
  /// [LoyaltySummary.tierLabel], hàm này chỉ chọn màu huy hiệu.
  static LoyaltyTier? fromBackend(Object? value) {
    final name = value?.toString().trim().toLowerCase();
    if (name == null || name.isEmpty) return null;
    if (name == 'silver') return LoyaltyTier.gold;
    for (final t in LoyaltyTier.values) {
      if (t.label.toLowerCase() == name) return t;
    }
    return null;
  }

  /// Hạng kế tiếp, `null` nếu đã là hạng cao nhất.
  LoyaltyTier? get next => index + 1 < LoyaltyTier.values.length
      ? LoyaltyTier.values[index + 1]
      : null;
}

class LoyaltyRules {
  const LoyaltyRules._();

  /// Đơn chỉ được claim sau 15 ngày kể từ khi sàn xác nhận hoàn tất.
  static const claimWaitingPeriod = Duration(days: 15);

  /// 1 điểm cho mỗi 1.000 ₫ tiền hàng thực trả (sau giảm giá,
  /// KHÔNG tính phí vận chuyển và thuế), làm tròn xuống.
  static int pointsForAmount(num amountPaidVnd) {
    if (amountPaidVnd <= 0) return 0;
    return amountPaidVnd ~/ 1000;
  }

  /// Hạng theo tổng điểm tích lũy. Điểm không hết hạn, không bị trừ khi đổi thưởng.
  static LoyaltyTier tierFor(int totalPoints) {
    var tier = LoyaltyTier.standard;
    for (final t in LoyaltyTier.values) {
      if (totalPoints >= t.minPoints) tier = t;
    }
    return tier;
  }

  /// Số điểm còn thiếu để lên hạng kế tiếp (0 nếu đã hạng cao nhất).
  static int pointsToNextTier(int totalPoints) {
    final next = tierFor(totalPoints).next;
    return next == null ? 0 : next.minPoints - totalPoints;
  }

  /// Tiến độ 3 nấc trên thẻ hạng (C-20): Standard → Gold, Gold →
  /// Platinum, Platinum → Diamond; mỗi nấc từ 0 đến 1.
  static List<double> tierSegments(int totalPoints) => [
    for (final tier in LoyaltyTier.values.skip(1))
      ((totalPoints - LoyaltyTier.values[tier.index - 1].minPoints) /
              (tier.minPoints - LoyaltyTier.values[tier.index - 1].minPoints))
          .clamp(0.0, 1.0),
  ];

  /// Thời điểm sớm nhất đơn được claim.
  static DateTime claimableFrom(DateTime completedAt) =>
      completedAt.add(claimWaitingPeriod);

  /// Kiểm tra điều kiện thời gian để claim đơn.
  static ClaimEligibility checkEligibility({
    required DateTime? completedAt,
    required bool alreadyClaimed,
    DateTime? now,
  }) {
    if (alreadyClaimed) return ClaimEligibility.alreadyClaimed;
    if (completedAt == null) return ClaimEligibility.notCompleted;
    final current = now ?? DateTime.now();
    if (current.isBefore(claimableFrom(completedAt))) {
      return ClaimEligibility.tooEarly;
    }
    return ClaimEligibility.eligible;
  }
}

enum ClaimEligibility {
  eligible,
  notCompleted,
  tooEarly,
  alreadyClaimed,
  notFound,

  /// Mã đơn có ở nhiều sàn, cần chọn sàn (BE `PLATFORM_REQUIRED`).
  platformRequired,

  /// BE đang đồng bộ đơn từ sàn (`ORDER_SYNCING`), thử lại sau ít phút.
  syncing,

  /// Thử sai quá nhiều lần, tạm khóa claim (backend quyết định ngưỡng).
  tooManyAttempts;

  /// Câu ngắn theo ngôn ngữ đang dùng.
  String get message => switch (this) {
    eligible => appL10n.claimEligible,
    notCompleted => appL10n.claimNotCompleted,
    tooEarly => appL10n.claimTooEarly,
    alreadyClaimed => appL10n.claimAlreadyClaimed,
    notFound => appL10n.claimNotFound,
    platformRequired => appL10n.claimPlatformRequired,
    syncing => appL10n.claimSyncing,
    tooManyAttempts => appL10n.claimTooManyAttempts,
  };
}

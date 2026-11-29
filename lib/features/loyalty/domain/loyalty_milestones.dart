import 'dart:math' as math;

import '../../../core/models/platform.dart';

/// Trạng thái phát voucher của một mốc (`reward.status` của BE: chữ thường
/// `pending` / `issued` / `failed`).
enum VoucherIssueStatus {
  issued,
  pending,
  failed,

  /// Giá trị BE mới hoặc thiếu: coi như đang xử lý.
  unknown;

  static VoucherIssueStatus fromBackend(Object? value) =>
      switch (value?.toString().trim().toLowerCase()) {
        'issued' => issued,
        'pending' => pending,
        'failed' => failed,
        _ => unknown,
      };
}

/// Yêu cầu nhận voucher gần nhất của khách ở một mốc
/// (`LoyaltyProfileDto.Reward`).
class MilestoneReward {
  const MilestoneReward({
    this.requestId,
    required this.status,
    this.code,
    this.failureReason,
  });

  final int? requestId;
  final VoucherIssueStatus status;

  /// Mã dùng trên sàn; chỉ có khi [status] là `issued`.
  final String? code;

  /// Lý do BE ghi khi [status] là `failed` (có thể là câu tiếng Anh của sàn).
  final String? failureReason;
}

/// Một voucher khách đã nhận (`LoyaltyRewardRequestDto` của
/// `GET /loyalty/me/vouchers`). Giữ cả voucher của mốc shop đã đóng, để khách
/// vẫn xem lại được mã.
class ReceivedVoucher {
  const ReceivedVoucher({
    this.id,
    this.campaignId,
    this.campaignName,
    this.discountPercent,
    required this.status,
    this.code,
    this.failureReason,
    this.issuedAt,
  });

  final int? id;
  final int? campaignId;

  /// Tên mốc / chiến dịch.
  final String? campaignName;
  final double? discountPercent;
  final VoucherIssueStatus status;

  /// Chỉ có khi [status] là `issued`.
  final String? code;
  final String? failureReason;
  final DateTime? issuedAt;
}

/// Khách làm được gì ở một mốc.
enum MilestoneAction {
  /// Chưa đủ điểm.
  locked,

  /// Đủ điểm, còn voucher, chưa nhận: nút "Nhận voucher".
  claimable,

  /// Đã bấm nhận, sàn đang tạo mã.
  pending,

  /// Đã có mã: hiện mã + "Sao chép".
  issued,

  /// Tạo mã lỗi: hiện lý do + "Thử lại".
  failed,

  /// Đủ điểm nhưng mốc đã hết voucher.
  soldOut,
}

/// Một mốc hạng của một sàn = một campaign của BE
/// (`LoyaltyProfileDto.Milestone`). Nhận voucher **không** trừ điểm, mỗi mốc
/// một lần.
class LoyaltyMilestone {
  const LoyaltyMilestone({
    required this.campaignId,
    required this.name,
    required this.requiredPoints,
    required this.discountPercent,
    required this.reached,
    required this.availableQuantity,
    this.reward,
  });

  final int campaignId;
  final String name;
  final int requiredPoints;
  final double discountPercent;
  final bool reached;

  /// Số voucher mốc này còn phát được.
  final int availableQuantity;
  final MilestoneReward? reward;

  MilestoneAction get action {
    final r = reward;
    if (r != null) {
      switch (r.status) {
        case VoucherIssueStatus.issued:
          return MilestoneAction.issued;
        case VoucherIssueStatus.pending:
        case VoucherIssueStatus.unknown:
          return MilestoneAction.pending;
        case VoucherIssueStatus.failed:
          // BE cho nhận lại sau khi lỗi (chỉ chặn pending / issued).
          return availableQuantity > 0
              ? MilestoneAction.failed
              : MilestoneAction.soldOut;
      }
    }
    if (!reached) return MilestoneAction.locked;
    if (availableQuantity <= 0) return MilestoneAction.soldOut;
    return MilestoneAction.claimable;
  }

  LoyaltyMilestone withReward(MilestoneReward? value) => LoyaltyMilestone(
    campaignId: campaignId,
    name: name,
    requiredPoints: requiredPoints,
    discountPercent: discountPercent,
    reached: reached,
    availableQuantity: availableQuantity,
    reward: value,
  );
}

/// Tiến độ của khách ở một sàn (`LoyaltyProfileDto.PlatformProgress`). Điểm
/// là một ví chung; mốc và % do shop đặt riêng cho từng sàn.
class PlatformProgress {
  const PlatformProgress({
    required this.platform,
    this.connectionId,
    this.shopName,
    this.currentTier,
    this.nextTier,
    this.nextTierThreshold,
    this.pointsToNextTier = 0,
    this.milestones = const [],
  });

  final Platform platform;
  final int? connectionId;
  final String? shopName;

  /// Tên mốc cao nhất đã đạt ở sàn này; `null` khi chưa đạt mốc nào.
  final String? currentTier;

  /// `null` khi đã đạt mốc cao nhất.
  final String? nextTier;
  final int? nextTierThreshold;
  final int pointsToNextTier;

  /// Sắp theo điểm tăng dần.
  final List<LoyaltyMilestone> milestones;

  /// Điểm của mốc cao nhất (cuối thanh tiến độ); 0 khi chưa có mốc.
  int get maxPoints =>
      milestones.fold(0, (m, e) => math.max(m, e.requiredPoints));

  /// Phần tô của thanh: `min(điểm / mốc cao nhất, 1)`.
  double fillFor(int points) =>
      maxPoints <= 0 ? 0 : (points / maxPoints).clamp(0, 1).toDouble();
}

/// Lý do BE từ chối `POST /loyalty/me/reward-requests`.
enum RewardFailureKind {
  /// `CAMPAIGN_QUOTA_EXHAUSTED`
  soldOut,

  /// `REWARD_ALREADY_REQUESTED`, `REWARD_RESERVATION_CONFLICT`
  alreadyRequested,

  /// `INSUFFICIENT_LOYALTY_POINTS`
  notEnoughPoints,

  /// `CAMPAIGN_INACTIVE`, `CAMPAIGN_NOT_FOUND`
  inactive,

  /// `CONNECTION_NOT_CONNECTED`
  disconnected,
}

class RewardFailure implements Exception {
  const RewardFailure(this.kind);

  final RewardFailureKind kind;

  @override
  String toString() => 'RewardFailure(${kind.name})';
}

import '../../../core/models/platform.dart';
import 'loyalty_milestones.dart';
import 'loyalty_rules.dart';

export 'loyalty_milestones.dart';

/// Một lần cộng điểm từ đơn đã claim.
class PointEntry {
  const PointEntry({
    required this.orderCode,
    this.platform,
    required this.points,
    this.claimedAt,
    this.amountPaid,
  });

  /// Mã đơn để hiện. BE (`LoyaltyClaimDto`) chưa có mã đơn trên sàn (lỗi L3)
  /// nên tạm là `Đơn #<orderId>` (id nội bộ).
  final String orderCode;

  /// Sàn của đơn; `null` khi BE chưa trả (lỗi L3): ẩn nhãn sàn.
  final Platform? platform;
  final int points;
  final DateTime? claimedAt;

  /// Tiền hàng được tính điểm (VND), `null` nếu không biết.
  final num? amountPaid;
}

/// Tổng quan điểm của khách.
///
/// BE (`GET /api/v1/loyalty/me`) tự tính hạng (mặc định Standard / Gold /
/// Platinum / Diamond, hoặc tên mốc shop cấu hình). Có `tier` thì hiện
/// ĐÚNG tên BE trả ([backendTierName], [backendNextTierName],
/// [backendPointsToNext]); chỉ khi BE thiếu `tier` (hoặc bản mock) mới tính
/// bằng [LoyaltyRules].
class LoyaltySummary {
  const LoyaltySummary({
    required this.totalPoints,
    required this.history,
    this.backendTierName,
    this.backendNextTierName,
    this.backendPointsToNext,
    this.platforms = const [],
    this.emailVerified = false,
    this.memberCode,
    this.contactConsent = false,
  });

  final int totalPoints;

  /// Khách đã xác minh email chưa (BE V39). Chưa thì BE chặn claim điểm và
  /// đổi voucher (403 `EMAIL_NOT_VERIFIED`). BE cũ không có trường -> `false`.
  final bool emailVerified;

  /// Mã thành viên tại cửa hàng đang xem; `null` khi BE chưa trả.
  final String? memberCode;

  /// Khách cho cửa hàng xem đủ email và SĐT.
  final bool contactConsent;
  final List<PointEntry> history;

  /// Mốc theo sàn (`platforms` của `/loyalty/me`, BE `ae83b09`). Chỉ có sàn
  /// đang kết nối và đã có mốc đang chạy; BE cũ không có trường này -> rỗng.
  final List<PlatformProgress> platforms;

  /// Tiến độ ở [platform]; `null` khi cửa hàng chưa đặt mốc cho sàn đó.
  PlatformProgress? progressFor(Platform platform) => platforms
      .where((p) => p.platform == platform && p.milestones.isNotEmpty)
      .firstOrNull;

  /// `tier` của BE, đã bỏ khoảng trắng; `null` khi BE không trả.
  final String? backendTierName;

  /// `nextTier` của BE; `null` = đang ở hạng cao nhất (chỉ có nghĩa khi có
  /// [backendTierName]).
  final String? backendNextTierName;

  /// `pointsToNextTier` của BE (chỉ dùng khi có [backendTierName]).
  final int? backendPointsToNext;

  bool get _fromBackend => backendTierName != null;

  /// Hạng chuẩn gần nhất, dùng để chọn màu huy hiệu. Tên BE lạ (mốc shop tự
  /// đặt) thì lấy hạng chuẩn theo điểm.
  LoyaltyTier get tier =>
      LoyaltyTier.fromBackend(backendTierName) ??
      LoyaltyRules.tierFor(totalPoints);

  /// Tên hạng để hiện: đúng chuỗi BE trả, thiếu thì tự tính.
  String get tierLabel => backendTierName ?? tier.label;

  /// Tên hạng kế tiếp; `null` nếu đã hạng cao nhất.
  String? get nextTierLabel =>
      _fromBackend ? backendNextTierName : tier.next?.label;

  int get pointsToNext => _fromBackend && backendPointsToNext != null
      ? backendPointsToNext!
      : LoyaltyRules.pointsToNextTier(totalPoints);
}

/// Kết quả claim thành công (thẻ kết quả C-30).
class ClaimResult {
  const ClaimResult({
    required this.orderCode,
    required this.platform,
    required this.amountPaid,
    required this.points,
    required this.pointsBefore,
    required this.claimedAt,
  });

  final String orderCode;
  final Platform platform;

  /// Tiền hàng thực trả (VND), căn cứ tính điểm; `null` khi BE không trả
  /// (ẩn dòng "Đã thanh toán").
  final num? amountPaid;
  final int points;

  /// Điểm trước khi claim; `null` khi không đọc lại được tổng điểm sau claim
  /// (BE thật: `GET /loyalty/me` lỗi), khi đó ẩn dòng "Điểm" và "lên hạng".
  final int? pointsBefore;
  final DateTime claimedAt;

  int? get pointsAfter => pointsBefore == null ? null : pointsBefore! + points;

  LoyaltyTier? get tierBefore =>
      pointsBefore == null ? null : LoyaltyRules.tierFor(pointsBefore!);

  LoyaltyTier? get tierAfter =>
      pointsAfter == null ? null : LoyaltyRules.tierFor(pointsAfter!);

  bool get tieredUp =>
      tierBefore != null && tierAfter!.index > tierBefore!.index;
}

/// Claim không hợp lệ, kèm dữ liệu để báo cụ thể (ngày được claim, ngày đã
/// claim, thời gian còn khóa).
class ClaimFailure implements Exception {
  const ClaimFailure(
    this.kind, {
    this.completedAt,
    this.eligibleFrom,
    this.claimedAt,
    this.retryAfter,
  }) : assert(kind != ClaimEligibility.eligible);

  final ClaimEligibility kind;

  /// [ClaimEligibility.tooEarly]: ngày sàn xác nhận hoàn tất.
  final DateTime? completedAt;

  /// [ClaimEligibility.tooEarly]: ngày đủ điều kiện BE báo (đọc từ message
  /// hoặc body lỗi `ORDER_NOT_ELIGIBLE_YET`); có thì ưu tiên hơn ngày tự tính.
  final DateTime? eligibleFrom;

  /// [ClaimEligibility.alreadyClaimed]: ngày đơn đã được claim.
  final DateTime? claimedAt;

  /// [ClaimEligibility.tooManyAttempts]: còn khóa bao lâu.
  final Duration? retryAfter;

  /// Ngày sớm nhất được claim (ca chưa đủ 15 ngày).
  DateTime? get claimableFrom =>
      eligibleFrom ??
      (completedAt == null ? null : LoyaltyRules.claimableFrom(completedAt!));

  @override
  String toString() => 'ClaimFailure(${kind.name})';
}

/// BE từ chối claim điểm / đổi voucher vì khách chưa xác minh email
/// (403 `EMAIL_NOT_VERIFIED`). UI mở sheet xác minh thay vì báo lỗi chung.
class EmailNotVerifiedFailure implements Exception {
  const EmailNotVerifiedFailure();

  static const code = 'EMAIL_NOT_VERIFIED';

  @override
  String toString() => 'EmailNotVerifiedFailure';
}

/// Điểm, voucher, claim của khách, tính riêng theo từng cửa hàng.
///
/// `tenantId` là cửa hàng đang xem (= tenant của phiên). BE lấy tenant từ
/// JWT: bản Remote bỏ qua tham số này và không gửi header `X-Tenant-Id`
/// (Nginx cũng xóa header đó). Giữ tham số để bản mock tách dữ liệu mẫu
/// giữa các cửa hàng. Xem cửa hàng khác = đổi token bằng switch-shop
/// (`AuthController.switchShop`), các provider đọc theo phiên tự tải lại.
///
/// Đã nối BE (`LoyaltyRemoteRepository`): [getSummary] (kèm mốc theo sàn),
/// [requestReward], [getVouchers], [claimOrder] (`POST /loyalty/claims` bằng mã đơn trên
/// sàn, BE `084b908`).
abstract class LoyaltyRepository {
  Future<LoyaltySummary> getSummary(int tenantId);

  /// Khách bấm "Nhận voucher" ở một mốc đã đạt. BE tạo mã bất đồng bộ: sau
  /// khi gọi, đọc lại [getSummary] tới khi `reward.status` hết `pending`.
  /// BE từ chối thì ném [RewardFailure]; lỗi khác ném `ApiException`.
  Future<void> requestReward({required int tenantId, required int campaignId});

  /// `GET /loyalty/me/vouchers`: mọi voucher khách đã nhận (mới trước cũ),
  /// kể cả của mốc shop đã đóng.
  Future<List<ReceivedVoucher>> getVouchers(int tenantId);

  /// Claim đơn: khách chọn shop (sàn) + nhập mã đơn.
  /// Không hợp lệ thì ném [ClaimFailure]; chưa xác minh email thì ném
  /// [EmailNotVerifiedFailure]; lỗi mạng thì ném `ApiException`.
  Future<ClaimResult> claimOrder({
    required int tenantId,
    required Platform platform,
    required String orderCode,
  });

  /// `POST /users/me/email-verification`: gửi mã 6 số về email của khách.
  Future<void> sendEmailCode();

  /// `POST /users/me/email-verification/confirm`. Sai / hết hạn thì ném
  /// `ApiException` mang câu báo của BE.
  Future<void> confirmEmail(String code);

  /// `PUT /loyalty/me/consent`: cho cửa hàng đang xem thấy email và SĐT.
  Future<void> setContactConsent({
    required int tenantId,
    required bool granted,
  });
}

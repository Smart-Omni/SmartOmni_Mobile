import '../../../core/models/platform.dart';
import '../../../core/utils/text_fold.dart';

/// Trạng thái yêu cầu nhận voucher mốc hạng (mã của BE, nhãn như web).
enum RewardStatus {
  pending,
  processing,
  issued,
  failed,
  rejected,
  other;

  static RewardStatus fromCode(String? code) => switch (code?.toUpperCase()) {
    'PENDING' => pending,
    'PROCESSING' => processing,
    'ISSUED' || 'SUCCESS' || 'FULFILLED' => issued,
    'FAILED' => failed,
    'REJECTED' => rejected,
    _ => other,
  };

  /// Web đếm "Đang chờ / xử lý".
  bool get waiting => this == pending || this == processing;
}

/// Một lần khách nhận voucher theo mốc hạng (`LoyaltyRewardRequestDto`).
class VoucherRequest {
  const VoucherRequest({
    required this.id,
    required this.campaignName,
    required this.status,
    this.statusCode,
    this.platform,
    this.shopName,
    this.customerId,
    this.discountPercent,
    this.code,
    this.failureReason,
    this.requestedAt,
    this.issuedAt,
  });

  final int id;

  /// Tên mốc / chiến dịch voucher khách đã đạt.
  final String campaignName;
  final RewardStatus status;
  final String? statusCode;

  /// `null`: sàn lạ hoặc thiếu.
  final Platform? platform;
  final String? shopName;
  final int? customerId;
  final double? discountPercent;

  /// Mã voucher đã cấp (chưa cấp thì `null`).
  final String? code;
  final String? failureReason;
  final DateTime? requestedAt;
  final DateTime? issuedAt;
}

/// BE trả `shopee`, `tiktok_shop` hoặc `tiktok-shop` (chữ thường).
Platform? rewardPlatform(String? raw) =>
    switch (raw?.toLowerCase().replaceAll('-', '_')) {
      'shopee' => Platform.shopee,
      'tiktok_shop' || 'tiktok' => Platform.tiktokShop,
      _ => null,
    };

class VoucherRequestRules {
  const VoucherRequestRules._();

  /// Lọc như web: trạng thái, sàn, tìm theo chiến dịch / mã khách / gian
  /// hàng / lý do lỗi / mã voucher (bỏ dấu). Mới yêu cầu trước.
  static List<VoucherRequest> filter(
    Iterable<VoucherRequest> all, {
    RewardStatus? status,
    Platform? platform,
    String query = '',
  }) {
    final q = foldVietnamese(query.trim());
    final out = [
      for (final r in all)
        if ((status == null || r.status == status) &&
            (platform == null || r.platform == platform) &&
            (q.isEmpty ||
                foldVietnamese(
                  '${r.campaignName} ${r.customerId ?? ''} '
                  '${r.shopName ?? ''} ${r.failureReason ?? ''} '
                  '${r.code ?? ''}',
                ).contains(q)))
          r,
    ];
    out.sort((a, b) {
      final at = a.requestedAt, bt = b.requestedAt;
      if (at == null || bt == null) return b.id.compareTo(a.id);
      return bt.compareTo(at);
    });
    return out;
  }
}

/// `GET /api/v1/loyalty/reward-requests` (Tenant Admin, Manager).
abstract interface class VoucherRequestRepository {
  Future<List<VoucherRequest>> list();
}

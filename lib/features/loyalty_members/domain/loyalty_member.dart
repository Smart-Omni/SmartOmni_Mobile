import '../../../core/models/platform.dart';
import '../../loyalty/domain/loyalty_rules.dart';
import '../../voucher_requests/domain/voucher_request.dart';

/// Một khách thành viên dưới góc nhìn cửa hàng (`LoyaltyMemberDto`).
///
/// [email] và [phone] BE đã che khi [contactConsent] là `false`: app hiện
/// đúng chuỗi BE trả, không tự che thêm hay bỏ che.
class LoyaltyMember {
  const LoyaltyMember({
    required this.customerId,
    this.memberCode,
    this.fullName,
    this.email,
    this.phone,
    this.emailVerified = false,
    this.contactConsent = false,
    this.joinedAt,
    this.totalPoints = 0,
    this.tierName,
    this.claimedOrders = 0,
    this.totalSpent = 0,
    this.lastClaimedAt,
  });

  final int customerId;
  final String? memberCode;
  final String? fullName;
  final String? email;
  final String? phone;
  final bool emailVerified;
  final bool contactConsent;
  final DateTime? joinedAt;
  final int totalPoints;

  /// Tên hạng BE trả (có thể là tên mốc shop tự đặt).
  final String? tierName;
  final int claimedOrders;
  final double totalSpent;
  final DateTime? lastClaimedAt;

  /// Màu huy hiệu hạng; tên lạ thì dùng màu Standard.
  LoyaltyTier get tier =>
      LoyaltyTier.fromBackend(tierName) ?? LoyaltyTier.standard;

  /// Tên để hiện: họ tên, không có thì mã thành viên, rồi mã khách.
  String get displayName => switch (fullName?.trim()) {
    final n? when n.isNotEmpty => n,
    _ => memberCode ?? '#$customerId',
  };
}

/// Số liệu cả cửa hàng, không phụ thuộc ô tìm kiếm.
class LoyaltyMemberSummary {
  const LoyaltyMemberSummary({
    this.members = 0,
    this.earned = 0,
    this.consented = 0,
  });

  final int members;
  final int earned;
  final int consented;
}

/// Một trang `GET /loyalty/customers`.
class LoyaltyMemberPage {
  const LoyaltyMemberPage({
    required this.items,
    this.page = 0,
    this.size = 20,
    this.totalElements = 0,
    this.totalPages = 0,
    this.summary = const LoyaltyMemberSummary(),
  });

  final List<LoyaltyMember> items;
  final int page;
  final int size;
  final int totalElements;
  final int totalPages;
  final LoyaltyMemberSummary summary;

  bool get hasMore => page + 1 < totalPages;
}

/// Một đơn khách đã tích điểm.
class ClaimedOrder {
  const ClaimedOrder({
    this.orderId,
    this.platform,
    this.platformCode,
    this.platformOrderId,
    this.amount,
    this.points = 0,
    this.claimedAt,
  });

  final int? orderId;
  final Platform? platform;

  /// Mã sàn BE trả, để hiện khi [platform] lạ.
  final String? platformCode;
  final String? platformOrderId;
  final double? amount;
  final int points;
  final DateTime? claimedAt;
}

/// Chi tiêu của khách trên một sàn.
class PlatformSpend {
  const PlatformSpend({
    this.platform,
    this.platformCode,
    this.orders = 0,
    this.amount = 0,
  });

  final Platform? platform;
  final String? platformCode;
  final int orders;
  final double amount;
}

/// `GET /loyalty/customers/{id}`.
class LoyaltyMemberDetail {
  const LoyaltyMemberDetail({
    required this.customer,
    this.orders = const [],
    this.spendByPlatform = const [],
    this.vouchers = const [],
  });

  final LoyaltyMember customer;
  final List<ClaimedOrder> orders;
  final List<PlatformSpend> spendByPlatform;
  final List<VoucherRequest> vouchers;
}

/// Khách hàng của cửa hàng (Tenant Admin, Manager).
abstract interface class LoyaltyMemberRepository {
  /// [query] tìm theo tên, mã thành viên, email, SĐT (BE chỉ tìm được liên
  /// hệ của khách đã đồng ý). [earned] `true`: chỉ khách đã tích điểm.
  Future<LoyaltyMemberPage> list({
    String query = '',
    bool earned = true,
    int page = 0,
    int size = 20,
  });

  Future<LoyaltyMemberDetail> detail(int customerId);
}

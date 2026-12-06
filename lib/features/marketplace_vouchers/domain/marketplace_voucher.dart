import '../../../core/utils/text_fold.dart';

/// Trạng thái voucher sàn (nhãn như web `voucherStatusLabel`).
enum VoucherStatus {
  ongoing,
  active,
  upcoming,
  expired,
  inactive,
  closed,
  other;

  static VoucherStatus fromCode(String? code) => switch (code?.toUpperCase()) {
    'ONGOING' => ongoing,
    'ACTIVE' => active,
    'UPCOMING' => upcoming,
    'EXPIRED' => expired,
    'INACTIVE' => inactive,
    'CLOSED' => closed,
    _ => other,
  };

  /// Đang dùng được (web đếm "Đang hoạt động" = ONGOING hoặc ACTIVE).
  bool get live => this == ongoing || this == active;
}

/// Bộ lọc trạng thái Shopee (BE lọc theo `?status=`).
enum ShopeeVoucherFilter {
  all('all'),
  ongoing('ongoing'),
  upcoming('upcoming'),
  expired('expired');

  const ShopeeVoucherFilter(this.code);

  final String code;
}

/// Voucher Shopee (`ShopeeVoucherDto`).
class ShopeeVoucher {
  const ShopeeVoucher({
    required this.id,
    required this.code,
    required this.name,
    required this.status,
    this.statusCode,
    this.percentOff = false,
    this.percentage,
    this.maxPrice,
    this.discountAmount,
    this.minBasketPrice,
    this.usageQuantity,
    this.currentUsage = 0,
    this.startTime,
    this.endTime,
    this.privateVoucher = false,
    this.loyalty = false,
  });

  final int id;
  final String code;
  final String name;
  final VoucherStatus status;

  /// Mã gốc của BE (hiện nguyên khi là trạng thái lạ).
  final String? statusCode;

  /// `rewardType = 2`: giảm theo %; ngược lại giảm số tiền cố định.
  final bool percentOff;
  final int? percentage;
  final double? maxPrice;
  final double? discountAmount;
  final double? minBasketPrice;
  final int? usageQuantity;
  final int currentUsage;
  final DateTime? startTime;
  final DateTime? endTime;
  final bool privateVoucher;

  /// Voucher riêng tư SmartOmni tạo cho khách hàng thân thiết.
  final bool loyalty;

  /// Chỉ kết thúc được voucher đang diễn ra (như web).
  bool get canEnd => status == VoucherStatus.ongoing;
}

/// Voucher TikTok Shop đã đồng bộ (`TiktokVoucherDto`).
class TiktokVoucher {
  const TiktokVoucher({
    required this.key,
    required this.title,
    required this.status,
    this.statusCode,
    this.code,
    this.percentOff = false,
    this.discountValue,
    this.maxDiscountAmount,
    this.minOrderAmount,
    this.usageLimit,
    this.redeemedCount = 0,
    this.startTime,
    this.endTime,
  });

  /// `id` của SmartOmni, thiếu thì `tiktokVoucherId`.
  final String key;
  final String title;
  final VoucherStatus status;
  final String? statusCode;
  final String? code;

  /// `discountType = PERCENT_OFF`.
  final bool percentOff;
  final double? discountValue;
  final double? maxDiscountAmount;
  final double? minOrderAmount;
  final int? usageLimit;
  final int redeemedCount;
  final DateTime? startTime;
  final DateTime? endTime;
}

/// Form "Tạo voucher Shopee" (`CreateShopeeVoucherRequest`).
class ShopeeVoucherDraft {
  const ShopeeVoucherDraft({
    required this.name,
    required this.code,
    required this.percentOff,
    required this.usageQuantity,
    required this.startTime,
    required this.endTime,
    this.percentage,
    this.maxPrice,
    this.discountAmount,
    this.minBasketPrice,
    this.isPublic = true,
  });

  final String name;
  final String code;
  final bool percentOff;
  final int? percentage;
  final double? maxPrice;
  final double? discountAmount;
  final double? minBasketPrice;
  final int usageQuantity;
  final bool isPublic;
  final DateTime startTime;
  final DateTime endTime;

  /// Body như web: chỉ gửi trường của loại giảm đang chọn, trường tùy chọn
  /// trống thì bỏ; thời gian ISO UTC.
  Map<String, Object?> toJson() => {
    'voucherName': name.trim(),
    'voucherCode': code.trim().toUpperCase(),
    'rewardType': percentOff ? 2 : 1,
    if (percentOff) ...{
      'percentage': percentage,
      'maxPrice': ?maxPrice,
    } else
      'discountAmount': discountAmount,
    'minBasketPrice': ?minBasketPrice,
    'usageQuantity': usageQuantity,
    'visibility': isPublic ? 'public' : 'private',
    'startTime': startTime.toUtc().toIso8601String(),
    'endTime': endTime.toUtc().toIso8601String(),
  };
}

enum VoucherFormError {
  noName,
  nameTooLong,
  badCode,
  badPercentage,
  badAmount,
  badMaxPrice,
  badMinBasket,
  badUsage,
  endBeforeStart,
}

class VoucherRules {
  const VoucherRules._();

  static final _code = RegExp(r'^[A-Z0-9]{1,5}$');

  /// Số nguyên không âm từ ô nhập (bỏ dấu chấm / phẩy ngăn nghìn).
  static int? whole(String text) {
    final t = text.trim().replaceAll(RegExp(r'[.,\s]'), '');
    return t.isEmpty ? null : int.tryParse(t);
  }

  /// Kiểm form như web (tên, mã 1–5 chữ/số, kết thúc sau bắt đầu) cộng các
  /// giới hạn `min`/`max` của ô nhập web.
  static Set<VoucherFormError> validate({
    required String name,
    required String code,
    required bool percentOff,
    required String percentage,
    required String maxPrice,
    required String amount,
    required String minBasket,
    required String usage,
    required DateTime start,
    required DateTime end,
  }) {
    final pct = whole(percentage);
    final amt = whole(amount);
    final cap = whole(maxPrice);
    final min = whole(minBasket);
    final use = whole(usage);
    return {
      if (name.trim().isEmpty) VoucherFormError.noName,
      if (name.trim().length > 100) VoucherFormError.nameTooLong,
      if (!_code.hasMatch(code.trim().toUpperCase())) VoucherFormError.badCode,
      if (percentOff && (pct == null || pct < 1 || pct > 100))
        VoucherFormError.badPercentage,
      if (percentOff && maxPrice.trim().isNotEmpty && cap == null)
        VoucherFormError.badMaxPrice,
      if (!percentOff && (amt == null || amt < 1000))
        VoucherFormError.badAmount,
      if (minBasket.trim().isNotEmpty && min == null)
        VoucherFormError.badMinBasket,
      if (use == null || use < 1) VoucherFormError.badUsage,
      if (!end.isAfter(start)) VoucherFormError.endBeforeStart,
    };
  }

  /// Tìm theo tên hoặc mã (bỏ dấu, không phân biệt hoa thường).
  static bool matches(String query, String name, String? code) {
    final q = foldVietnamese(query.trim());
    if (q.isEmpty) return true;
    return foldVietnamese('$name ${code ?? ''}').contains(q);
  }
}

/// `…/marketplace-connections/shopee/vouchers` (Tenant Admin, Manager).
abstract interface class ShopeeVoucherRepository {
  Future<List<ShopeeVoucher>> list(ShopeeVoucherFilter filter);
  Future<ShopeeVoucher> detail(int id);
  Future<ShopeeVoucher> create(ShopeeVoucherDraft draft);
  Future<ShopeeVoucher> end(int id);
}

/// `/api/v1/tiktok/vouchers` (Tenant Admin, Manager).
abstract interface class TiktokVoucherRepository {
  Future<List<TiktokVoucher>> list();

  /// Kéo voucher mới nhất từ TikTok Shop về, trả danh sách sau đồng bộ.
  Future<List<TiktokVoucher>> sync();
}

import '../../../core/auth/session.dart';
import '../../loyalty/domain/loyalty_rules.dart';

/// Cửa hàng khách đã tham gia (C-00). Một tài khoản khách dùng được ở mọi
/// cửa hàng; điểm và hạng tính riêng theo từng cửa hàng.
class CustomerShop {
  const CustomerShop({
    required this.tenantId,
    required this.code,
    required this.name,
    required this.points,
    this.tierName,
    this.logoUrl,
    this.locked = false,
  });

  final int tenantId;

  /// Mã cửa hàng = subdomain (chữ thường), vd. "shopdemo". Gửi BE khi chuyển
  /// cửa hàng; giao diện hiện [name], không hiện mã.
  final String code;
  final String name;
  final String? logoUrl;

  /// Điểm tích lũy của khách tại cửa hàng này.
  final int points;

  /// Tên hạng BE trả (mỗi cửa hàng tự cấu hình mốc, có thể là tên tự đặt).
  /// `null` = khách chưa có hạng ở cửa hàng này ("Chưa có hạng").
  final String? tierName;

  /// Cửa hàng đang bị tạm khóa: không chuyển sang được.
  final bool locked;

  /// Hạng để chọn màu huy hiệu: theo [tierName], tên lạ thì Standard.
  LoyaltyTier get tier =>
      LoyaltyTier.fromBackend(tierName) ?? LoyaltyTier.standard;
}

/// Thông tin cửa hàng khi xem trước theo mã (trước khi tham gia).
class ShopPreview {
  const ShopPreview({
    required this.code,
    required this.name,
    this.tenantId,
    this.logoUrl,
  });

  /// API công khai `by-subdomain` của BE không trả id; chỉ mock có.
  final int? tenantId;
  final String code;
  final String name;
  final String? logoUrl;
}

/// Chuẩn hóa mã cửa hàng khách nhập: bỏ dấu cách, viết thường (mã cửa hàng
/// là subdomain của BE, `^[a-z0-9-]{3,30}$`).
String normalizeShopCode(String input) =>
    input.replaceAll(RegExp(r'\s'), '').toLowerCase();

/// Khách đã tham gia cửa hàng có mã [code] chưa.
bool hasJoined(Iterable<CustomerShop> shops, String code) {
  final c = normalizeShopCode(code);
  return shops.any((s) => s.code == c);
}

/// Cửa hàng của khách: remote gọi BE thật, mock dùng dữ liệu mẫu.
abstract class CustomerShopRepository {
  /// `GET /api/v1/loyalty/me/shops`. Gọi được cả khi token chưa gắn cửa hàng.
  Future<List<CustomerShop>> listMyShops();

  /// `GET /api/v1/tenants/public/by-subdomain/{code}`. Không có thì ném
  /// `ApiException` loại `notFound`.
  Future<ShopPreview> previewShop(String code);

  /// Tham gia hoặc chuyển sang cửa hàng [code]: `POST /api/v1/auth/switch-shop`
  /// trả phiên mới mang tenant của cửa hàng đó (BE tự tạo membership nếu
  /// chưa có). [current]: phiên đang dùng (mock cần để dựng phiên mới).
  /// Lỗi: `STORE_NOT_FOUND` (404), `TENANT_LOCKED` (403).
  Future<Session> switchShop(String code, {required Session current});
}

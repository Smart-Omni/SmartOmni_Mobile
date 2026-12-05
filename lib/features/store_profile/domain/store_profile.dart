/// Cấu hình gian hàng (`StorefrontConfigDto` / `StorefrontConfigRequest`).
class StorefrontConfig {
  const StorefrontConfig({
    required this.storeName,
    this.logoUrl = '',
    this.bannerUrl = '',
    this.primaryColor = '',
    this.supportPhone = '',
    this.address = '',
  });

  final String storeName;
  final String logoUrl;
  final String bannerUrl;

  /// Mã màu `#RRGGBB` (hoặc `#RGB`); rỗng = chưa chọn.
  final String primaryColor;
  final String supportPhone;
  final String address;

  /// Body của PUT /api/v1/tenants/storefront. BE ghi đè **mọi** trường (kể
  /// cả `null`), nên luôn gửi đủ; trường bỏ trống gửi `null`.
  Map<String, Object?> toJson() {
    String? v(String s) => s.trim().isEmpty ? null : s.trim();
    return {
      'storeName': storeName.trim(),
      'logoUrl': v(logoUrl),
      'bannerUrl': v(bannerUrl),
      'primaryColor': v(primaryColor),
      'supportPhone': v(supportPhone),
      'address': v(address),
    };
  }
}

/// Hồ sơ cửa hàng (`TenantProfileResponse` của GET /api/v1/tenants/me).
class StoreProfile {
  const StoreProfile({
    required this.companyName,
    required this.subdomain,
    required this.storefront,
    this.planType,
    this.planName,
  });

  final String companyName;

  /// Mã cửa hàng; `''` khi BE không trả.
  final String subdomain;

  /// `planType` ("FREE" / "PRO").
  final String? planType;

  /// `features.planName`: tên gói đang dùng, ưu tiên hơn [planType].
  final String? planName;

  /// `storeName` rỗng thì đã thay bằng [companyName] (như web).
  final StorefrontConfig storefront;

  String? get plan => planName ?? planType;

  /// Link gian hàng cho khách: `https://<subdomain>.smartomni.ap.vn`.
  String? get storefrontUrl => StoreProfileRules.storefrontUrl(subdomain);
}

abstract class StoreProfileRepository {
  /// GET /api/v1/tenants/me.
  Future<StoreProfile> getProfile();

  /// PUT /api/v1/tenants/storefront; trả hồ sơ mới.
  Future<StoreProfile> updateStorefront(StorefrontConfig config);
}

/// Giới hạn ô nhập (theo form web `ApiStoreSettings`) và màu gợi ý.
abstract final class StoreProfileRules {
  static const maxStoreName = 100;
  static const maxImageUrl = 2000;
  static const maxSupportPhone = 40;
  static const maxAddress = 1000;

  /// Màu chính gợi ý (theo web, bỏ tím theo DESIGN.md).
  static const presetColors = [
    '#171717',
    '#234738',
    '#2563EB',
    '#DB2777',
    '#EA580C',
  ];

  static final _hex = RegExp(r'^#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6})$');

  static bool isHexColor(String value) => _hex.hasMatch(value.trim());

  /// `#RGB` / `#RRGGBB` -> ARGB (đặc); sai định dạng thì `null`.
  static int? argbOf(String value) {
    final v = value.trim();
    if (!isHexColor(v)) return null;
    var hex = v.substring(1);
    if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
    return 0xFF000000 | int.parse(hex, radix: 16);
  }

  static String? storefrontUrl(String subdomain) {
    final s = subdomain.trim();
    return s.isEmpty ? null : 'https://$s.smartomni.ap.vn';
  }
}

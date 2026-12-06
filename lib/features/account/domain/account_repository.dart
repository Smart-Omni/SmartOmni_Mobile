/// Hồ sơ người dùng đang đăng nhập (thẻ hồ sơ M-50, C-40).
class AccountProfile {
  const AccountProfile({
    required this.email,
    this.fullName,
    this.phone,
    this.avatar,
    this.storeName,
    this.planType,
  });

  final String email;
  final String? fullName;
  final String? phone;

  /// Link ảnh đại diện (`avatar` của `users/me`). BE không có API tải ảnh
  /// lên: người dùng dán link.
  final String? avatar;

  /// Tên cửa hàng của Merchant. `null` với khách hoặc khi không tải được.
  final String? storeName;

  /// Gói của cửa hàng (`planType` của `tenants/me`, vd. "PRO", "FREE").
  /// `null` khi chưa biết: khách, mock, `tenants/me` lỗi hoặc thiếu trường.
  final String? planType;

  /// `true` khi đã biết chắc cửa hàng không ở gói Pro.
  bool get isKnownNonPro {
    final plan = planType?.trim();
    return plan != null && plan.isNotEmpty && plan.toUpperCase() != 'PRO';
  }
}

abstract class AccountRepository {
  /// GET /api/v1/users/me (+ GET /api/v1/tenants/me khi có tenant).
  Future<AccountProfile> getProfile();

  /// PUT /api/v1/users/me `{ full_name, phone, avatar }`. Chuỗi rỗng xóa
  /// giá trị cũ (BE bỏ qua trường `null`, lưu chuỗi đã trim).
  Future<void> updateProfile(ProfileUpdate update);

  /// POST /api/v1/auth/change-password. Ném `ApiException` (vd. sai mật
  /// khẩu hiện tại) với `message` để hiện trong sheet.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  });
}

/// Dữ liệu form "Hồ sơ cá nhân" (đã trim).
class ProfileUpdate {
  ProfileUpdate({
    required String fullName,
    required String phone,
    required String avatar,
  }) : fullName = fullName.trim(),
       phone = phone.trim(),
       avatar = avatar.trim();

  final String fullName;
  final String phone;
  final String avatar;

  Map<String, Object?> toJson() => {
    'full_name': fullName,
    'phone': phone,
    'avatar': avatar,
  };
}

/// Giới hạn của `UpdateProfileRequest` (BE `@Size`).
abstract final class ProfileRules {
  static const maxFullName = 100;
  static const maxPhone = 50;
  static const maxAvatar = 500;
}

import 'input_formatters.dart';
import '../../l10n/l10n.dart';

/// Hàm kiểm tra dữ liệu form. Trả về `null` nếu hợp lệ, ngược lại trả thông báo lỗi.
///
/// Quy tắc khớp với validation của backend (LoginRequest, ResetPasswordRequest).
class Validators {
  const Validators._();

  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? required(String? value, {String? field}) {
    field ??= appL10n.valFieldDefault;
    if (value == null || value.trim().isEmpty) {
      return appL10n.valRequired(field);
    }
    return null;
  }

  static String? email(String? value) {
    final empty = required(value, field: 'Email');
    if (empty != null) return empty;
    if (!_emailRegex.hasMatch(value!.trim())) return appL10n.valEmailInvalid;
    return null;
  }

  /// Khớp `@Size(min = 6, max = 100)` của BE (ResetPasswordRequest,
  /// RegisterRequest, ChangePasswordRequest, CreateUserRequest).
  static String? newPassword(String? value) {
    final empty = required(value, field: appL10n.valPasswordField);
    if (empty != null) return empty;
    if (value!.length < 6 || value.length > 100) {
      return appL10n.valPasswordLength;
    }
    return null;
  }

  static final _subdomainRegex = RegExp(r'^[a-z0-9-]{3,30}$');

  /// Mã cửa hàng gửi BE làm subdomain (khớp `TenantOnboardingRequest`):
  /// đổi sang chữ thường rồi kiểm tra `^[a-z0-9-]{3,30}$`.
  static String? subdomain(String? value) {
    final empty = required(value, field: appL10n.valShopCodeField);
    if (empty != null) return empty;
    if (!_subdomainRegex.hasMatch(value!.trim().toLowerCase())) {
      return appL10n.valShopCodeFormat;
    }
    return null;
  }

  static final _phoneRegex = RegExp(r'^0\d{9}$');

  /// Số điện thoại Việt Nam: 10 số, bắt đầu bằng 0.
  static String? phone(String? value) {
    final empty = required(value, field: appL10n.valPhoneField);
    if (empty != null) return empty;
    if (!_phoneRegex.hasMatch(value!.trim())) {
      return appL10n.valPhoneFormat;
    }
    return null;
  }

  /// Ô "Nhập lại mật khẩu" phải giống [password].
  static String? confirmPassword(String? value, String password) {
    final empty = required(value, field: appL10n.valPasswordField);
    if (empty != null) return empty;
    if (value != password) return appL10n.valPasswordMismatch;
    return null;
  }

  /// Giá VND đã định dạng bằng `VndInputFormatter` ("159.000"), phải > 0.
  static String? positiveVnd(String? value, {String? field}) {
    field ??= appL10n.valPriceField;
    final empty = required(value, field: field);
    if (empty != null) return empty;
    final n = VndInputFormatter.parse(value!);
    if (n == null || n <= 0) {
      return appL10n.valGreaterThanZero(field);
    }
    return null;
  }

  /// Số nguyên >= 0, dùng cho đặt lại số lượng tồn kho
  /// (backend `adjust` nhận số lượng tồn MỚI, không phải số chênh lệch).
  static String? nonNegativeInt(String? value, {String? field}) {
    field ??= appL10n.valQuantityField;
    final empty = required(value, field: field);
    if (empty != null) return empty;
    final n = int.tryParse(value!.trim());
    if (n == null || n < 0) {
      return appL10n.valWholeNonNegative(field);
    }
    return null;
  }

  /// Không quá [max] ký tự (sau khi trim). Rỗng thì hợp lệ.
  static String? maxLength(String? value, int max) {
    if ((value ?? '').trim().length > max) return appL10n.valMaxLength(max);
    return null;
  }

  /// Link ảnh không bắt buộc: rỗng hợp lệ; có thì phải `http(s)://…` và
  /// không quá [max] ký tự.
  static String? optionalHttpUrl(String? value, {int? max}) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return null;
    if (max != null && v.length > max) return appL10n.valMaxLength(max);
    if (!isHttpUrl(v)) return appL10n.valUrlInvalid;
    return null;
  }

  /// `true` khi [value] là link `http`/`https` có tên miền.
  static bool isHttpUrl(String? value) {
    final uri = Uri.tryParse((value ?? '').trim());
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }
}

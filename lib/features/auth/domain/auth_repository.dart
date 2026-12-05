import '../../../core/auth/session.dart';

/// Hợp đồng (interface) cho chức năng xác thực.
///
/// Có 2 cài đặt:
/// - `AuthRemoteRepository`: gọi API thật `/api/v1/auth/*`.
/// - `AuthMockRepository`: dữ liệu giả, có sẵn tài khoản demo cho cả 3 role.
abstract class AuthRepository {
  /// POST /api/v1/auth/login. [subdomain] (tùy chọn, chỉ có ý nghĩa với
  /// khách): cửa hàng muốn vào; BE cấp token mang tenant đó. Không gửi thì
  /// khách chỉ có một cửa hàng được gắn cửa hàng đó, còn lại token chưa có
  /// cửa hàng. Lỗi cửa hàng: `STORE_NOT_FOUND` (404), `TENANT_LOCKED` (403).
  Future<Session> login({
    required String email,
    required String password,
    String? subdomain,
  });

  /// POST /api/v1/auth/switch-shop `{ subdomain }` (chỉ khách): tham gia
  /// hoặc chuyển sang cửa hàng [subdomain], trả phiên mới mang tenant của
  /// cửa hàng đó (BE tạo membership nếu chưa có). [current]: phiên đang dùng
  /// (mock cần để dựng phiên mới). Lỗi: `STORE_NOT_FOUND` (404),
  /// `TENANT_LOCKED` (403).
  Future<Session> switchShop(String subdomain, {required Session current});

  /// POST /api/v1/auth/logout. BE đọc access token ở header `Authorization`
  /// (đưa vào blacklist) và từ đó xóa refresh token của user. [accessToken]:
  /// gửi token này thay cho token đang lưu (vd. phiên vừa nhận nhưng chưa lưu).
  Future<void> logout({String? accessToken});

  /// POST /api/v1/auth/forgot-password
  Future<void> forgotPassword(String email);

  /// POST /api/v1/auth/reset-password
  Future<void> resetPassword({
    required String token,
    required String newPassword,
    required String confirmPassword,
  });
}

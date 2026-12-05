import 'package:dio/dio.dart';

import '../../../core/auth/jwt_decoder.dart';
import '../../../core/auth/session.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../l10n/l10n.dart';
import '../domain/auth_repository.dart';

/// Đọc `AuthResponse` của BE (login, register, refresh), tên trường snake_case:
/// `{ access_token, refresh_token, token_type, expires_in, user_info: { id,
/// email, full_name, phone, avatar, role, tenant_id, subdomain } }`.
Session sessionFromAuthResponse(JsonMap json) {
  final token = json['access_token'] as String;
  final info = json['user_info'] as JsonMap? ?? const {};
  return Session(
    accessToken: token,
    refreshToken: json['refresh_token'] as String?,
    userId: Json.asInt(info['id']) ?? 0,
    role: UserRole.fromBackend(info['role'] as String?),
    tenantId: Json.asInt(info['tenant_id']),
    subdomain: Session.subdomainOf(info['subdomain'], token),
    email: info['email'] as String?,
    fullName: info['full_name'] as String?,
    expiresAt: JwtDecoder.expiry(token),
  );
}

/// Gọi API thật của Auth Service (đường dẫn ở [ApiPaths]).
class AuthRemoteRepository implements AuthRepository {
  AuthRemoteRepository(this._dio);

  final Dio _dio;

  @override
  Future<Session> login({
    required String email,
    required String password,
    String? subdomain,
  }) async {
    try {
      final res = await _dio.post<Object?>(
        ApiPaths.login,
        data: {'email': email, 'password': password, 'subdomain': ?subdomain},
      );
      return unwrapResponse<Session>(
        res.data,
        (data) => sessionFromAuthResponse(data! as JsonMap),
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<Session> switchShop(
    String subdomain, {
    required Session current,
  }) async {
    try {
      final res = await _dio.post<Object?>(
        ApiPaths.switchShop,
        data: {'subdomain': subdomain.trim().toLowerCase()},
      );
      return unwrapResponse<Session>(
        res.data,
        (data) => sessionFromAuthResponse(data! as JsonMap),
      );
    } on DioException catch (e) {
      final error = ApiException.fromDio(e);
      throw switch (error.code) {
        'STORE_NOT_FOUND' => ApiException(
          type: ApiErrorType.notFound,
          message: appL10n.registerErrShopNotFound,
          statusCode: error.statusCode,
          code: error.code,
        ),
        'TENANT_LOCKED' => ApiException(
          type: ApiErrorType.forbidden,
          message: appL10n.shopLockedError,
          statusCode: error.statusCode,
          code: error.code,
        ),
        _ => error,
      };
    }
  }

  @override
  Future<void> logout({String? accessToken}) async {
    try {
      await _dio.post<Object?>(
        ApiPaths.logout,
        options: accessToken == null
            ? null
            : Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
    } on DioException {
      // Dù gọi logout lỗi, app vẫn xóa token ở máy.
    }
  }

  @override
  Future<void> forgotPassword(String email) async {
    try {
      await _dio.post<Object?>(ApiPaths.forgotPassword, data: {'email': email});
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<void> resetPassword({
    required String token,
    required String newPassword,
    required String confirmPassword,
  }) async {
    try {
      await _dio.post<Object?>(
        ApiPaths.resetPassword,
        data: {
          'token': token,
          'new_password': newPassword,
          'confirm_password': confirmPassword,
        },
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}

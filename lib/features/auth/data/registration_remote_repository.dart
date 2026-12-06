import 'package:dio/dio.dart';

import '../../../core/auth/session.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../domain/registration.dart';
import 'auth_remote_repository.dart';
import '../../../l10n/l10n.dart';

/// `POST /api/v1/auth/register` (`RegisterRequest` của BE). BE trả
/// `AuthResponse` ngay, không có bước OTP. `subdomain` không bắt buộc: có
/// thì BE gắn khách vào cửa hàng đó (sai mã: 404 `STORE_NOT_FOUND`), không
/// có thì token chưa gắn cửa hàng.
class RegistrationRemoteRepository implements RegistrationRepository {
  RegistrationRemoteRepository(this._dio);

  final Dio _dio;

  @override
  Future<Session?> register(RegistrationRequest request) async {
    final subdomain = request.shopCode?.trim().toLowerCase() ?? '';
    try {
      final res = await _dio.post<Object?>(
        ApiPaths.register,
        data: {
          'email': request.email.trim(),
          'password': request.password,
          'full_name': request.fullName.trim(),
          'phone': request.phone.trim(),
          if (subdomain.isNotEmpty) 'subdomain': subdomain,
        },
      );
      return unwrapResponse<Session>(
        res.data,
        (data) => sessionFromAuthResponse(data! as JsonMap),
      );
    } on DioException catch (e) {
      final error = ApiException.fromDio(e);
      final taken =
          error.statusCode == 409 || error.code == 'EMAIL_ALREADY_EXISTS';
      throw taken
          ? RegisterFailure(
              RegisterFailureKind.emailTaken,
              appL10n.registerErrEmailTaken,
            )
          : error.code == 'STORE_NOT_FOUND'
          ? RegisterFailure(RegisterFailureKind.shopNotFound, error.message)
          : RegisterFailure(RegisterFailureKind.other, error.message);
    }
  }

  @override
  Future<void> resendOtp(String email) =>
      throw UnsupportedError('BE không có bước OTP');

  @override
  Future<Session> verifyEmail({required String email, required String otp}) =>
      throw UnsupportedError('BE không có bước OTP');
}

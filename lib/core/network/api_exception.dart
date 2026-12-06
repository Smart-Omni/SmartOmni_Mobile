import 'package:dio/dio.dart';

import '../../l10n/l10n.dart';

/// Loại lỗi để UI hiển thị thông báo phù hợp.
enum ApiErrorType {
  network, // Không có mạng / không kết nối được server
  timeout,
  unauthorized, // 401 - token hết hạn hoặc sai
  forbidden, // 403 - không đủ quyền / tài khoản bị khóa
  notFound, // 404
  validation, // 400 - dữ liệu gửi lên không hợp lệ
  server, // 5xx
  unknown,
}

/// Lỗi thống nhất cho toàn app. Repository luôn ném [ApiException],
/// UI không cần biết tới Dio.
class ApiException implements Exception {
  const ApiException({
    required this.type,
    required this.message,
    this.statusCode,
    this.code,
  });

  final ApiErrorType type;

  /// Thông điệp hiển thị cho người dùng. Ưu tiên `message` backend trả về.
  final String message;
  final int? statusCode;

  /// Mã lỗi nghiệp vụ nếu backend gửi kèm (`errorCode`), vd. `ACCOUNT_TEMP_LOCKED`.
  final String? code;

  /// 403 của BE khi tài khoản nhân viên chưa thuộc cửa hàng nào (`tenantId`
  /// null) gọi API dữ liệu của cửa hàng. BE `d26b2b8` (V29) đổi mã thành
  /// `MANAGER_NO_TENANT`; giữ mã cũ `STAFF_NO_TENANT` để tương thích.
  static const managerNoTenantCode = 'MANAGER_NO_TENANT';
  static const staffNoTenantCode = 'STAFF_NO_TENANT';

  /// `true` nếu [code] là một trong hai mã "nhân viên chưa thuộc cửa hàng".
  static bool isNoTenantCode(String? code) =>
      code == managerNoTenantCode || code == staffNoTenantCode;

  /// Câu hiện cho [staffNoTenantCode] (từ `app_vi.arb`; mọi thông điệp của
  /// [ApiException] đều tiếng Việt).
  static String get staffNoTenantMessage => appL10n.staffNoTenant;

  /// Chuyển [DioException] thành [ApiException].
  ///
  /// Backend trả lỗi dạng: `{ "success": false, "message": "...", "timestamp": "..." }`.
  factory ApiException.fromDio(DioException e) {
    final status = e.response?.statusCode;
    final serverMessage = _extractMessage(e.response?.data);

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException(
          type: ApiErrorType.timeout,
          message: appL10n.errTimeout,
        );
      case DioExceptionType.connectionError:
        return ApiException(
          type: ApiErrorType.network,
          message: appL10n.errNetwork,
        );
      case DioExceptionType.badResponse:
        final code = _extractCode(e.response?.data);
        return ApiException(
          type: _typeForStatus(status),
          message: isNoTenantCode(code)
              ? staffNoTenantMessage
              : serverMessage ?? _defaultMessageForStatus(status),
          statusCode: status,
          code: code,
        );
      default: // cancel, badCertificate, unknown, ...
        if (e.error is ApiException) return e.error! as ApiException;
        return ApiException(
          type: ApiErrorType.unknown,
          message: serverMessage ?? appL10n.errGeneric,
          statusCode: status,
        );
    }
  }

  static String? _extractMessage(Object? data) {
    if (data is Map<String, dynamic>) {
      final msg = data['message'];
      if (msg is String && msg.isNotEmpty) return msg;
    }
    return null;
  }

  static String? _extractCode(Object? data) {
    if (data is Map<String, dynamic>) {
      final code = data['errorCode'] ?? data['code'];
      if (code is String && code.isNotEmpty) return code;
    }
    return null;
  }

  static ApiErrorType _typeForStatus(int? status) {
    if (status == null) return ApiErrorType.unknown;
    if (status == 400 || status == 422) return ApiErrorType.validation;
    if (status == 401) return ApiErrorType.unauthorized;
    if (status == 403) return ApiErrorType.forbidden;
    if (status == 404) return ApiErrorType.notFound;
    if (status >= 500) return ApiErrorType.server;
    return ApiErrorType.unknown;
  }

  static String _defaultMessageForStatus(int? status) {
    return switch (_typeForStatus(status)) {
      ApiErrorType.unauthorized => appL10n.errSessionExpired,
      ApiErrorType.forbidden => appL10n.errForbidden,
      ApiErrorType.notFound => appL10n.errNotFound,
      ApiErrorType.validation => appL10n.errInvalidData,
      ApiErrorType.server => appL10n.errServer,
      _ => appL10n.errGeneric,
    };
  }

  @override
  String toString() => 'ApiException($type, $statusCode): $message';
}

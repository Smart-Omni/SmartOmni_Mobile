import 'package:dio/dio.dart';

import '../../../core/auth/session.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../../../l10n/l10n.dart';
import '../../auth/data/auth_mock_repository.dart';
import '../../auth/data/auth_remote_repository.dart';
import '../domain/invitation.dart';

ApiException _sessionChanged() => ApiException(
  type: ApiErrorType.unauthorized,
  message: appL10n.myInvSessionChanged,
);

/// `/api/v1/users/me/invitations` của `ManagerInvitationController` (mọi
/// tài khoản đã đăng nhập; Manager chưa thuộc cửa hàng dùng được).
class MyInvitationRemoteRepository implements MyInvitationRepository {
  MyInvitationRemoteRepository(this._dio, {TokenRefresher? refresher})
    : _refresher = refresher;

  final Dio _dio;
  final TokenRefresher? _refresher;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<List<ManagerInvitation>> list() => _guard(() async {
    final res = await _dio.get<Object?>(ApiPaths.myInvitations);
    return unwrapResponse(
      res.data,
      (data) => [
        if (data case final List<Object?> l)
          for (final j in l.whereType<JsonMap>()) ManagerInvitation.fromJson(j),
      ],
    );
  });

  /// BE trả `AuthResponse` (snake_case như login). Như web: phiên mới phải
  /// cùng tài khoản đang đăng nhập.
  @override
  Future<Session> accept(int id, {required Session current}) =>
      _guard(() async {
        final res = await _dio.post<Object?>(ApiPaths.myInvitationAccept(id));
        final session = unwrapResponse(
          res.data,
          (data) => sessionFromAuthResponse(data! as JsonMap),
        );
        if (session.userId != current.userId) throw _sessionChanged();
        return session;
      });

  @override
  Future<void> decline(int id) => _guard(() async {
    final res = await _dio.post<Object?>(ApiPaths.myInvitationDecline(id));
    unwrapResponse(res.data, (_) {});
  });

  /// `POST /auth/refresh` (như web 15/12): token mới đọc lại tenant từ DB.
  /// Lỗi tạm (mạng, 5xx) ném [ApiException] để màn báo, không đăng xuất.
  @override
  Future<Session?> refreshSession({required Session current}) async {
    final refresher = _refresher;
    if (refresher == null) return current;
    final String? access;
    try {
      access = await refresher.refresh();
    } on TemporaryRefreshFailure catch (e) {
      throw switch (e.cause) {
        final DioException d => ApiException.fromDio(d),
        final ApiException a => a,
        _ => ApiException(
          type: ApiErrorType.unknown,
          message: appL10n.errRequestFailed,
        ),
      };
    }
    if (access == null) return null;
    final session = Session.fromToken(
      access,
      refreshToken: await refresher.storage.readRefreshToken(),
    );
    if (session == null) return null;
    if (session.userId != current.userId) throw _sessionChanged();
    return session;
  }
}

/// Dữ liệu mẫu cho tài khoản [MockAccounts.newManager]: một lời mời còn hạn
/// của Shop Demo, một lời mời đã hết hạn. Chấp nhận trả phiên mock mang
/// tenant của cửa hàng mời.
class MyInvitationMockRepository implements MyInvitationRepository {
  MyInvitationMockRepository({
    DateTime Function()? clock,
    List<ManagerInvitation>? items,
  }) : _clock = clock ?? DateTime.now {
    final now = _clock();
    _items.addAll(
      items ??
          [
            ManagerInvitation(
              id: 21,
              email: MockAccounts.newManager,
              status: InvitationStatus.pending,
              tenantId: 1,
              companyName: 'Shop Demo',
              subdomain: 'shopdemo',
              createdAt: now.subtract(const Duration(hours: 3)),
              expiresAt: now.add(const Duration(days: 6)),
            ),
            ManagerInvitation(
              id: 17,
              email: MockAccounts.newManager,
              status: InvitationStatus.pending,
              tenantId: 2,
              companyName: 'Hoa Mộc Cosmetics',
              subdomain: 'hoamoc',
              createdAt: now.subtract(const Duration(days: 10)),
              expiresAt: now.subtract(const Duration(days: 3)),
            ),
          ],
    );
  }

  final DateTime Function() _clock;
  final _items = <ManagerInvitation>[];

  List<ManagerInvitation> get items => List.unmodifiable(_items);

  int _pendingIndex(int id) {
    final i = _items.indexWhere((x) => x.id == id);
    if (i < 0 || !InvitationRules.isPending(_items[i], _clock())) {
      throw const ApiException(
        type: ApiErrorType.validation,
        statusCode: 400,
        code: 'INVITATION_NOT_PENDING',
        message: 'Lời mời không còn ở trạng thái chờ',
      );
    }
    return i;
  }

  @override
  Future<List<ManagerInvitation>> list() async {
    await MockDelay.short();
    return List.unmodifiable(_items);
  }

  @override
  Future<Session> accept(int id, {required Session current}) async {
    await MockDelay.short();
    final i = _pendingIndex(id);
    final inv = _items[i];
    _items[i] = inv.withStatus(InvitationStatus.accepted);
    return mockSession(
      userId: current.userId,
      role: 'MANAGER',
      tenantId: inv.tenantId,
      subdomain: inv.subdomain,
      email: current.email ?? inv.email,
      now: _clock(),
    );
  }

  @override
  Future<void> decline(int id) async {
    await MockDelay.short();
    final i = _pendingIndex(id);
    _items[i] = _items[i].withStatus(InvitationStatus.declined);
  }

  /// Mẫu: chưa nhận lời mời nào trên web, phiên giữ nguyên (chưa có cửa
  /// hàng).
  @override
  Future<Session?> refreshSession({required Session current}) async {
    await MockDelay.short();
    return current;
  }
}

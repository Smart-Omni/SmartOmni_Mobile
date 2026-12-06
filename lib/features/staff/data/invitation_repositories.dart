import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../domain/invitation.dart';

/// `ManagerInvitationController` của BE (chỉ TENANT_ADMIN).
class InvitationRemoteRepository implements InvitationRepository {
  InvitationRemoteRepository(this._dio);

  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<List<ManagerInvitation>> list() => _guard(() async {
    final res = await _dio.get<Object?>(ApiPaths.invitations);
    return unwrapResponse(
      res.data,
      (data) => [
        if (data case final List<Object?> l)
          for (final j in l.whereType<JsonMap>()) ManagerInvitation.fromJson(j),
      ],
    );
  });

  @override
  Future<ManagerInvitation> send(String email) => _guard(() async {
    final res = await _dio.post<Object?>(
      ApiPaths.invitations,
      data: {'email': InvitationRules.normalize(email), 'role': 'MANAGER'},
    );
    return unwrapResponse(
      res.data,
      (data) => ManagerInvitation.fromJson(data! as JsonMap),
    );
  });

  @override
  Future<void> revoke(int id) => _guard(() async {
    final res = await _dio.delete<Object?>(ApiPaths.invitation(id));
    unwrapResponse(res.data, (_) {});
  });
}

/// Dữ liệu mẫu. Email phải là tài khoản Manager chưa thuộc cửa hàng nào
/// như BE: tài khoản demo đã thuộc cửa hàng (`…@demo.vn`) bị từ chối, email
/// có chữ `khongco` coi như chưa đăng ký.
class InvitationMockRepository implements InvitationRepository {
  InvitationMockRepository({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    final now = _clock();
    _items.addAll([
      ManagerInvitation(
        id: 3,
        email: 'minh.tran@gmail.com',
        status: InvitationStatus.pending,
        createdAt: now.subtract(const Duration(days: 1)),
        expiresAt: now.add(const Duration(days: 6)),
      ),
      ManagerInvitation(
        id: 2,
        email: 'lan.nguyen@gmail.com',
        status: InvitationStatus.pending,
        createdAt: now.subtract(const Duration(days: 9)),
        expiresAt: now.subtract(const Duration(days: 2)),
      ),
      ManagerInvitation(
        id: 1,
        email: 'cuc.pham@demo.vn',
        status: InvitationStatus.accepted,
        createdAt: now.subtract(const Duration(days: 20)),
        expiresAt: now.subtract(const Duration(days: 13)),
      ),
    ]);
  }

  final DateTime Function() _clock;
  final _items = <ManagerInvitation>[];

  List<ManagerInvitation> get items => List.unmodifiable(_items);

  static ApiException _bad(String code, String message, [int status = 400]) =>
      ApiException(
        type: ApiErrorType.validation,
        statusCode: status,
        code: code,
        message: message,
      );

  @override
  Future<List<ManagerInvitation>> list() async {
    await MockDelay.short();
    return List.unmodifiable(_items);
  }

  @override
  Future<ManagerInvitation> send(String email) async {
    await MockDelay.short();
    final e = InvitationRules.normalize(email);
    if (e.contains('khongco')) {
      throw _bad(
        'USER_NOT_FOUND',
        'Không tìm thấy tài khoản với email: $e',
        404,
      );
    }
    if (e.endsWith('@demo.vn')) {
      throw _bad(
        'USER_ALREADY_IN_TENANT',
        'Người dùng đã thuộc một cửa hàng khác',
      );
    }
    final now = _clock();
    if (_items.any((i) => i.email == e && InvitationRules.isPending(i, now))) {
      throw _bad(
        'INVITATION_ALREADY_PENDING',
        'Đã tồn tại lời mời đang chờ xử lý cho email này',
        409,
      );
    }
    final inv = ManagerInvitation(
      id: _items.fold(0, (m, i) => i.id > m ? i.id : m) + 1,
      email: e,
      status: InvitationStatus.pending,
      createdAt: now,
      expiresAt: now.add(const Duration(days: 7)),
    );
    _items.add(inv);
    return inv;
  }

  @override
  Future<void> revoke(int id) async {
    await MockDelay.short();
    final i = _items.indexWhere((x) => x.id == id);
    if (i < 0 || !InvitationRules.isPending(_items[i], _clock())) {
      throw _bad(
        'INVITATION_NOT_PENDING',
        'Chỉ có thể hủy lời mời đang ở trạng thái PENDING',
      );
    }
    final old = _items[i];
    _items[i] = ManagerInvitation(
      id: old.id,
      email: old.email,
      status: InvitationStatus.cancelled,
      createdAt: old.createdAt,
      expiresAt: old.expiresAt,
    );
  }
}

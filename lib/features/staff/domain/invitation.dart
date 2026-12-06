import '../../../core/network/api_response.dart';

/// Trạng thái lời mời Manager (`InvitationStatus` của BE). Lời mời PENDING đã
/// quá `expiresAt` hiện là [expired] như web.
enum InvitationStatus {
  pending,
  accepted,
  cancelled,
  declined,
  expired,
  unknown;

  static InvitationStatus fromCode(String? code) =>
      switch (code?.toUpperCase()) {
        'PENDING' => pending,
        'ACCEPTED' => accepted,
        'CANCELLED' || 'REVOKED' => cancelled,
        'DECLINED' => declined,
        'EXPIRED' => expired,
        _ => unknown,
      };
}

/// Lời mời Manager tham gia cửa hàng (`ManagerInvitationResponse`).
class ManagerInvitation {
  const ManagerInvitation({
    required this.id,
    required this.email,
    required this.status,
    this.expiresAt,
    this.createdAt,
  });

  /// BE trả camelCase; đọc thêm snake_case phòng cấu hình Jackson đổi.
  factory ManagerInvitation.fromJson(JsonMap j) => ManagerInvitation(
    id: Json.asInt(j['id']) ?? 0,
    email: (j['invitedEmail'] ?? j['invited_email'] ?? '') as String,
    status: InvitationStatus.fromCode(j['status'] as String?),
    expiresAt: Json.asDate(j['expiresAt'] ?? j['expires_at']),
    createdAt: Json.asDate(j['createdAt'] ?? j['created_at']),
  );

  final int id;
  final String email;
  final InvitationStatus status;
  final DateTime? expiresAt;
  final DateTime? createdAt;
}

/// Quy tắc lời mời (chép từ web `ApiInvitations.jsx`).
class InvitationRules {
  const InvitationRules._();

  /// Còn chờ phản hồi: PENDING và chưa quá hạn (thiếu hạn = còn hạn).
  static bool isPending(ManagerInvitation i, DateTime now) =>
      i.status == InvitationStatus.pending &&
      (i.expiresAt == null || i.expiresAt!.isAfter(now));

  /// Trạng thái để hiện: PENDING quá hạn → Đã hết hạn.
  static InvitationStatus shown(ManagerInvitation i, DateTime now) =>
      i.status == InvitationStatus.pending && !isPending(i, now)
      ? InvitationStatus.expired
      : i.status;

  /// Chỉ thu hồi được lời mời còn chờ.
  static bool canRevoke(ManagerInvitation i, DateTime now) => isPending(i, now);

  /// Email gửi đi: bỏ khoảng trắng, chữ thường (như web).
  static String normalize(String email) => email.trim().toLowerCase();

  /// Còn chờ lên đầu, rồi mới tạo trước.
  static List<ManagerInvitation> sorted(
    Iterable<ManagerInvitation> list,
    DateTime now,
  ) => [...list]
    ..sort((a, b) {
      final p = (isPending(b, now) ? 1 : 0) - (isPending(a, now) ? 1 : 0);
      if (p != 0) return p;
      final at = a.createdAt, bt = b.createdAt;
      if (at == null || bt == null) return b.id.compareTo(a.id);
      return bt.compareTo(at);
    });
}

/// `GET/POST/DELETE /api/v1/users/invitations` (chỉ TENANT_ADMIN).
abstract interface class InvitationRepository {
  Future<List<ManagerInvitation>> list();

  /// Gửi lời mời tới email của một tài khoản Manager chưa thuộc cửa hàng nào.
  Future<ManagerInvitation> send(String email);

  /// Thu hồi (BE chuyển sang CANCELLED).
  Future<void> revoke(int id);
}

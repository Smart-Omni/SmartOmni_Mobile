/// Yêu cầu hỗ trợ của cửa hàng gửi đội SmartOmni (T-50), tenant-service
/// `/api/v1/support-tickets`. Cửa hàng chỉ tạo và xem; Super Admin nhận,
/// đổi trạng thái và ghi chú xử lý trên web.
library;

import '../../../core/network/api_response.dart';
import '../../../l10n/l10n.dart';

/// `SupportTicket.TicketStatus` của BE: `OPEN`, `IN_PROGRESS`, `RESOLVED`.
enum TicketStatus {
  open('OPEN'),
  inProgress('IN_PROGRESS'),
  resolved('RESOLVED'),
  unknown('');

  const TicketStatus(this.backend);

  /// Giá trị gửi BE (`?status=`).
  final String backend;

  static TicketStatus fromBackend(Object? v) {
    final s = v?.toString().toUpperCase();
    return values.firstWhere(
      (e) => e != unknown && e.backend == s,
      orElse: () => unknown,
    );
  }

  /// Nhãn theo ngôn ngữ đang dùng.
  String get label => switch (this) {
    open => appL10n.ticketStatusOpen,
    inProgress => appL10n.ticketStatusInProgress,
    resolved => appL10n.ticketStatusResolved,
    unknown => appL10n.ticketStatusUnknown,
  };
}

/// Độ ưu tiên (`priority` của BE). HIGH / CRITICAL có hạn xử lý 24 giờ,
/// còn lại 48 giờ (BE tự tính `slaDueAt`).
enum TicketPriority {
  low('LOW'),
  medium('MEDIUM'),
  high('HIGH'),
  critical('CRITICAL');

  const TicketPriority(this.backend);

  final String backend;

  /// Không rõ thì coi như mặc định của BE (MEDIUM).
  static TicketPriority fromBackend(Object? v) {
    final s = v?.toString().toUpperCase();
    return values.firstWhere((e) => e.backend == s, orElse: () => medium);
  }

  String get label => switch (this) {
    low => appL10n.ticketPriorityLow,
    medium => appL10n.ticketPriorityMedium,
    high => appL10n.ticketPriorityHigh,
    critical => appL10n.ticketPriorityCritical,
  };
}

/// `SupportTicketResponse` của BE (bỏ các trường chỉ Super Admin dùng).
class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.subject,
    required this.description,
    required this.status,
    required this.priority,
    required this.createdAt,
    this.securityRelated = false,
    this.resolutionNote,
    this.slaDueAt,
    this.overdue = false,
    this.updatedAt,
    this.resolvedAt,
  });

  final int id;
  final String subject;
  final String description;
  final TicketStatus status;
  final TicketPriority priority;
  final bool securityRelated;

  /// Ghi chú của đội hỗ trợ khi xử lý xong.
  final String? resolutionNote;

  /// Hạn xử lý theo độ ưu tiên.
  final DateTime? slaDueAt;

  /// BE tính: chưa xong mà đã quá [slaDueAt].
  final bool overdue;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? resolvedAt;

  /// Mã hiển thị, vd. "#1043".
  String get code => '#$id';

  factory SupportTicket.fromJson(JsonMap json) => SupportTicket(
    id: Json.asInt(json['id']) ?? 0,
    subject: Json.asString(json['subject'])?.trim() ?? '',
    description: Json.asString(json['description'])?.trim() ?? '',
    status: TicketStatus.fromBackend(json['status']),
    priority: TicketPriority.fromBackend(json['priority']),
    securityRelated: json['isSecurityRelated'] == true,
    resolutionNote: switch (Json.asString(json['resolutionNote'])?.trim()) {
      final s? when s.isNotEmpty => s,
      _ => null,
    },
    slaDueAt: Json.asDate(json['slaDueAt'])?.toLocal(),
    overdue: json['overdue'] == true,
    createdAt:
        Json.asDate(json['createdAt'])?.toLocal() ??
        DateTime.fromMillisecondsSinceEpoch(0),
    updatedAt: Json.asDate(json['updatedAt'])?.toLocal(),
    resolvedAt: Json.asDate(json['resolvedAt'])?.toLocal(),
  );
}

/// Nội dung form "Tạo yêu cầu".
class NewTicket {
  const NewTicket({
    required this.subject,
    required this.description,
    this.priority = TicketPriority.medium,
    this.securityRelated = false,
  });

  final String subject;
  final String description;
  final TicketPriority priority;
  final bool securityRelated;

  Map<String, Object?> toJson() => {
    'subject': subject.trim(),
    'description': description.trim(),
    'priority': priority.backend,
    'isSecurityRelated': securityRelated,
  };
}

abstract interface class SupportRepository {
  /// Ticket của cửa hàng, mới tạo trước. [status] `null` = tất cả.
  /// GET /api/v1/support-tickets?status=&page=&size=
  Future<PageResult<SupportTicket>> list({
    TicketStatus? status,
    int page = 0,
    int size = 20,
  });

  /// POST /api/v1/support-tickets → ticket mới (OPEN).
  Future<SupportTicket> create(NewTicket ticket);
}

/// Cột `subject` của BE là varchar(255); giới hạn ở app ngắn hơn cho dễ đọc.
const ticketTitleMax = 120;
const ticketDescriptionMax = 2000;

String? validateTicketTitle(String? v) {
  final t = v?.trim() ?? '';
  if (t.isEmpty) return appL10n.supportTitleRequired;
  if (t.length > ticketTitleMax) {
    return appL10n.supportTitleMax(ticketTitleMax);
  }
  return null;
}

String? validateTicketDescription(String? v) {
  final t = v?.trim() ?? '';
  if (t.isEmpty) return appL10n.supportDescriptionRequired;
  if (t.length > ticketDescriptionMax) {
    return appL10n.supportDescriptionMax(ticketDescriptionMax);
  }
  return null;
}

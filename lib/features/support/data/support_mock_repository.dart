import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../domain/support.dart';

/// 5 ticket mẫu: 1 Mở quá hạn, 1 Mở, 1 Đang xử lý, 2 Đã xong (1 có ghi chú
/// xử lý). Ticket tạo trong phiên chạy app giữ trong bộ nhớ.
class SupportMockRepository implements SupportRepository {
  SupportMockRepository({required DateTime Function() clock}) : _clock = clock {
    final now = _clock();
    DateTime ago(Duration d) => now.subtract(d);
    _tickets.addAll([
      SupportTicket(
        id: 1042,
        subject: 'Đơn TikTok Shop không về app từ sáng nay',
        description:
            'Từ 8 giờ sáng nay đơn mới trên TikTok Shop không hiện trong '
            'app, trên Seller Center vẫn có 6 đơn.',
        status: TicketStatus.open,
        priority: TicketPriority.high,
        createdAt: ago(const Duration(hours: 30)),
        slaDueAt: ago(const Duration(hours: 6)),
        overdue: true,
      ),
      SupportTicket(
        id: 1041,
        subject: 'Tồn kho Shopee lệch 3 cái với app',
        description: 'SKU AT-TRANG-M trên Shopee còn 12, app ghi 15.',
        status: TicketStatus.inProgress,
        priority: TicketPriority.medium,
        createdAt: ago(const Duration(hours: 5)),
        slaDueAt: now.add(const Duration(hours: 43)),
      ),
      SupportTicket(
        id: 1039,
        subject: 'Nghi có người lạ đăng nhập tài khoản nhân viên',
        description:
            'Nhân viên báo nhận email đăng nhập từ thiết bị lạ lúc 2 giờ sáng.',
        status: TicketStatus.open,
        priority: TicketPriority.critical,
        securityRelated: true,
        createdAt: ago(const Duration(hours: 2)),
        slaDueAt: now.add(const Duration(hours: 22)),
      ),
      SupportTicket(
        id: 1038,
        subject: 'Hỏi cách kết nối shop TikTok Shop thứ hai',
        description: 'Cửa hàng có 2 shop TikTok, muốn nối cả hai.',
        status: TicketStatus.resolved,
        priority: TicketPriority.low,
        createdAt: ago(const Duration(days: 3)),
        slaDueAt: ago(const Duration(days: 1)),
        resolvedAt: ago(const Duration(days: 2)),
        resolutionNote:
            'Hiện mỗi cửa hàng kết nối một shop trên mỗi sàn. Bên mình đóng '
            'yêu cầu nhé.',
      ),
      SupportTicket(
        id: 1035,
        subject: 'Hóa đơn tháng 9 bị tính hai lần',
        description: 'Tài khoản bị trừ 2 lần phí gói tháng 9.',
        status: TicketStatus.resolved,
        priority: TicketPriority.high,
        createdAt: ago(const Duration(days: 12)),
        slaDueAt: ago(const Duration(days: 11)),
        resolvedAt: ago(const Duration(days: 11, hours: 6)),
      ),
    ]);
  }

  final DateTime Function() _clock;
  final _tickets = <SupportTicket>[];

  @override
  Future<PageResult<SupportTicket>> list({
    TicketStatus? status,
    int page = 0,
    int size = 20,
  }) async {
    await MockDelay.short();
    final all = [
      for (final t in _tickets)
        if (status == null || t.status == status) t,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final start = page * size;
    return PageResult(
      items: start >= all.length
          ? const []
          : all.sublist(start, (start + size).clamp(0, all.length)),
      page: page,
      size: size,
      totalElements: all.length,
      totalPages: (all.length / size).ceil(),
    );
  }

  @override
  Future<SupportTicket> create(NewTicket input) async {
    await MockDelay.short();
    final now = _clock();
    final urgent =
        input.priority == TicketPriority.high ||
        input.priority == TicketPriority.critical;
    final ticket = SupportTicket(
      id: _tickets.fold(0, (max, t) => t.id > max ? t.id : max) + 1,
      subject: input.subject.trim(),
      description: input.description.trim(),
      status: TicketStatus.open,
      priority: input.priority,
      securityRelated: input.securityRelated,
      createdAt: now,
      slaDueAt: now.add(Duration(hours: urgent ? 24 : 48)),
    );
    _tickets.add(ticket);
    return ticket;
  }
}

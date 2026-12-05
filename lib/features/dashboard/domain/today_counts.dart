import '../../../core/network/api_response.dart';
import '../../orders/domain/order.dart';

/// Một số đếm trên ô M-10. [exact] `false`: chỉ đếm được trong trang đơn mới
/// nhất (BE chưa lọc theo trạng thái / ngày), hiện "n+".
typedef OrderCount = ({int value, bool exact});

/// Số đơn cho các ô "Đơn hôm nay", "Chờ xử lý", "Chờ giao", tính từ trang
/// đơn mới nhất của `GET /api/v1/orders` (sắp `createdAt` giảm dần).
///
/// - Hôm nay: chính xác khi đã hết đơn hoặc trang đã có đơn trước hôm nay.
/// - Chờ xử lý / Chờ giao: chính xác khi đã lấy hết đơn ([PageResult.hasMore]
///   `false`).
({OrderCount today, OrderCount pending, OrderCount toShip}) countOrders(
  PageResult<Order> page,
  DateTime now,
) {
  final start = DateTime(now.year, now.month, now.day);
  final complete = !page.hasMore;
  var today = 0;
  var pending = 0;
  var toShip = 0;
  var reachedEarlier = false;
  for (final o in page.items) {
    final at = o.createdAt?.toLocal();
    if (at != null && !at.isBefore(start)) {
      today++;
    } else if (at != null) {
      reachedEarlier = true;
    }
    if (o.status == OrderStatus.pending) pending++;
    if (o.status == OrderStatus.toShip) toShip++;
  }
  return (
    today: (value: today, exact: complete || reachedEarlier),
    pending: (value: pending, exact: complete),
    toShip: (value: toShip, exact: complete),
  );
}

/// "12" hoặc "12+" khi chưa chắc đã đếm hết. Chưa chắc mà đếm được 0 thì
/// "—" (không bao giờ hiện "0+").
String formatCount(OrderCount c) => c.exact
    ? '${c.value}'
    : c.value == 0
    ? '—'
    : '${c.value}+';

/// Dòng phụ của ô "Chờ xử lý" / "Chờ giao".
enum CountNote {
  /// Còn đơn cần làm.
  hasWork,

  /// Đếm chính xác và bằng 0: "Đã xử lý hết".
  allHandled,

  /// Chưa đếm hết mà trang đầu không có đơn nào: "Xem trong Đơn hàng".
  seeOrders,
}

CountNote countNoteOf(OrderCount c) => c.value > 0
    ? CountNote.hasWork
    : c.exact
    ? CountNote.allHandled
    : CountNote.seeOrders;

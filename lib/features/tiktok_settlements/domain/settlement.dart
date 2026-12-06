/// Một dòng đối soát TikTok Shop (`TiktokSettlementSummary`). Khi BE ước
/// tính từ đơn (`estimated`), mỗi dòng là một đơn đã hoàn tất và
/// [statementId] là mã đơn.
class SettlementRow {
  const SettlementRow({
    required this.statementId,
    this.statementTime,
    this.amount,
    this.currency = 'VND',
    this.status,
    this.paidTime,
  });

  final String statementId;
  final DateTime? statementTime;
  final double? amount;
  final String currency;
  final String? status;
  final DateTime? paidTime;
}

/// Tổng của các đơn trong bản ước tính (`SettlementTotals`).
class SettlementTotals {
  const SettlementTotals({
    this.orderCount = 0,
    this.totalAmount,
    this.subTotal,
    this.sellerDiscount,
    this.platformDiscount,
    this.shippingFee,
  });

  final int orderCount;
  final double? totalAmount;
  final double? subTotal;
  final double? sellerDiscount;
  final double? platformDiscount;
  final double? shippingFee;
}

/// Một trang đối soát (`TiktokSettlementListResult`).
class SettlementPage {
  const SettlementPage({
    required this.rows,
    this.nextPageToken,
    this.total,
    this.estimated = false,
    this.totals,
  });

  final List<SettlementRow> rows;
  final String? nextPageToken;
  final int? total;

  /// `true`: TikTok không cho đọc sao kê, BE ước tính từ đơn đã hoàn tất
  /// (`source = ESTIMATED_FROM_ORDERS`).
  final bool estimated;
  final SettlementTotals? totals;
}

/// Doanh thu đối soát của một đơn TikTok (`TiktokEscrowDetail`).
class TiktokEscrow {
  const TiktokEscrow({
    required this.orderId,
    this.escrowAmount,
    this.buyerTotalAmount,
    this.orderOriginalPrice,
    this.platformDiscount,
    this.sellerDiscount,
    this.commissionFee,
    this.serviceFee,
    this.transactionFee,
    this.shippingFee,
    this.refundAmount,
    this.currency,
    this.paymentMethod,
  });

  final String orderId;
  final double? escrowAmount;
  final double? buyerTotalAmount;
  final double? orderOriginalPrice;
  final double? platformDiscount;
  final double? sellerDiscount;
  final double? commissionFee;
  final double? serviceFee;
  final double? transactionFee;
  final double? shippingFee;
  final double? refundAmount;
  final String? currency;
  final String? paymentMethod;

  /// TikTok không trả phí sàn lẫn số thực nhận (như web: hiện ghi chú).
  bool get feesUnknown => [
    commissionFee,
    serviceFee,
    transactionFee,
    escrowAmount,
  ].every((v) => v == null);
}

/// Kết quả `POST /finance/sync` (`TiktokFinanceSyncSummary`).
typedef SettlementSyncSummary = ({int settled, int unsettled, int failed});

/// Khoảng ngày lọc (ngày lịch theo giờ máy, như web).
typedef SettlementRange = ({DateTime from, DateTime to});

class SettlementRules {
  const SettlementRules._();

  static const pageSize = 20;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Mặc định 30 ngày gần nhất, tính cả hôm nay (web `defaultRange`).
  static SettlementRange defaultRange(DateTime today) =>
      (from: _day(today).subtract(const Duration(days: 29)), to: _day(today));

  /// Ngày bắt đầu phải trước hoặc bằng ngày kết thúc.
  static bool valid(SettlementRange r) => !_day(r.from).isAfter(_day(r.to));

  /// `fromDate` / `toDate` (giây epoch): 00:00:00 ngày đầu, 23:59:59 ngày
  /// cuối (giờ máy).
  static ({int from, int to}) epochSeconds(SettlementRange r) => (
    from: _day(r.from).millisecondsSinceEpoch ~/ 1000,
    to:
        DateTime(
          r.to.year,
          r.to.month,
          r.to.day,
          23,
          59,
          59,
        ).millisecondsSinceEpoch ~/
        1000,
  );
}

/// `/api/v1/tiktok/finance` (Tenant Admin; app chặn Manager như web).
abstract interface class SettlementRepository {
  Future<SettlementPage> page(SettlementRange range, {String? pageToken});

  /// `GET /finance/escrow/{orderId}`.
  Future<TiktokEscrow> escrow(String orderId);

  /// `POST /finance/sync?fromDate&toDate`.
  Future<SettlementSyncSummary> sync(SettlementRange range);
}

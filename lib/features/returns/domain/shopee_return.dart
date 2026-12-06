import '../../order_hub/domain/hub_order.dart' show HubTone;

/// Giai đoạn (chip) như web `STAGE_TAB_DEFS` của `ReturnHubDemo`.
enum ReturnStage { needAction, inTransit, dispute, completed, all }

/// Nhãn trạng thái như web `returns.shopee.status`.
enum ReturnStatusLabel {
  awaitingSeller,
  returningToShop,
  deliveredAwaitingConfirm,
  instantRefund,
  underReview,
  inDispute,
  refundAccepted,
  requestCancelled,
  closed,

  /// Trạng thái lạ: hiện nguyên mã của sàn.
  raw,
}

/// Trạng thái Shopee dùng để lọc ở máy chủ (`status` của `returns/enriched`),
/// như web `RETURN_STATUSES`.
const shopeeReturnStatuses = [
  'REQUESTED',
  'JUDGING',
  'PROCESSING',
  'ACCEPTED',
  'SELLER_DISPUTE',
  'CLOSED',
  'CANCELLED',
];

class ShopeeReturnItem {
  const ShopeeReturnItem({
    required this.name,
    required this.sku,
    this.variant,
    this.quantity = 1,
    this.price = 0,
    this.refundAmount = 0,
  });

  final String name;

  /// `variationSku`, thiếu thì mã phân loại / mã sản phẩm.
  final String sku;
  final String? variant;
  final int quantity;
  final double price;
  final double refundAmount;
}

/// Một yêu cầu trả hàng / hoàn tiền Shopee (`EnrichedShopeeReturn`), đã chuẩn
/// hóa như web `normalizeShopeeReturn`.
class ShopeeReturn {
  const ShopeeReturn({
    required this.returnSn,
    required this.orderSn,
    required this.rawStatus,
    required this.createdAt,
    this.updatedAt,
    this.needsLogistics = true,
    this.buyerUsername,
    this.reason = '',
    this.textReason = '',
    this.refundAmount = 0,
    this.reverseShippingFee = 0,
    this.trackingNumber,
    this.compensationStatus,
    this.negotiationStatus,
    this.offerAmount,
    this.offerReason,
    this.isNfrExempt = false,
    this.dueDate,
    this.disputeDueDate,
    this.expectedReturnDate,
    this.reverseDeliveredAt,
    this.buyerProofImages = const [],
    this.sellerProofImages = const [],
    this.rulingNotes,
    this.items = const [],
  });

  final String returnSn;
  final String orderSn;

  /// REQUESTED, PROCESSING, ACCEPTED, JUDGING, SELLER_DISPUTE, CLOSED,
  /// CANCELLED…
  final String rawStatus;
  final DateTime createdAt;
  final DateTime? updatedAt;

  /// `false`: chỉ hoàn tiền, người mua không gửi trả hàng.
  final bool needsLogistics;
  final String? buyerUsername;

  /// Mã lý do của Shopee (vd. `DAMAGED`, `CHANGE_OF_MIND`).
  final String reason;

  /// Lời người mua viết.
  final String textReason;
  final double refundAmount;
  final double reverseShippingFee;
  final String? trackingNumber;
  final String? compensationStatus;

  /// `PENDING_BUYER_RESPOND`: shop đã đề xuất, chờ người mua.
  final String? negotiationStatus;
  final double? offerAmount;
  final String? offerReason;
  final bool isNfrExempt;

  /// Hạn phản hồi của shop.
  final DateTime? dueDate;

  /// Hạn khiếu nại (Shopee mở 2 ngày sau khi hàng hoàn về).
  final DateTime? disputeDueDate;
  final DateTime? expectedReturnDate;
  final DateTime? reverseDeliveredAt;
  final List<String> buyerProofImages;
  final List<String> sellerProofImages;
  final String? rulingNotes;
  final List<ShopeeReturnItem> items;

  bool get refundOnly => !needsLogistics;

  bool get changeOfMind => reason == 'CHANGE_OF_MIND' || isNfrExempt;

  bool get offerPending => negotiationStatus == 'PENDING_BUYER_RESPOND';

  /// Tên sản phẩm đầu tiên (+N) cho dòng danh sách.
  String get productSummary => switch (items) {
    [] => '',
    [final one] => one.name,
    [final first, ...final rest] => '${first.name} (+${rest.length})',
  };

  /// Bản mới từ `GET returns/{returnSn}`: chi tiết không có `dueDate` nên giữ
  /// của danh sách.
  ShopeeReturn refreshedWith(ShopeeReturn d) => d.copyWith(
    dueDate: d.dueDate ?? dueDate,
    items: d.items.isEmpty ? items : d.items,
  );

  ShopeeReturn copyWith({
    String? rawStatus,
    DateTime? updatedAt,
    String? compensationStatus,
    String? negotiationStatus,
    double? offerAmount,
    String? offerReason,
    DateTime? dueDate,
    List<String>? sellerProofImages,
    List<ShopeeReturnItem>? items,
  }) => ShopeeReturn(
    returnSn: returnSn,
    orderSn: orderSn,
    rawStatus: rawStatus ?? this.rawStatus,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    needsLogistics: needsLogistics,
    buyerUsername: buyerUsername,
    reason: reason,
    textReason: textReason,
    refundAmount: refundAmount,
    reverseShippingFee: reverseShippingFee,
    trackingNumber: trackingNumber,
    compensationStatus: compensationStatus ?? this.compensationStatus,
    negotiationStatus: negotiationStatus ?? this.negotiationStatus,
    offerAmount: offerAmount ?? this.offerAmount,
    offerReason: offerReason ?? this.offerReason,
    isNfrExempt: isNfrExempt,
    dueDate: dueDate ?? this.dueDate,
    disputeDueDate: disputeDueDate,
    expectedReturnDate: expectedReturnDate,
    reverseDeliveredAt: reverseDeliveredAt,
    buyerProofImages: buyerProofImages,
    sellerProofImages: sellerProofImages ?? this.sellerProofImages,
    rulingNotes: rulingNotes,
    items: items ?? this.items,
  );
}

/// Một trang `returns/enriched`.
class ReturnPage {
  const ReturnPage({required this.returns, this.more = false, this.total});

  final List<ShopeeReturn> returns;
  final bool more;
  final int? total;
}

/// Trạng thái hiển thị + thao tác được phép (web `getReturnMeta`).
class ReturnMeta {
  const ReturnMeta({
    required this.label,
    required this.tone,
    required this.stage,
    this.inTransit = false,
    this.canConfirm = false,
    this.canDispute = false,
    this.canOffer = false,
  });

  final ReturnStatusLabel label;
  final HubTone tone;
  final ReturnStage stage;

  /// Hàng đang trên đường hoàn về shop.
  final bool inTransit;

  /// "Chấp nhận hoàn tiền".
  final bool canConfirm;

  /// "Khiếu nại".
  final bool canDispute;

  /// "Đề xuất hoàn một phần".
  final bool canOffer;
}

/// Hạn phản hồi / khiếu nại (web `getDueBadge`).
class ReturnDue {
  const ReturnDue({
    required this.deadline,
    required this.dispute,
    required this.overdue,
    required this.urgent,
    required this.hours,
  });

  final DateTime deadline;

  /// `true`: hạn khiếu nại; `false`: hạn phản hồi.
  final bool dispute;
  final bool overdue;

  /// Quá hạn hoặc còn ≤ 48 giờ: tô đỏ.
  final bool urgent;

  /// Số giờ còn lại (làm tròn, tối thiểu 1); 0 khi quá hạn.
  final int hours;
}

/// Lỗi kiểm tra số tiền đề xuất.
enum OfferError { invalid, outOfRange }

class ReturnRules {
  const ReturnRules._();

  /// Còn ≤ 48 giờ thì gấp (web `hrs <= 48`).
  static const urgentHours = 48;

  static ReturnMeta meta(ShopeeReturn r, DateTime now) {
    final s = r.rawStatus;
    final disputeDeadline = r.disputeDueDate ?? r.dueDate;
    final withinDispute =
        disputeDeadline == null || !now.isAfter(disputeDeadline);
    if (s == 'REQUESTED') {
      return ReturnMeta(
        label: ReturnStatusLabel.awaitingSeller,
        tone: HubTone.warning,
        stage: ReturnStage.needAction,
        canConfirm: !r.changeOfMind,
        canDispute: true,
        canOffer: !r.changeOfMind && !r.offerPending,
      );
    }
    if (s == 'PROCESSING') {
      final arrived =
          r.reverseDeliveredAt != null ||
          (r.expectedReturnDate != null &&
              !now.isBefore(r.expectedReturnDate!));
      final inTransit = r.needsLogistics && !arrived;
      return ReturnMeta(
        label: inTransit
            ? ReturnStatusLabel.returningToShop
            : ReturnStatusLabel.deliveredAwaitingConfirm,
        tone: inTransit ? HubTone.info : HubTone.warning,
        stage: inTransit ? ReturnStage.inTransit : ReturnStage.needAction,
        inTransit: inTransit,
        canConfirm: !inTransit,
        canDispute:
            arrived &&
            (r.disputeDueDate == null || !now.isAfter(r.disputeDueDate!)),
        canOffer: !inTransit && !r.changeOfMind && !r.offerPending,
      );
    }
    final compensating =
        r.compensationStatus == 'COMPENSATION_REQUESTED' ||
        r.compensationStatus == 'COMPENSATION_APPROVED';
    if (s == 'ACCEPTED' && r.refundOnly && !compensating) {
      return ReturnMeta(
        label: ReturnStatusLabel.instantRefund,
        tone: HubTone.warning,
        stage: ReturnStage.needAction,
        canDispute: withinDispute,
      );
    }
    if (s == 'JUDGING') {
      return const ReturnMeta(
        label: ReturnStatusLabel.underReview,
        tone: HubTone.info,
        stage: ReturnStage.dispute,
      );
    }
    if (s == 'SELLER_DISPUTE' ||
        r.compensationStatus == 'COMPENSATION_REQUESTED') {
      return const ReturnMeta(
        label: ReturnStatusLabel.inDispute,
        tone: HubTone.info,
        stage: ReturnStage.dispute,
      );
    }
    if (s == 'ACCEPTED') {
      return const ReturnMeta(
        label: ReturnStatusLabel.refundAccepted,
        tone: HubTone.success,
        stage: ReturnStage.completed,
      );
    }
    if (s == 'CLOSED' || s == 'CANCELLED') {
      return ReturnMeta(
        label: s == 'CANCELLED'
            ? ReturnStatusLabel.requestCancelled
            : ReturnStatusLabel.closed,
        tone: HubTone.neutral,
        stage: ReturnStage.completed,
      );
    }
    return const ReturnMeta(
      label: ReturnStatusLabel.raw,
      tone: HubTone.neutral,
      stage: ReturnStage.all,
    );
  }

  /// `null` khi đã xong, đang khiếu nại, đang hoàn về hoặc sàn không cho hạn.
  static ReturnDue? due(ShopeeReturn r, DateTime now) {
    final m = meta(r, now);
    if (m.stage == ReturnStage.completed ||
        m.stage == ReturnStage.dispute ||
        m.inTransit) {
      return null;
    }
    final deadline = r.rawStatus == 'PROCESSING'
        ? r.disputeDueDate
        : (r.disputeDueDate ?? r.dueDate);
    if (deadline == null) return null;
    final dispute = r.disputeDueDate != null;
    final diff = deadline.difference(now);
    if (diff.isNegative) {
      return ReturnDue(
        deadline: deadline,
        dispute: dispute,
        overdue: true,
        urgent: true,
        hours: 0,
      );
    }
    final hrs = (diff.inMinutes / 60).round();
    final hours = hrs < 1 ? 1 : hrs;
    return ReturnDue(
      deadline: deadline,
      dispute: dispute,
      overdue: false,
      urgent: hours <= urgentHours,
      hours: hours,
    );
  }

  /// Thuộc chip [stage] không (web: khiếu nại / đang hoàn về xét riêng).
  static bool inStage(ShopeeReturn r, ReturnStage stage, DateTime now) {
    final m = meta(r, now);
    return switch (stage) {
      ReturnStage.all => true,
      ReturnStage.dispute => m.stage == ReturnStage.dispute,
      ReturnStage.inTransit => m.inTransit,
      _ => m.stage == stage,
    };
  }

  static Map<ReturnStage, int> counts(List<ShopeeReturn> list, DateTime now) {
    final out = {for (final s in ReturnStage.values) s: 0};
    for (final r in list) {
      for (final s in ReturnStage.values) {
        if (inStage(r, s, now)) out[s] = out[s]! + 1;
      }
    }
    return out;
  }

  /// Lọc theo chip + từ khóa (mã hoàn, mã đơn, người mua, mã vận đơn, SKU,
  /// tên sản phẩm), sắp hạn gần nhất trước rồi mới nhất (web `DUE_ASC`).
  static List<ShopeeReturn> visible(
    List<ShopeeReturn> list, {
    required ReturnStage stage,
    required DateTime now,
    String query = '',
  }) {
    final q = query.trim().toLowerCase();
    final out = [
      for (final r in list)
        if (inStage(r, stage, now) && (q.isEmpty || _haystack(r).contains(q)))
          r,
    ];
    int dueKey(ShopeeReturn r) =>
        due(r, now)?.deadline.millisecondsSinceEpoch ??
        // Không có hạn: xếp sau cùng.
        9007199254740991;
    out.sort((a, b) {
      final d = dueKey(a).compareTo(dueKey(b));
      return d != 0 ? d : b.createdAt.compareTo(a.createdAt);
    });
    return out;
  }

  static String _haystack(ShopeeReturn r) => [
    r.returnSn,
    r.orderSn,
    ?r.buyerUsername,
    ?r.trackingNumber,
    for (final i in r.items) '${i.sku} ${i.name}',
  ].join(' ').toLowerCase();

  /// Số tiền đề xuất: > 0 và ≤ số tiền hoàn (web `submitShopeeOffer`).
  static OfferError? validateOffer(double? amount, double max) {
    if (amount == null || !amount.isFinite || amount <= 0) {
      return OfferError.invalid;
    }
    if (amount > max) return OfferError.outOfRange;
    return null;
  }

  /// Gợi ý ban đầu: một nửa số tiền hoàn, tối thiểu 1 (như web).
  static int suggestedOffer(double refundAmount) {
    final half = (refundAmount * 0.5).round();
    return half < 1 ? 1 : half;
  }
}

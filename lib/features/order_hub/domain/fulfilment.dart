/// Giao hàng Shopee (BE `ShopeeLogisticsController`, như web
/// `ShipOrderDialog`).
library;

enum ShipMode { dropoff, pickup }

/// `TimeSlot { pickupTimeId, date (giây epoch), timeText }`.
class PickupTimeSlot {
  const PickupTimeSlot({required this.id, required this.text, this.date});

  final String id;
  final DateTime? date;
  final String text;
}

/// `PickupAddress { addressId, address, district, city, ..., timeSlots }`.
class PickupAddress {
  const PickupAddress({
    required this.id,
    required this.address,
    this.slots = const [],
  });

  final int id;

  /// Địa chỉ đã ghép (số nhà, quận, thành phố).
  final String address;
  final List<PickupTimeSlot> slots;
}

/// `DropoffBranch { branchId, address, ... }`.
class DropoffBranch {
  const DropoffBranch({required this.id, required this.address});

  final int id;
  final String address;
}

/// `GET …/orders/{orderSn}/shipping-parameter`.
class ShippingParameter {
  const ShippingParameter({
    this.pickupAddresses = const [],
    this.dropoffBranches = const [],
  });

  final List<PickupAddress> pickupAddresses;

  /// Rỗng: Shopee không yêu cầu chọn bưu cục.
  final List<DropoffBranch> dropoffBranches;
}

/// Body `ShipOrderRequest`. Lấy tại nhà cần địa chỉ + khung giờ; gửi bưu
/// cục chỉ gửi `branchId` khi sàn có danh sách bưu cục.
class ShipRequest {
  const ShipRequest.pickup({
    required int this.addressId,
    required String this.pickupTimeId,
  }) : mode = ShipMode.pickup,
       branchId = null;

  const ShipRequest.dropoff({this.branchId})
    : mode = ShipMode.dropoff,
      addressId = null,
      pickupTimeId = null;

  final ShipMode mode;
  final int? addressId;
  final String? pickupTimeId;
  final int? branchId;

  Map<String, Object?> toJson() => switch (mode) {
    ShipMode.pickup => {
      'shippingMode': 'pickup',
      'addressId': addressId,
      'pickupTimeId': pickupTimeId,
    },
    ShipMode.dropoff => {'shippingMode': 'dropoff', 'branchId': ?branchId},
  };

  /// Đủ thông tin để gửi chưa (web `canSubmit`).
  static bool canSubmit(
    ShippingParameter p, {
    required ShipMode mode,
    int? addressId,
    String? timeId,
    int? branchId,
  }) {
    if (mode == ShipMode.pickup) {
      final address = p.pickupAddresses
          .where((a) => a.id == addressId)
          .firstOrNull;
      return address != null && address.slots.any((s) => s.id == timeId);
    }
    return p.dropoffBranches.isEmpty ||
        p.dropoffBranches.any((b) => b.id == branchId);
  }
}

/// `ShipConfirmResult`: chỉ cần mã vận đơn để báo.
class ShipResult {
  const ShipResult({this.trackingNumber});

  final String? trackingNumber;
}

/// Sàn trả về "không thành công" (vd. `handedOver: false`) dù HTTP 200.
class HubActionRejected implements Exception {
  const HubActionRejected();
}

/// Lý do shop hủy đơn Shopee (web `CancelOrderDialog`).
enum ShopeeCancelReason {
  outOfStock('OUT_OF_STOCK'),
  undeliverableArea('UNDELIVERABLE_AREA'),
  customerRequest('CUSTOMER_REQUEST');

  const ShopeeCancelReason(this.code);

  final String code;
}

/// `EscrowDetail` (`GET …/orders/{orderSn}/escrow`): các khoản đối soát.
class EscrowDetail {
  const EscrowDetail({
    this.orderOriginalPrice,
    this.buyerTotalAmount,
    this.shopeeShippingRebate,
    this.commissionFee,
    this.sellerTransactionFee,
    this.serviceFee,
    this.reverseShippingFee,
    this.sellerReturnRefund,
    this.escrowAmount,
  });

  final double? orderOriginalPrice;
  final double? buyerTotalAmount;
  final double? shopeeShippingRebate;
  final double? commissionFee;
  final double? sellerTransactionFee;
  final double? serviceFee;
  final double? reverseShippingFee;
  final double? sellerReturnRefund;
  final double? escrowAmount;

  /// "Doanh thu dự kiến" như web: không âm.
  double get expectedPayout {
    final v = escrowAmount ?? 0;
    return v < 0 ? 0 : v;
  }
}

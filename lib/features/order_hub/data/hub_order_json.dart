import '../../../core/models/platform.dart';
import '../../../core/network/api_response.dart';
import '../domain/fulfilment.dart';
import '../domain/hub_order.dart';

/// Giây epoch (Shopee, TikTok) → giờ máy; 0 / thiếu → `null`.
DateTime? epochSeconds(Object? v) {
  final s = Json.asInt(v);
  return s == null || s <= 0
      ? null
      : DateTime.fromMillisecondsSinceEpoch(s * 1000);
}

String? _text(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

JsonMap _map(Object? v) => v is JsonMap ? v : const {};

List<JsonMap> _list(Object? v) =>
    v is List ? v.whereType<JsonMap>().toList() : const [];

/// `ShopeeOrderDetail` (camelCase) → [HubOrder].
HubOrder shopeeOrderFromJson(JsonMap j) {
  final created = epochSeconds(j['createTime']) ?? DateTime.now();
  final updated = epochSeconds(j['updateTime']) ?? created;
  final address = _map(j['recipientAddress']);
  final logistics = _text(j['logisticsStatus']);
  final payment = _text(j['paymentMethod'])?.toLowerCase();
  final cod = j['cod'] is bool
      ? j['cod'] as bool
      : payment == null
      ? null
      : payment.contains('cod') || payment.contains('cash');
  return HubOrder(
    id: _text(j['orderSn']) ?? '',
    platform: Platform.shopee,
    rawStatus: _text(j['orderStatus']) ?? 'UNPAID',
    logisticsStatus: logistics,
    buyerName: _text(address['name']) ?? _text(j['buyerUsername']),
    buyerPhone: HubRules.maskPhone(_text(address['phone'])),
    shippingAddress: HubRules.maskAddress(_text(address['fullAddress'])),
    carrier: _text(j['shippingCarrier']),
    trackingNumber: _text(j['trackingNo']) ?? _text(j['trackingNumber']),
    createdAt: created,
    updatedAt: updated,
    shipBy: epochSeconds(j['shipByDate']),
    cancelRespondBy: epochSeconds(j['cancelRespondBy']),
    cancelReason: _text(j['buyerCancelReason']) ?? _text(j['cancelReason']),
    paymentCod: cod,
    handoverAt: logistics == 'LOGISTICS_HANDED_OVER' ? updated : null,
    totalAmount: Json.asDouble(j['totalAmount']) ?? 0,
    items: [
      for (final i in _list(j['items']))
        HubOrderItem(
          name: _text(i['itemName']) ?? '',
          sku:
              _text(i['modelSku']) ??
              _text(i['itemSku']) ??
              _text(i['modelId']) ??
              '—',
          variant: _text(i['modelName']),
          quantity: Json.asInt(i['quantityPurchased']) ?? 1,
          price:
              Json.asDouble(i['discountedPrice']) ??
              Json.asDouble(i['originalPrice']) ??
              0,
        ),
    ],
  );
}

/// `ShopeeOrderPageResponse` → [HubPage].
HubPage shopeePageFromJson(JsonMap j) {
  final next = _text(j['nextCursor']);
  final counts = j['statusCounts'];
  return HubPage(
    orders: [for (final o in _list(j['orders'])) shopeeOrderFromJson(o)],
    nextCursor: j['more'] == true ? next : null,
    totalCount: Json.asInt(j['totalCount']),
    statusCounts: counts is JsonMap
        ? {for (final e in counts.entries) e.key: ?Json.asInt(e.value)}
        : null,
  );
}

/// `TiktokOrderDetailResponse` (snake_case) → [HubOrder]. TikTok trả mỗi
/// đơn vị một dòng: gộp dòng cùng SKU và giá (web `groupItems`).
HubOrder tiktokOrderFromJson(JsonMap j) {
  final created = epochSeconds(j['create_time']) ?? DateTime.now();
  final updated = epochSeconds(j['update_time']) ?? created;
  final address = _map(j['recipient_address']);
  final rows = <String, HubOrderItem>{};
  for (final i in _list(j['line_items'])) {
    final price =
        Json.asDouble(i['sale_price']) ??
        Json.asDouble(i['original_price']) ??
        0;
    final key =
        '${_text(i['sku_id']) ?? _text(i['seller_sku']) ?? _text(i['id'])}::$price';
    final prev = rows[key];
    rows[key] = HubOrderItem(
      name: _text(i['product_name']) ?? '',
      sku: _text(i['seller_sku']) ?? _text(i['sku_id']) ?? '—',
      variant: _text(i['sku_name']),
      quantity: (prev?.quantity ?? 0) + (Json.asInt(i['quantity']) ?? 1),
      price: price,
    );
  }
  return HubOrder(
    id: _text(j['order_id']) ?? '',
    platform: Platform.tiktokShop,
    rawStatus: _text(j['order_status']) ?? 'UNPAID',
    buyerName: _text(address['name']) ?? _text(j['buyer_email']),
    buyerPhone: HubRules.maskPhone(_text(address['phone_number'])),
    shippingAddress: HubRules.maskAddress(_text(address['full_address'])),
    carrier: _text(j['shipping_provider']),
    trackingNumber: _text(j['tracking_number']),
    createdAt: created,
    updatedAt: updated,
    shipBy: epochSeconds(j['rts_sla_time']),
    cancelReason: _text(j['cancel_reason']),
    handoverAt: epochSeconds(j['rts_time']) ?? updated,
    totalAmount: Json.asDouble(_map(j['payment'])['total_amount']) ?? 0,
    items: rows.values.toList(),
  );
}

/// `OrderSearchResponse` → [HubPage]. BE có thể trả `orders` hoặc
/// `order_list`.
HubPage tiktokPageFromJson(JsonMap j) {
  final orders = _list(j['orders']).isNotEmpty
      ? _list(j['orders'])
      : _list(j['order_list']);
  return HubPage(
    orders: [for (final o in orders) tiktokOrderFromJson(o)],
    nextCursor: _text(j['next_page_token']),
    totalCount: Json.asInt(j['total_count']),
  );
}

String _joinAddress(JsonMap j) {
  final parts = <String>[];
  for (final k in ['address', 'district', 'city', 'state']) {
    final v = _text(j[k]);
    if (v != null && !parts.contains(v)) parts.add(v);
  }
  return parts.join(', ');
}

/// `ShippingParameter` → [ShippingParameter].
ShippingParameter shippingParameterFromJson(JsonMap j) => ShippingParameter(
  pickupAddresses: [
    for (final a in _list(j['pickupAddresses']))
      if (Json.asInt(a['addressId']) case final id?)
        PickupAddress(
          id: id,
          address: _joinAddress(a).isEmpty ? '#$id' : _joinAddress(a),
          slots: [
            for (final t in _list(a['timeSlots']))
              if (_text(t['pickupTimeId']) case final tid?)
                PickupTimeSlot(
                  id: tid,
                  date: epochSeconds(t['date']),
                  text: _text(t['timeText']) ?? '',
                ),
          ],
        ),
  ],
  dropoffBranches: [
    for (final b in _list(j['dropoffBranches']))
      if (Json.asInt(b['branchId']) case final id?)
        DropoffBranch(
          id: id,
          address: _joinAddress(b).isEmpty ? '#$id' : _joinAddress(b),
        ),
  ],
);

/// `EscrowDetail` → [EscrowDetail].
EscrowDetail escrowFromJson(JsonMap j) => EscrowDetail(
  orderOriginalPrice: Json.asDouble(j['orderOriginalPrice']),
  buyerTotalAmount: Json.asDouble(j['buyerTotalAmount']),
  shopeeShippingRebate: Json.asDouble(j['shopeeShippingRebate']),
  commissionFee: Json.asDouble(j['commissionFee']),
  sellerTransactionFee: Json.asDouble(j['sellerTransactionFee']),
  serviceFee: Json.asDouble(j['serviceFee']),
  reverseShippingFee: Json.asDouble(j['reverseShippingFee']),
  sellerReturnRefund: Json.asDouble(j['sellerReturnRefund']),
  escrowAmount: Json.asDouble(j['escrowAmount']),
);

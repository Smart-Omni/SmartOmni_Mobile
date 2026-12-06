import '../../../core/network/api_response.dart';
import '../../order_hub/data/hub_order_json.dart' show epochSeconds;
import '../domain/dispute.dart';
import '../domain/shopee_return.dart';
import '../domain/warehouse_return.dart';

String? _text(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

List<String> _strings(Object? v) =>
    v is List ? [for (final x in v) ?_text(x)] : const [];

/// `ReturnItem` (camelCase) như web `normalizeShopeeReturn`.
ShopeeReturnItem returnItemFromJson(JsonMap j) {
  final sku = _text(j['variationSku']);
  final model = Json.asInt(j['modelId']);
  final item = Json.asInt(j['itemId']);
  return ShopeeReturnItem(
    name: _text(j['name']) ?? '',
    sku:
        sku ??
        [
          model,
          item,
        ].whereType<int>().where((x) => x > 0).firstOrNull?.toString() ??
        '—',
    variant: sku == null && model != null && model > 0 ? '#$model' : null,
    quantity: Json.asInt(j['quantity']) ?? 1,
    price: Json.asDouble(j['itemPrice']) ?? 0,
    refundAmount: Json.asDouble(j['refundAmount']) ?? 0,
  );
}

/// `EnrichedShopeeReturn` / `ShopeeReturnDetail` → [ShopeeReturn]. Thời gian
/// là giây epoch.
ShopeeReturn shopeeReturnFromJson(JsonMap j) {
  final created = epochSeconds(j['createTime']) ?? DateTime.now();
  return ShopeeReturn(
    returnSn: _text(j['returnSn']) ?? '',
    orderSn: _text(j['orderSn']) ?? '',
    rawStatus: _text(j['status']) ?? 'REQUESTED',
    createdAt: created,
    updatedAt: epochSeconds(j['updateTime']),
    needsLogistics: j['needsLogistics'] != false,
    buyerUsername: _text(j['buyerUsername']),
    reason: _text(j['reason']) ?? '',
    textReason: _text(j['textReason']) ?? '',
    refundAmount: Json.asDouble(j['refundAmount']) ?? 0,
    reverseShippingFee: Json.asDouble(j['reverseShippingFee']) ?? 0,
    trackingNumber: _text(j['trackingNumber']),
    compensationStatus: _text(j['compensationStatus']),
    negotiationStatus: _text(j['negotiationStatus']),
    offerAmount: Json.asDouble(j['offerAmount']),
    offerReason: _text(j['offerReason']),
    isNfrExempt: j['isNfrExempt'] == true,
    dueDate: epochSeconds(j['dueDate']),
    disputeDueDate: epochSeconds(j['disputeDueDate']),
    expectedReturnDate: epochSeconds(j['expectedReturnDate']),
    reverseDeliveredAt: epochSeconds(j['reverseDeliveredAt']),
    buyerProofImages: _strings(j['buyerProofImages']),
    sellerProofImages: _strings(j['sellerProofImages']),
    rulingNotes: _text(j['rulingNotes']),
    items: [
      if (j['items'] case final List<Object?> items)
        for (final i in items.whereType<JsonMap>()) returnItemFromJson(i),
    ],
  );
}

/// `EnrichedReturnListResult { returnList, more, total }`.
ReturnPage returnPageFromJson(JsonMap j) => ReturnPage(
  returns: [
    if (j['returnList'] case final List<Object?> list)
      for (final r in list.whereType<JsonMap>()) shopeeReturnFromJson(r),
  ],
  more: j['more'] == true,
  total: Json.asInt(j['total']),
);

/// `[DisputeReasonOption { disputeReasonId, disputeName, disputeRequirement }]`.
/// Mã 0 (sàn thiếu trường) bị bỏ.
List<DisputeReason> disputeReasonsFromJson(Object? d) => [
  if (d case final List<Object?> list)
    for (final j in list.whereType<JsonMap>())
      if (Json.asInt(j['disputeReasonId']) case final id? when id > 0)
        DisputeReason(
          id: id,
          name: _text(j['disputeName']) ?? '#$id',
          requirement: _text(j['disputeRequirement']) ?? '',
        ),
];

/// `ConvertedImage { url, thumbnail }`; không có URL → `null`.
ConvertedImage? convertedImageFromJson(Object? d) {
  final j = d is JsonMap ? d : const <String, Object?>{};
  final url = _text(j['url']);
  return url == null
      ? null
      : ConvertedImage(url: url, thumbnail: _text(j['thumbnail']));
}

/// JSON thô của Shopee `query_proof`: `photo: [{ url, thumbnail }]`, có thể
/// bọc trong `response`. Lấy URL ảnh.
List<String> proofUrlsFromJson(Object? d) {
  final j = d is JsonMap ? d : const <String, Object?>{};
  final root = j['response'] is JsonMap ? j['response']! as JsonMap : j;
  final photos = root['photo'] ?? root['photos'] ?? root['image'];
  return [
    if (photos case final List<Object?> list)
      for (final p in list)
        if (p is JsonMap) ?_text(p['url']) else ?_text(p),
  ];
}

/// `ReturnDetailDto` (snake_case) của order-service.
WarehouseReturn warehouseReturnFromJson(JsonMap j) => WarehouseReturn(
  id: Json.asInt(j['id']) ?? 0,
  externalReturnId: _text(j['external_return_id']),
  platformOrderId: _text(j['platform_order_id']),
  orderId: Json.asInt(j['order_id']),
  platform: _text(j['platform']),
  returnType: _text(j['return_type']),
  status: _text(j['status']),
  marketplaceStatus: _text(j['marketplace_status']),
  inspectionResult: _text(j['inspection_result']),
  restocked: j['restocked'] == true,
  videoEvidenceUrl: _text(j['video_evidence_url']),
  items: [
    if (j['items'] case final List<Object?> items)
      for (final i in items.whereType<JsonMap>())
        WarehouseReturnItem(
          id: Json.asInt(i['id']) ?? 0,
          skuId: Json.asInt(i['sku_id']),
          externalItemId: _text(i['external_item_id']),
          itemName: _text(i['item_name']),
          quantityReturned: Json.asInt(i['quantity_returned']),
          quantityInspected: Json.asInt(i['quantity_inspected']),
        ),
  ],
);

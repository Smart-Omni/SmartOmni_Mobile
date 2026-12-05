import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../../core/models/platform.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../../../l10n/l10n.dart';
import '../../products/domain/catalog.dart' show SyncStillRunning;
import '../domain/fulfilment.dart';
import '../domain/hub_order.dart';
import '../domain/order_hub_repository.dart';
import 'hub_order_json.dart';

/// Gọi integration-service. Mọi API bọc `ApiResponse`.
class OrderHubRemoteRepository implements OrderHubRepository {
  OrderHubRemoteRepository(this._dio);

  final Dio _dio;

  /// Cỡ trang như web (BE Shopee tối đa 50).
  static const pageSize = 50;

  /// Đồng bộ chạy xong mới trả. Nginx production cắt ở 60s, chờ dư để nhận
  /// được 504 của nó (như đồng bộ sản phẩm, PR 2).
  static const syncTimeout = Duration(seconds: 70);

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<HubPage> fetchPage(Platform platform, {String? cursor}) =>
      _guard(() async {
        final c = cursor?.trim();
        switch (platform) {
          case Platform.shopee:
            final res = await _dio.get<Object?>(
              ApiPaths.shopeeOrdersPage,
              queryParameters: {
                'pageSize': pageSize,
                if (c != null && c.isNotEmpty) 'cursor': c,
              },
            );
            return unwrapResponse(
              res.data,
              (d) => shopeePageFromJson(d is JsonMap ? d : const {}),
            );
          case Platform.tiktokShop:
            final res = await _dio.get<Object?>(
              ApiPaths.tiktokOrders,
              queryParameters: {
                'pageSize': pageSize,
                if (c != null && c.isNotEmpty) 'pageToken': c,
              },
            );
            return unwrapResponse(
              res.data,
              (d) => tiktokPageFromJson(d is JsonMap ? d : const {}),
            );
        }
      });

  @override
  Future<HubSyncResult> sync(Platform platform) async {
    final options = Options(receiveTimeout: syncTimeout);
    try {
      switch (platform) {
        case Platform.shopee:
          final res = await _dio.post<Object?>(
            ApiPaths.shopeeOrdersBatchSync,
            queryParameters: {'pageSize': pageSize},
            options: options,
          );
          return unwrapResponse(
            res.data,
            (d) => ShopeeOrdersSynced(d is List ? d.length : 0),
          );
        case Platform.tiktokShop:
          final res = await _dio.post<Object?>(
            ApiPaths.tiktokOrdersSync,
            data: const <String, Object?>{},
            options: options,
          );
          return unwrapResponse(res.data, (d) {
            final j = d is JsonMap ? d : const <String, Object?>{};
            return TiktokOrdersSynced(
              totalFetched: Json.asInt(j['totalFetched']) ?? 0,
              enqueued: Json.asInt(j['enqueuedCount']) ?? 0,
              failed: Json.asInt(j['failedCount']) ?? 0,
            );
          });
      }
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (e.type == DioExceptionType.receiveTimeout ||
          status == 502 ||
          status == 504) {
        throw SyncStillRunning(platform);
      }
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<ShippingParameter> shippingParameter(String orderSn) =>
      _guard(() async {
        final res = await _dio.get<Object?>(
          '${ApiPaths.shopeeOrder(orderSn)}/shipping-parameter',
        );
        return unwrapResponse(
          res.data,
          (d) => shippingParameterFromJson(d is JsonMap ? d : const {}),
        );
      });

  @override
  Future<ShipResult> ship(String orderSn, ShipRequest request) =>
      _guard(() async {
        final res = await _dio.post<Object?>(
          '${ApiPaths.shopeeOrder(orderSn)}/ship',
          data: request.toJson(),
        );
        return unwrapResponse(res.data, (d) {
          final j = d is JsonMap ? d : const <String, Object?>{};
          final tracking = j['trackingNumber']?.toString().trim();
          return ShipResult(
            trackingNumber: tracking == null || tracking.isEmpty
                ? null
                : tracking,
          );
        });
      });

  @override
  Future<Uint8List> shippingDocument(String orderSn) async {
    try {
      final res = await _dio.get<List<int>>(
        '${ApiPaths.shopeeOrder(orderSn)}/shipping-document',
        options: Options(
          responseType: ResponseType.bytes,
          headers: {'Accept': 'application/pdf, application/json'},
        ),
      );
      return Uint8List.fromList(res.data ?? const []);
    } on DioException catch (e) {
      // Lỗi trả JSON `ApiResponse` nhưng đã nhận dạng byte: đọc lại để lấy
      // thông điệp của BE.
      final data = e.response?.data;
      if (data is List<int>) {
        try {
          e.response!.data = jsonDecode(utf8.decode(data));
        } catch (_) {}
      }
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<void> handover(String orderSn) => _guard(() async {
    final res = await _dio.post<Object?>(
      '${ApiPaths.shopeeOrder(orderSn)}/handover',
    );
    final done = unwrapResponse(
      res.data,
      (d) => d is JsonMap ? d['handedOver'] != false : true,
    );
    if (!done) throw const HubActionRejected();
  });

  /// POST [path] với [body]; trường [flag] của kết quả là `false` → ném
  /// `HubActionRejected` (web kiểm tra y như vậy).
  Future<void> _postChecked(
    String path,
    Map<String, Object?> body,
    String flag,
  ) => _guard(() async {
    final res = await _dio.post<Object?>(path, data: body);
    final ok = unwrapResponse(
      res.data,
      (d) => d is JsonMap ? d[flag] != false : true,
    );
    if (!ok) throw const HubActionRejected();
  });

  @override
  Future<void> cancel(String orderSn, ShopeeCancelReason reason) =>
      _postChecked('${ApiPaths.shopeeOrder(orderSn)}/cancel', {
        'cancelReason': reason.code,
      }, 'canceled');

  @override
  Future<void> handleBuyerCancellation(
    String orderSn, {
    required bool accept,
  }) => _postChecked('${ApiPaths.shopeeOrder(orderSn)}/handle-cancellation', {
    'operation': accept ? 'ACCEPT' : 'REJECT',
  }, 'success');

  @override
  Future<EscrowDetail> escrow(String orderSn) => _guard(() async {
    final res = await _dio.get<Object?>(
      '${ApiPaths.shopeeOrder(orderSn)}/escrow',
    );
    return unwrapResponse(
      res.data,
      (d) => escrowFromJson(d is JsonMap ? d : const {}),
    );
  });

  @override
  Future<HubOrder> tiktokOrder(String orderId) => _guard(() async {
    final res = await _dio.get<Object?>(ApiPaths.tiktokOrder(orderId));
    return unwrapResponse(res.data, (d) {
      final first = switch (d) {
        final List<Object?> l => l.whereType<JsonMap>().firstOrNull,
        final JsonMap m => m,
        _ => null,
      };
      if (first == null) {
        throw ApiException(
          type: ApiErrorType.notFound,
          message: appL10n.hubOrderNotFound,
          statusCode: 404,
        );
      }
      return tiktokOrderFromJson(first);
    });
  });
}

/// Đơn mẫu của cả hai sàn, đủ các nhóm. Thao tác (PR này) đổi trạng thái
/// trong bộ nhớ.
class OrderHubMockRepository implements OrderHubRepository {
  OrderHubMockRepository({DateTime Function()? clock})
    : _now = clock ?? DateTime.now {
    _orders = _seed(_now());
  }

  final DateTime Function() _now;
  late List<HubOrder> _orders;

  /// Cỡ trang nhỏ để thấy cuộn tải thêm.
  static const pageSize = 8;

  List<HubOrder> get orders => List.unmodifiable(_orders);

  @override
  Future<HubPage> fetchPage(Platform platform, {String? cursor}) async {
    await MockDelay.short();
    final all = [
      for (final o in _orders)
        if (o.platform == platform) o,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final start = int.tryParse(cursor ?? '') ?? 0;
    final end = (start + pageSize).clamp(0, all.length);
    final first = start == 0;
    return HubPage(
      orders: all.sublist(start.clamp(0, all.length), end),
      nextCursor: end < all.length ? '$end' : null,
      totalCount: first ? all.length : null,
      statusCounts: first && platform == Platform.shopee
          ? {
              for (final o in all)
                o.rawStatus: all
                    .where((x) => x.rawStatus == o.rawStatus)
                    .length,
            }
          : null,
    );
  }

  @override
  Future<HubSyncResult> sync(Platform platform) async {
    await MockDelay.long();
    final n = _orders.where((o) => o.platform == platform).length;
    return switch (platform) {
      Platform.shopee => ShopeeOrdersSynced(n),
      Platform.tiktokShop => TiktokOrdersSynced(
        totalFetched: n,
        enqueued: n,
        failed: 0,
      ),
    };
  }

  HubOrder _find(String orderSn) => _orders.firstWhere((o) => o.id == orderSn);

  void _replace(HubOrder next) =>
      _orders = [for (final o in _orders) o.id == next.id ? next : o];

  @override
  Future<ShippingParameter> shippingParameter(String orderSn) async {
    await MockDelay.short();
    final day = DateTime(_now().year, _now().month, _now().day + 1);
    return ShippingParameter(
      pickupAddresses: [
        PickupAddress(
          id: 101,
          address: '12 Lê Lợi, Quận 1, TP. Hồ Chí Minh',
          slots: [
            PickupTimeSlot(id: 'slot-am', date: day, text: '08:00 - 12:00'),
            PickupTimeSlot(id: 'slot-pm', date: day, text: '13:00 - 17:00'),
          ],
        ),
        const PickupAddress(id: 102, address: 'Kho Thủ Đức, TP. Hồ Chí Minh'),
      ],
      dropoffBranches: const [
        DropoffBranch(id: 201, address: 'SPX Bưu cục Quận 1'),
        DropoffBranch(id: 202, address: 'SPX Bưu cục Quận 3'),
      ],
    );
  }

  @override
  Future<ShipResult> ship(String orderSn, ShipRequest request) async {
    await MockDelay.short();
    final o = _find(orderSn);
    final tracking = 'SPXVN${orderSn.hashCode.abs() % 10000000000}';
    _replace(o.copyWith(rawStatus: 'PROCESSED', trackingNumber: tracking));
    return ShipResult(trackingNumber: tracking);
  }

  @override
  Future<Uint8List> shippingDocument(String orderSn) async {
    await MockDelay.short();
    final data = await rootBundle.load('assets/mock/shipping_label_sample.pdf');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  @override
  Future<void> handover(String orderSn) async {
    await MockDelay.short();
    final now = _now();
    _replace(
      _find(orderSn).copyWith(
        logisticsStatus: 'LOGISTICS_HANDED_OVER',
        updatedAt: now,
        handoverAt: now,
      ),
    );
  }

  @override
  Future<void> cancel(String orderSn, ShopeeCancelReason reason) async {
    await MockDelay.short();
    _replace(
      _find(orderSn).copyWith(
        rawStatus: 'CANCELLED',
        cancelReason: reason.code,
        updatedAt: _now(),
      ),
    );
  }

  @override
  Future<void> handleBuyerCancellation(
    String orderSn, {
    required bool accept,
  }) async {
    await MockDelay.short();
    _replace(
      _find(orderSn).copyWith(
        rawStatus: accept ? 'CANCELLED' : 'READY_TO_SHIP',
        updatedAt: _now(),
      ),
    );
  }

  @override
  Future<EscrowDetail> escrow(String orderSn) async {
    await MockDelay.short();
    final total = _find(orderSn).totalAmount;
    final commission = (total * 0.04).roundToDouble();
    final transaction = (total * 0.05).roundToDouble();
    final service = (total * 0.03).roundToDouble();
    return EscrowDetail(
      orderOriginalPrice: total,
      buyerTotalAmount: total + 15000,
      shopeeShippingRebate: 15000,
      commissionFee: commission,
      sellerTransactionFee: transaction,
      serviceFee: service,
      reverseShippingFee: 0,
      sellerReturnRefund: 0,
      escrowAmount: total - commission - transaction - service,
    );
  }

  @override
  Future<HubOrder> tiktokOrder(String orderId) async {
    await MockDelay.short();
    return _find(orderId);
  }

  static List<HubOrder> _seed(DateTime now) {
    HubOrder shopee(
      String id,
      String status, {
      required Duration age,
      Duration? shipIn,
      Duration? respondIn,
      Duration? idle,
      String? tracking,
      String? logistics,
      String? cancelReason,
      required List<HubOrderItem> items,
      String buyer = 'Nguyễn Văn An',
    }) {
      final created = now.subtract(age);
      final updated = idle == null ? created : now.subtract(idle);
      return HubOrder(
        id: id,
        platform: Platform.shopee,
        rawStatus: status,
        logisticsStatus: logistics,
        buyerName: buyer,
        buyerPhone: HubRules.maskPhone('0901234567'),
        shippingAddress: HubRules.maskAddress(
          '12 Lê Lợi, Phường Bến Nghé, Quận 1, TP. Hồ Chí Minh',
        ),
        carrier: 'SPX Express',
        trackingNumber: tracking,
        createdAt: created,
        updatedAt: updated,
        shipBy: shipIn == null ? null : now.add(shipIn),
        cancelRespondBy: respondIn == null ? null : now.add(respondIn),
        cancelReason: cancelReason,
        paymentCod: true,
        handoverAt: logistics == 'LOGISTICS_HANDED_OVER' ? updated : null,
        totalAmount: items.fold(0, (s, i) => s + i.amount),
        items: items,
      );
    }

    const serum = HubOrderItem(
      name: 'Serum Vitamin C 30ml',
      sku: 'SRM-VC-30',
      variant: '30ml',
      quantity: 1,
      price: 289000,
    );
    const cream = HubOrderItem(
      name: 'Kem chống nắng SPF50',
      sku: 'KCN-50',
      variant: '50ml',
      quantity: 2,
      price: 159000,
    );
    const toner = HubOrderItem(
      name: 'Toner hoa hồng',
      sku: 'TNR-HH-150',
      quantity: 1,
      price: 129000,
    );

    HubOrder tiktok(
      String id,
      String status, {
      required Duration age,
      Duration? shipIn,
      Duration? idle,
      String? tracking,
      required List<HubOrderItem> items,
    }) {
      final created = now.subtract(age);
      final updated = idle == null ? created : now.subtract(idle);
      return HubOrder(
        id: id,
        platform: Platform.tiktokShop,
        rawStatus: status,
        buyerName: 'Trần Thị Bình',
        buyerPhone: HubRules.maskPhone('0912345678'),
        shippingAddress: HubRules.maskAddress(
          '45 Nguyễn Huệ, Phường Bến Nghé, Quận 1, TP. Hồ Chí Minh',
        ),
        carrier: 'J&T Express',
        trackingNumber: tracking,
        createdAt: created,
        updatedAt: updated,
        shipBy: shipIn == null ? null : now.add(shipIn),
        handoverAt: updated,
        totalAmount: items.fold(0, (s, i) => s + i.amount),
        items: items,
      );
    }

    return [
      shopee(
        '2612060001SPE',
        'READY_TO_SHIP',
        age: const Duration(hours: 30),
        shipIn: const Duration(hours: -2),
        items: const [serum],
      ),
      shopee(
        '2612060002SPE',
        'READY_TO_SHIP',
        age: const Duration(hours: 20),
        shipIn: const Duration(hours: 3),
        items: const [cream, toner],
        buyer: 'Lê Thị Cúc',
      ),
      shopee(
        '2612060003SPE',
        'READY_TO_SHIP',
        age: const Duration(hours: 2),
        shipIn: const Duration(hours: 40),
        items: const [toner],
        buyer: 'Phạm Minh Đức',
      ),
      shopee(
        '2612050004SPE',
        'PROCESSED',
        age: const Duration(hours: 26),
        tracking: 'SPXVN0123456789',
        items: const [serum, cream],
      ),
      shopee(
        '2612040005SPE',
        'PROCESSED',
        age: const Duration(days: 2),
        idle: const Duration(hours: 30),
        tracking: 'SPXVN0123456790',
        logistics: 'LOGISTICS_HANDED_OVER',
        items: const [cream],
        buyer: 'Võ Thanh Hà',
      ),
      shopee(
        '2612050006SPE',
        'IN_CANCEL',
        age: const Duration(hours: 10),
        shipIn: const Duration(hours: 30),
        respondIn: const Duration(hours: 20),
        cancelReason: 'CUSTOMER_REQUEST',
        items: const [serum],
        buyer: 'Đỗ Thu Trang',
      ),
      shopee(
        '2611300007SPE',
        'SHIPPED',
        age: const Duration(days: 6),
        idle: const Duration(hours: 80),
        tracking: 'SPXVN0123456791',
        items: const [toner],
      ),
      shopee(
        '2612030008SPE',
        'TO_CONFIRM_RECEIVE',
        age: const Duration(days: 3),
        idle: const Duration(hours: 12),
        tracking: 'SPXVN0123456792',
        items: const [cream],
      ),
      shopee(
        '2611250009SPE',
        'COMPLETED',
        age: const Duration(days: 11),
        idle: const Duration(days: 5),
        tracking: 'SPXVN0123456793',
        items: const [serum],
      ),
      shopee(
        '2611200010SPE',
        'CANCELLED',
        age: const Duration(days: 16),
        cancelReason: 'OUT_OF_STOCK',
        items: const [toner],
      ),
      shopee(
        '2611280011SPE',
        'TO_RETURN',
        age: const Duration(days: 8),
        idle: const Duration(days: 1),
        tracking: 'SPXVN0123456794',
        items: const [cream],
      ),
      tiktok(
        '577001234567890001',
        'AWAITING_SHIPMENT',
        age: const Duration(hours: 5),
        shipIn: const Duration(hours: 19),
        items: const [serum],
      ),
      tiktok(
        '577001234567890002',
        'AWAITING_COLLECTION',
        age: const Duration(days: 1),
        idle: const Duration(hours: 6),
        tracking: 'JTVN000111222',
        items: const [cream],
      ),
      tiktok(
        '577001234567890003',
        'IN_TRANSIT',
        age: const Duration(days: 2),
        idle: const Duration(hours: 20),
        tracking: 'JTVN000111223',
        items: const [toner, serum],
      ),
      tiktok(
        '577001234567890004',
        'COMPLETED',
        age: const Duration(days: 9),
        idle: const Duration(days: 4),
        tracking: 'JTVN000111224',
        items: const [cream],
      ),
    ];
  }
}

import 'package:dio/dio.dart';

import '../../../core/models/platform.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/mock_delay.dart';
import '../../products/domain/catalog.dart' show SyncStillRunning;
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

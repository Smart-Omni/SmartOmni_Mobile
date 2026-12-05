import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/features/order_hub/data/hub_order_json.dart';
import 'package:smartomni_mobile/features/order_hub/data/order_hub_repositories.dart';
import 'package:smartomni_mobile/features/order_hub/domain/hub_order.dart';
import 'package:smartomni_mobile/features/products/domain/catalog.dart';

import '../helpers/fake_backend.dart';

final _now = DateTime(2026, 12, 6, 14);

int _sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

HubOrder _order(
  String status, {
  Platform platform = Platform.shopee,
  DateTime? shipBy,
  DateTime? respondBy,
  DateTime? updated,
  String? logistics,
  String? tracking,
  List<HubOrderItem> items = const [],
}) => HubOrder(
  id: 'SN-$status',
  platform: platform,
  rawStatus: status,
  logisticsStatus: logistics,
  createdAt: _now.subtract(const Duration(days: 1)),
  updatedAt: updated ?? _now,
  shipBy: shipBy,
  cancelRespondBy: respondBy,
  handoverAt: logistics == 'LOGISTICS_HANDED_OVER' ? updated : null,
  trackingNumber: tracking,
  totalAmount: 100000,
  items: items,
);

Map<String, Object?> _shopeeJson(String sn, String status) => {
  'orderSn': sn,
  'orderStatus': status,
  'totalAmount': 250000.0,
  'buyerUsername': 'buyer01',
  'recipientAddress': {
    'name': 'Nguyễn An',
    'phone': '84901234567',
    'fullAddress': '12 Lê Lợi, Quận 1, TP. HCM',
  },
  'items': [
    {
      'itemName': 'Serum',
      'itemSku': 'SRM',
      'modelSku': 'SRM-30',
      'modelName': '30ml',
      'quantityPurchased': 2,
      'originalPrice': 150000,
      'discountedPrice': 125000,
    },
  ],
  'shipByDate': _sec(_now.add(const Duration(hours: 3))),
  'createTime': _sec(_now.subtract(const Duration(hours: 5))),
  'updateTime': _sec(_now.subtract(const Duration(hours: 1))),
  'trackingNo': null,
  'cod': true,
};

void main() {
  group('HubStatusMeta như web', () {
    test('Shopee: nhóm và thao tác', () {
      final rts = HubStatusMeta.shopee('READY_TO_SHIP');
      expect(rts.stage, HubStage.toPrepare);
      expect(rts.canPrepare && rts.canCancel, isTrue);

      final processed = HubStatusMeta.shopee('PROCESSED');
      expect(processed.stage, HubStage.readyPickup);
      expect(processed.canHandover && processed.canCancel, isTrue);
      expect(processed.hasLabel, isTrue);

      final handed = HubStatusMeta.shopee('PROCESSED', handedOver: true);
      expect(handed.canHandover || handed.canCancel, isFalse);

      expect(HubStatusMeta.shopee('IN_CANCEL').isCancelRequest, isTrue);
      expect(HubStatusMeta.shopee('UNPAID').stage, HubStage.all);
      expect(HubStatusMeta.shopee('UNPAID').canCancel, isTrue);
      expect(
        HubStatusMeta.shopee('TO_CONFIRM_RECEIVE').stage,
        HubStage.shipping,
      );
      expect(HubStatusMeta.shopee('TO_RETURN').stage, HubStage.returned);
      expect(HubStatusMeta.shopee('LẠ').stage, HubStage.all);
    });

    test('TikTok: chỉ xem, không bật thao tác', () {
      for (final s in [
        'UNPAID',
        'AWAITING_SHIPMENT',
        'AWAITING_COLLECTION',
        'IN_TRANSIT',
        'DELIVERED',
      ]) {
        final m = HubStatusMeta.tiktok(s);
        expect(
          m.canPrepare || m.canCancel || m.canHandover,
          isFalse,
          reason: s,
        );
      }
      expect(
        HubStatusMeta.tiktok('AWAITING_SHIPMENT').stage,
        HubStage.toPrepare,
      );
      expect(HubStatusMeta.tiktok('DELIVERED').stage, HubStage.shipping);
    });
  });

  group('HubRules', () {
    test('SLA: quá hạn / < 6 giờ / ≤ 24 giờ / còn lâu; chỉ đơn chờ chuẩn bị '
        'hoặc yêu cầu hủy', () {
      SlaBucket? bucket(Duration d) => HubRules.sla(
        _order('READY_TO_SHIP', shipBy: _now.add(d)),
        _now,
      )?.bucket;
      expect(bucket(const Duration(minutes: -5)), SlaBucket.overdue);
      expect(bucket(const Duration(hours: 5)), SlaBucket.critical);
      expect(bucket(const Duration(hours: 20)), SlaBucket.today);
      expect(bucket(const Duration(hours: 30)), SlaBucket.normal);

      // Yêu cầu hủy: hạn là hạn trả lời, không phải hạn giao.
      final cancel = HubRules.sla(
        _order(
          'IN_CANCEL',
          shipBy: _now.add(const Duration(days: 2)),
          respondBy: _now.add(const Duration(hours: 2)),
        ),
        _now,
      );
      expect(cancel?.bucket, SlaBucket.critical);

      expect(HubRules.sla(_order('SHIPPED', shipBy: _now), _now), isNull);
    });

    test(
      'tồn đọng: chờ lấy ≥ 24 giờ sau bàn giao, đang giao đứng ≥ 72 giờ',
      () {
        final pickup = HubRules.stuck(
          _order(
            'PROCESSED',
            logistics: 'LOGISTICS_HANDED_OVER',
            updated: _now.subtract(const Duration(hours: 30)),
          ),
          _now,
        );
        expect(pickup?.kind, StuckKind.pickup);
        expect(pickup?.idleHours, 30);
        // Chưa bàn giao: không tính.
        expect(HubRules.stuck(_order('PROCESSED'), _now), isNull);

        final transit = HubRules.stuck(
          _order('SHIPPED', updated: _now.subtract(const Duration(hours: 80))),
          _now,
        );
        expect(transit?.kind, StuckKind.transit);
        expect(
          HubRules.stuck(
            _order(
              'SHIPPED',
              updated: _now.subtract(const Duration(hours: 70)),
            ),
            _now,
          ),
          isNull,
        );
        expect(
          HubRules.stuck(
            _order(
              'IN_TRANSIT',
              platform: Platform.tiktokShop,
              updated: _now.subtract(const Duration(hours: 100)),
            ),
            _now,
          )?.kind,
          StuckKind.transit,
        );
      },
    );

    test('đếm theo nhóm: dùng statusCounts của Shopee khi có', () {
      final orders = [
        _order('READY_TO_SHIP'),
        _order('SHIPPED', updated: _now.subtract(const Duration(hours: 90))),
      ];
      final local = HubRules.counts(orders, now: _now);
      expect(local[HubStage.all], 2);
      expect(local[HubStage.toPrepare], 1);
      expect(local[HubStage.stuck], 1);

      final server = HubRules.counts(
        orders,
        now: _now,
        statusCounts: {'READY_TO_SHIP': 12, 'UNPAID': 3, 'IN_CANCEL': 2},
      );
      expect(server[HubStage.all], 17);
      expect(server[HubStage.toPrepare], 12);
      expect(server[HubStage.cancelRequest], 2);
      // Tồn đọng vẫn đếm trên đơn đã tải.
      expect(server[HubStage.stuck], 1);
    });

    test('lọc + tìm (mã, SKU, tên) + sắp hạn gần nhất trước', () {
      final orders = [
        _order('READY_TO_SHIP', shipBy: _now.add(const Duration(hours: 30))),
        HubOrder(
          id: 'SN-URGENT',
          platform: Platform.shopee,
          rawStatus: 'READY_TO_SHIP',
          createdAt: _now,
          updatedAt: _now,
          shipBy: _now.add(const Duration(hours: 1)),
          totalAmount: 1,
          items: const [
            HubOrderItem(name: 'Kem', sku: 'KCN-50', quantity: 1, price: 1),
          ],
        ),
        _order('COMPLETED'),
      ];
      final prep = HubRules.visible(
        orders,
        stage: HubStage.toPrepare,
        query: '',
        now: _now,
      );
      expect(prep.map((o) => o.id), ['SN-URGENT', 'SN-READY_TO_SHIP']);
      expect(
        HubRules.visible(
          orders,
          stage: HubStage.all,
          query: 'kcn',
          now: _now,
        ).single.id,
        'SN-URGENT',
      );
    });

    test('che SĐT và địa chỉ như web', () {
      expect(HubRules.maskPhone('84901234567'), '849****567');
      expect(HubRules.maskPhone('1234567'), '12****67');
      expect(HubRules.maskPhone('123'), '****');
      expect(HubRules.maskPhone('84*****67'), '84*****67');
      expect(HubRules.maskPhone(''), isNull);
      expect(
        HubRules.maskAddress('12 Lê Lợi, Quận 1, TP. HCM'),
        '******, Quận 1, TP. HCM',
      );
      expect(HubRules.maskAddress('Hà Nội'), '****');
      expect(HubRules.maskAddress('KhuCongNghiepTanBinh'), 'Kh****Binh');
    });
  });

  group('JSON từ BE', () {
    test('ShopeeOrderDetail: giờ epoch, giá sau giảm, che SĐT', () {
      final o = shopeeOrderFromJson(_shopeeJson('SN1', 'READY_TO_SHIP'));
      expect(o.id, 'SN1');
      expect(o.buyerName, 'Nguyễn An');
      expect(o.buyerPhone, '849****567');
      expect(o.shippingAddress, '******, Quận 1, TP. HCM');
      expect(o.shipBy, _now.add(const Duration(hours: 3)));
      expect(o.items.single.sku, 'SRM-30');
      expect(o.items.single.price, 125000);
      expect(o.itemCount, 2);
      expect(o.paymentCod, isTrue);
    });

    test(
      'trang Shopee: hết trang khi more=false; statusCounts chỉ trang đầu',
      () {
        final page = shopeePageFromJson({
          'orders': [_shopeeJson('SN1', 'UNPAID')],
          'more': true,
          'nextCursor': '50',
          'totalCount': 120,
          'statusCounts': {'UNPAID': 3, 'READY_TO_SHIP': 117},
        });
        expect(page.nextCursor, '50');
        expect(page.totalCount, 120);
        expect(page.statusCounts, {'UNPAID': 3, 'READY_TO_SHIP': 117});

        final last = shopeePageFromJson({
          'orders': const [],
          'more': false,
          'nextCursor': '',
          'totalCount': null,
          'statusCounts': null,
        });
        expect(last.nextCursor, isNull);
        expect(last.statusCounts, isNull);
      },
    );

    test('TikTok: gộp dòng cùng SKU và giá, tiền dạng chuỗi', () {
      final page = tiktokPageFromJson({
        'next_page_token': 'tok2',
        'total_count': 9,
        'order_list': [
          {
            'order_id': '5770001',
            'order_status': 'AWAITING_SHIPMENT',
            'payment': {'total_amount': '318000'},
            'recipient_address': {
              'name': 'Bình',
              'phone_number': '0912345678',
              'full_address': '45 Nguyễn Huệ, Quận 1',
            },
            'line_items': [
              for (var i = 0; i < 2; i++)
                {
                  'id': 'li$i',
                  'product_name': 'Kem',
                  'sku_id': 'sku1',
                  'seller_sku': 'KCN-50',
                  'sale_price': '159000',
                },
            ],
            'create_time': _sec(_now),
            'rts_sla_time': _sec(_now.add(const Duration(hours: 10))),
          },
        ],
      });
      final o = page.orders.single;
      expect(page.nextCursor, 'tok2');
      expect(page.totalCount, 9);
      expect(o.platform, Platform.tiktokShop);
      expect(o.totalAmount, 318000);
      expect(o.items.single.quantity, 2);
      expect(o.items.single.sku, 'KCN-50');
      expect(o.buyerPhone, '091****678');
    });
  });

  group('OrderHubRemoteRepository', () {
    test('Shopee: trang đầu không gửi cursor, trang sau gửi cursor', () async {
      final backend = FakeBackend(
        (o) async => (
          200,
          ok({
            'orders': [_shopeeJson('SN1', 'UNPAID')],
            'more': false,
            'nextCursor': '',
          }),
        ),
      );
      final repo = OrderHubRemoteRepository(fakeDio(backend));
      await repo.fetchPage(Platform.shopee);
      await repo.fetchPage(Platform.shopee, cursor: '50');
      expect(backend.requests[0].path, ApiPaths.shopeeOrdersPage);
      expect(backend.requests[0].queryParameters, {'pageSize': 50});
      expect(backend.requests[1].queryParameters, {
        'pageSize': 50,
        'cursor': '50',
      });
    });

    test('TikTok: GET /tiktok/orders với pageToken', () async {
      final backend = FakeBackend(
        (o) async => (200, ok({'orders': const [], 'next_page_token': ''})),
      );
      final repo = OrderHubRemoteRepository(fakeDio(backend));
      final page = await repo.fetchPage(Platform.tiktokShop, cursor: 'tok');
      expect(backend.requests.single.path, ApiPaths.tiktokOrders);
      expect(backend.requests.single.queryParameters['pageToken'], 'tok');
      expect(page.nextCursor, isNull);
    });

    test('đồng bộ: Shopee đếm đơn, TikTok đọc enqueuedCount', () async {
      final backend = FakeBackend((o) async {
        if (o.path == ApiPaths.shopeeOrdersBatchSync) {
          expect(o.method, 'POST');
          expect(o.receiveTimeout, const Duration(seconds: 70));
          return (200, ok([{}, {}, {}]));
        }
        expect(o.path, ApiPaths.tiktokOrdersSync);
        return (
          200,
          ok({'totalFetched': 10, 'enqueuedCount': 8, 'failedCount': 2}),
        );
      });
      final repo = OrderHubRemoteRepository(fakeDio(backend));
      expect((await repo.sync(Platform.shopee) as ShopeeOrdersSynced).count, 3);
      final t = await repo.sync(Platform.tiktokShop) as TiktokOrdersSynced;
      expect((t.enqueued, t.totalFetched, t.failed), (8, 10, 2));
    });

    test('đồng bộ: 504/502/hết giờ chờ → SyncStillRunning', () async {
      late (int, Object?) reply;
      var timeout = false;
      final backend = FakeBackend((o) async {
        if (timeout) {
          throw DioException(
            requestOptions: o,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return reply;
      });
      final repo = OrderHubRemoteRepository(fakeDio(backend));
      for (final status in [502, 504]) {
        reply = (status, '<html>Gateway</html>');
        await expectLater(
          repo.sync(Platform.shopee),
          throwsA(isA<SyncStillRunning>()),
        );
      }
      timeout = true;
      await expectLater(
        repo.sync(Platform.tiktokShop),
        throwsA(isA<SyncStillRunning>()),
      );
      timeout = false;
      reply = (400, apiError('Chưa kết nối Shopee'));
      await expectLater(
        repo.sync(Platform.shopee),
        throwsA(isNot(isA<SyncStillRunning>())),
      );
    });
  });
}

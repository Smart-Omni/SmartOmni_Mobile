import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/features/order_hub/data/order_hub_repositories.dart';
import 'package:smartomni_mobile/features/order_hub/domain/fulfilment.dart';
import 'package:smartomni_mobile/features/order_hub/presentation/order_hub_providers.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

final _now = DateTime(2026, 12, 6, 14);

int _sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

String _status(WidgetTester tester) =>
    tester.widget<SoStatusTag>(find.byKey(const Key('hub_status'))).label;

Future<void> _openMock(
  WidgetTester tester,
  String id, {
  bool tiktok = false,
}) async {
  await loginAs(
    tester,
    'admin@demo.vn',
    tallView: true,
    overrides: [
      clockProvider.overrideWithValue(() => _now),
      orderHubRepositoryProvider.overrideWithValue(
        OrderHubMockRepository(clock: () => _now),
      ),
    ],
  );
  await tester.tap(find.byKey(const Key('nav_orders')));
  await tester.pumpAndSettle();
  if (tiktok) {
    await tapVisible(tester, find.text('TikTok Shop').first);
  } else {
    await tapVisible(tester, find.byKey(const Key('hub_load_more')));
  }
  await tapVisible(tester, find.byKey(Key('hub_order_$id')));
}

void main() {
  group('mock', () {
    testWidgets('yêu cầu hủy: Từ chối → giữ đơn, quay về Chờ chuẩn bị', (
      tester,
    ) async {
      await _openMock(tester, '2612050006SPE');
      expect(_status(tester), 'Yêu cầu hủy');
      expect(
        find.byKey(const Key('hub_cancel_request_banner')),
        findsOneWidget,
      );
      expect(find.text('Lý do: Người mua yêu cầu'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('hub_reject_cancel')));
      expect(find.text('Từ chối yêu cầu hủy?'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('hub_confirm_ok')));

      expect(
        find.text('Đã xử lý yêu cầu hủy đơn của người mua.'),
        findsOneWidget,
      );
      expect(_status(tester), 'Chờ chuẩn bị');
      expect(find.byKey(const Key('hub_prepare')), findsOneWidget);
    });

    testWidgets('yêu cầu hủy: Chấp nhận → Đã hủy, không còn nút', (
      tester,
    ) async {
      await _openMock(tester, '2612050006SPE');
      await tapVisible(tester, find.byKey(const Key('hub_accept_cancel')));
      await tapVisible(tester, find.byKey(const Key('hub_confirm_ok')));
      expect(_status(tester), 'Đã hủy');
      expect(find.byKey(const Key('hub_accept_cancel')), findsNothing);
      expect(find.byKey(const Key('hub_cancel')), findsNothing);
    });

    testWidgets('shop hủy đơn: chọn lý do, xác nhận → Đã hủy', (tester) async {
      await _openMock(tester, '2612060003SPE');
      await tapVisible(tester, find.byKey(const Key('hub_cancel')));
      expect(find.text('Hủy đơn Shopee'), findsOneWidget);
      await tapVisible(
        tester,
        find.byKey(const Key('cancel_reason_CUSTOMER_REQUEST')),
      );
      await tapVisible(tester, find.byKey(const Key('cancel_submit')));

      expect(find.text('Đã hủy đơn hàng 2612060003SPE.'), findsOneWidget);
      expect(_status(tester), 'Đã hủy');
      expect(find.byKey(const Key('hub_cancel')), findsNothing);
      expect(find.byKey(const Key('hub_prepare')), findsNothing);
    });

    testWidgets('đã bàn giao thì không hủy được; Tiền về hiện bảng khoản', (
      tester,
    ) async {
      await _openMock(tester, '2612040005SPE');
      expect(find.byKey(const Key('hub_cancel')), findsNothing);

      await tapVisible(tester, find.byKey(const Key('hub_escrow')));
      expect(find.byKey(const Key('escrow_table')), findsOneWidget);
      expect(find.text('Phí hoa hồng'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('escrow_payout')),
          matching: find.text('Doanh thu dự kiến'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('TikTok: chỉ xem + Đồng bộ đơn, không có Tiền về / Hủy', (
      tester,
    ) async {
      await _openMock(tester, '577001234567890002', tiktok: true);
      expect(find.byKey(const Key('hub_escrow')), findsNothing);
      expect(find.byKey(const Key('hub_cancel')), findsNothing);
      expect(find.byKey(const Key('hub_print')), findsNothing);
      await tapVisible(tester, find.byKey(const Key('hub_tiktok_sync')));
      expect(
        find.text('Đã đưa 4/4 đơn TikTok vào hàng đợi đồng bộ.'),
        findsOneWidget,
      );
    });
  });

  group('OrderHubRemoteRepository hủy / tiền về / TikTok', () {
    test('cancel + handle-cancellation: body như web, cờ false → '
        'HubActionRejected', () async {
      var okFlag = true;
      final bodies = <Object?>[];
      final backend = FakeBackend((o) async {
        bodies.add(o.data);
        return (
          200,
          ok({'orderSn': 'SN1', 'canceled': okFlag, 'success': okFlag}),
        );
      });
      final repo = OrderHubRemoteRepository(fakeDio(backend));
      await repo.cancel('SN1', ShopeeCancelReason.customerRequest);
      await repo.handleBuyerCancellation('SN1', accept: true);
      await repo.handleBuyerCancellation('SN1', accept: false);
      expect(backend.requests.map((r) => r.path), [
        '${ApiPaths.shopeeOrder('SN1')}/cancel',
        '${ApiPaths.shopeeOrder('SN1')}/handle-cancellation',
        '${ApiPaths.shopeeOrder('SN1')}/handle-cancellation',
      ]);
      expect(bodies, [
        {'cancelReason': 'CUSTOMER_REQUEST'},
        {'operation': 'ACCEPT'},
        {'operation': 'REJECT'},
      ]);

      okFlag = false;
      await expectLater(
        repo.cancel('SN1', ShopeeCancelReason.outOfStock),
        throwsA(isA<HubActionRejected>()),
      );
      await expectLater(
        repo.handleBuyerCancellation('SN1', accept: true),
        throwsA(isA<HubActionRejected>()),
      );
    });

    test('escrow: đọc các khoản, doanh thu dự kiến không âm', () async {
      final backend = FakeBackend(
        (o) async => (
          200,
          ok({
            'orderSn': 'SN1',
            'escrowAmount': -5000,
            'orderOriginalPrice': 200000,
            'commissionFee': '8000',
          }),
        ),
      );
      final e = await OrderHubRemoteRepository(fakeDio(backend)).escrow('SN1');
      expect(
        backend.requests.single.path,
        '${ApiPaths.shopeeOrder('SN1')}/escrow',
      );
      expect(e.orderOriginalPrice, 200000);
      expect(e.commissionFee, 8000);
      expect(e.serviceFee, isNull);
      expect(e.expectedPayout, 0);
    });

    test('TikTok chi tiết: lấy đơn đầu của danh sách; rỗng → 404', () async {
      var empty = false;
      final backend = FakeBackend(
        (o) async => (
          200,
          ok(
            empty
                ? const []
                : [
                    {
                      'order_id': '577',
                      'order_status': 'IN_TRANSIT',
                      'create_time': _sec(_now),
                    },
                  ],
          ),
        ),
      );
      final repo = OrderHubRemoteRepository(fakeDio(backend));
      final o = await repo.tiktokOrder('577');
      expect(backend.requests.single.path, ApiPaths.tiktokOrder('577'));
      expect(o.rawStatus, 'IN_TRANSIT');
      empty = true;
      await expectLater(
        repo.tiktokOrder('577'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.type,
            'type',
            ApiErrorType.notFound,
          ),
        ),
      );
    });
  });

  group('BE thật', () {
    Future<FakeBackend> openRemote(
      WidgetTester tester,
      Future<(int, Object?)> Function(dynamic o) handle, {
      bool tiktok = false,
      required String id,
    }) async {
      final backend = FakeBackend((o) => handle(o));
      await loginAs(
        tester,
        'admin@demo.vn',
        tallView: true,
        overrides: [
          clockProvider.overrideWithValue(() => _now),
          orderHubUseRemoteProvider.overrideWithValue(true),
          orderHubRepositoryProvider.overrideWithValue(
            OrderHubRemoteRepository(fakeDio(backend)),
          ),
        ],
      );
      await tester.tap(find.byKey(const Key('nav_orders')));
      await tester.pumpAndSettle();
      if (tiktok) await tapVisible(tester, find.text('TikTok Shop').first);
      await tapVisible(tester, find.byKey(Key('hub_order_$id')));
      return backend;
    }

    Map<String, Object?> shopeePage(String status) => ok({
      'orders': [
        {
          'orderSn': 'SN1',
          'orderStatus': status,
          'totalAmount': 100000,
          'createTime': _sec(_now),
        },
      ],
      'more': false,
    });

    testWidgets('Shopee từ chối hủy (canceled=false): báo trong sheet, đơn '
        'giữ nguyên', (tester) async {
      final backend = await openRemote(tester, (o) async {
        if ((o as dynamic).path.endsWith('/cancel') as bool) {
          return (200, ok({'orderSn': 'SN1', 'canceled': false}));
        }
        return (200, shopeePage('READY_TO_SHIP'));
      }, id: 'SN1');
      await tapVisible(tester, find.byKey(const Key('hub_cancel')));
      await tapVisible(tester, find.byKey(const Key('cancel_submit')));
      expect(backend.calls('${ApiPaths.shopeeOrder('SN1')}/cancel'), 1);
      expect(find.byKey(const Key('cancel_error')), findsOneWidget);
      expect(
        find.text('Shopee không chấp nhận yêu cầu hủy đơn này.'),
        findsOneWidget,
      );
      // Bấm lại được (không kẹt loading).
      expect(
        tester
            .widget<SoButton>(find.byKey(const Key('cancel_submit')))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('TikTok: chi tiết đọc từ /tiktok/orders/{id}', (tester) async {
      final backend = await openRemote(
        tester,
        (o) async {
          final path = (o as dynamic).path as String;
          if (path == ApiPaths.tiktokOrder('577')) {
            return (
              200,
              ok([
                {
                  'order_id': '577',
                  'order_status': 'IN_TRANSIT',
                  'tracking_number': 'JT999',
                  'create_time': _sec(_now),
                  'line_items': [
                    {
                      'product_name': 'Kem',
                      'seller_sku': 'K1',
                      'sale_price': 10,
                    },
                  ],
                },
              ]),
            );
          }
          return (
            200,
            ok({
              'orders': [
                {
                  'order_id': '577',
                  'order_status': 'AWAITING_SHIPMENT',
                  'create_time': _sec(_now),
                },
              ],
            }),
          );
        },
        tiktok: true,
        id: '577',
      );
      expect(backend.calls(ApiPaths.tiktokOrder('577')), 1);
      expect(_status(tester), 'Đang giao');
      expect(find.text('JT999'), findsOneWidget);
      expect(find.text('Kem'), findsOneWidget);
    });
  });
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/core/utils/pdf_tools.dart';
import 'package:smartomni_mobile/features/order_hub/data/order_hub_repositories.dart';
import 'package:smartomni_mobile/features/order_hub/domain/fulfilment.dart';
import 'package:smartomni_mobile/features/order_hub/presentation/order_hub_providers.dart';
import 'package:smartomni_mobile/features/order_hub/presentation/shipping_label_screen.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

final _now = DateTime(2026, 12, 6, 14);

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _FakePdfTools implements PdfTools {
  final shared = <String>[];
  final rasterized = <int>[];

  @override
  Future<List<PdfPageImage>> rasterize(Uint8List pdf, {double dpi = 250}) {
    rasterized.add(pdf.length);
    return Future.value([PdfPageImage(_png, 200, 300)]);
  }

  @override
  Future<void> share(Uint8List pdf, String filename) async =>
      shared.add(filename);

  @override
  Future<void> printPdf(Uint8List pdf, String jobName) async {}
}

String _status(WidgetTester tester) =>
    tester.widget<SoStatusTag>(find.byKey(const Key('hub_status'))).label;

VoidCallback? _pressed(WidgetTester tester, String key) =>
    tester.widget<SoButton>(find.byKey(Key(key))).onPressed;

Future<_FakePdfTools> _openOrder(WidgetTester tester, String sn) async {
  final pdf = _FakePdfTools();
  await loginAs(
    tester,
    'staff@demo.vn',
    tallView: true,
    overrides: [
      clockProvider.overrideWithValue(() => _now),
      orderHubRepositoryProvider.overrideWithValue(
        OrderHubMockRepository(clock: () => _now),
      ),
      pdfToolsProvider.overrideWithValue(pdf),
    ],
  );
  await tester.tap(find.byKey(const Key('nav_orders')));
  await tester.pumpAndSettle();
  // Mock 8 đơn/trang: tải hết để mở được mọi đơn.
  await tapVisible(tester, find.byKey(const Key('hub_load_more')));
  await tapVisible(tester, find.byKey(Key('hub_order_$sn')));
  return pdf;
}

void main() {
  group('mock', () {
    testWidgets('Chờ chuẩn bị → Chuẩn bị hàng (gửi bưu cục) → Bàn giao → '
        'hết nút Bàn giao, còn In vận đơn', (tester) async {
      await _openOrder(tester, '2612060003SPE');
      expect(_status(tester), 'Chờ chuẩn bị');
      expect(find.byKey(const Key('hub_print')), findsNothing);
      expect(find.byKey(const Key('hub_handover')), findsNothing);

      await tapVisible(tester, find.byKey(const Key('hub_prepare')));
      expect(find.text('Gửi tại bưu cục'), findsOneWidget);
      // Có danh sách bưu cục: phải chọn mới gửi được.
      expect(_pressed(tester, 'ship_submit'), isNull);
      await tapVisible(tester, find.byKey(const Key('ship_branch_201')));
      expect(_pressed(tester, 'ship_submit'), isNotNull);
      await tapVisible(tester, find.byKey(const Key('ship_submit')));

      expect(
        find.textContaining('Đã xác nhận giao hàng. Mã vận đơn:'),
        findsOneWidget,
      );
      expect(_status(tester), 'Đã chuẩn bị · Chờ bàn giao');
      expect(find.byKey(const Key('hub_prepare')), findsNothing);
      expect(find.byKey(const Key('hub_handover')), findsOneWidget);
      expect(find.byKey(const Key('hub_print')), findsOneWidget);

      // Bàn giao: hỏi lại; Hủy thì không làm gì.
      await tapVisible(tester, find.byKey(const Key('hub_handover')));
      expect(find.text('Bàn giao cho đơn vị vận chuyển?'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('hub_confirm_cancel')));
      expect(_status(tester), 'Đã chuẩn bị · Chờ bàn giao');

      await tapVisible(tester, find.byKey(const Key('hub_handover')));
      await tapVisible(tester, find.byKey(const Key('hub_confirm_ok')));
      expect(
        find.textContaining('đã được bàn giao cho đơn vị vận chuyển'),
        findsOneWidget,
      );
      expect(_status(tester), 'Đã bàn giao (chờ lấy hàng)');
      expect(find.byKey(const Key('hub_handover')), findsNothing);
      expect(find.byKey(const Key('hub_print')), findsOneWidget);
    });

    testWidgets('Đến lấy hàng: chọn địa chỉ rồi khung giờ; địa chỉ không có '
        'khung giờ thì báo', (tester) async {
      await _openOrder(tester, '2612060002SPE');
      await tapVisible(tester, find.byKey(const Key('hub_prepare')));
      await tapVisible(tester, find.text('Đến lấy hàng'));
      expect(_pressed(tester, 'ship_submit'), isNull);

      await tapVisible(tester, find.byKey(const Key('ship_address_102')));
      expect(find.byKey(const Key('ship_no_slot')), findsOneWidget);
      expect(_pressed(tester, 'ship_submit'), isNull);

      await tapVisible(tester, find.byKey(const Key('ship_address_101')));
      await tapVisible(tester, find.byKey(const Key('ship_slot_slot-pm')));
      expect(_pressed(tester, 'ship_submit'), isNotNull);
      await tapVisible(tester, find.byKey(const Key('ship_submit')));
      expect(_status(tester), 'Đã chuẩn bị · Chờ bàn giao');
    });

    testWidgets('In vận đơn: tải PDF, xem trước, chia sẻ', (tester) async {
      final pdf = await _openOrder(tester, '2612050004SPE');
      await tapVisible(tester, find.byKey(const Key('hub_print')));
      expect(find.byType(ShippingLabelScreen), findsOneWidget);
      expect(pdf.rasterized, hasLength(1));
      await tapVisible(tester, find.byKey(const Key('label_share')));
      expect(pdf.shared, ['van-don-2612050004SPE.pdf']);
    });

    testWidgets('đơn đã hủy chưa có vận đơn: không có thanh thao tác; đơn '
        'hoàn thành có mã vận đơn: chỉ In vận đơn (như web)', (tester) async {
      await _openOrder(tester, '2611200010SPE');
      expect(find.byType(SoActionBar), findsNothing);
      await tester.tap(find.byKey(const Key('so_app_bar_leading')));
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.byKey(const Key('hub_order_2611250009SPE')),
      );
      expect(find.byKey(const Key('hub_print')), findsOneWidget);
      expect(find.byKey(const Key('hub_prepare')), findsNothing);
      expect(find.byKey(const Key('hub_handover')), findsNothing);
    });
  });

  group('OrderHubRemoteRepository giao hàng', () {
    test('shipping-parameter: ghép địa chỉ, khung giờ từ giây epoch', () async {
      final backend = FakeBackend(
        (o) async => (
          200,
          ok({
            'pickupAddresses': [
              {
                'addressId': 7,
                'address': '12 Lê Lợi',
                'district': 'Quận 1',
                'city': 'TP. HCM',
                'state': 'TP. HCM',
                'timeSlots': [
                  {
                    'pickupTimeId': 'T1',
                    'date': _now.millisecondsSinceEpoch ~/ 1000,
                    'timeText': '08:00-12:00',
                  },
                ],
              },
            ],
            'dropoffBranches': const [],
          }),
        ),
      );
      final p = await OrderHubRemoteRepository(
        fakeDio(backend),
      ).shippingParameter('SN 1');
      expect(
        backend.requests.single.path,
        '${ApiPaths.shopeeOrder('SN 1')}/shipping-parameter',
      );
      expect(backend.requests.single.path, contains('SN%201'));
      final a = p.pickupAddresses.single;
      expect(a.address, '12 Lê Lợi, Quận 1, TP. HCM');
      expect(a.slots.single.date, _now);
      expect(p.dropoffBranches, isEmpty);
    });

    test('ship: body theo cách giao như web', () async {
      final bodies = <Object?>[];
      final backend = FakeBackend((o) async {
        bodies.add(o.data);
        return (200, ok({'orderSn': 'SN1', 'trackingNumber': 'SPX1'}));
      });
      final repo = OrderHubRemoteRepository(fakeDio(backend));
      final r = await repo.ship(
        'SN1',
        const ShipRequest.pickup(addressId: 7, pickupTimeId: 'T1'),
      );
      await repo.ship('SN1', const ShipRequest.dropoff());
      await repo.ship('SN1', const ShipRequest.dropoff(branchId: 3));
      expect(r.trackingNumber, 'SPX1');
      expect(bodies, [
        {'shippingMode': 'pickup', 'addressId': 7, 'pickupTimeId': 'T1'},
        {'shippingMode': 'dropoff'},
        {'shippingMode': 'dropoff', 'branchId': 3},
      ]);
      expect(backend.requests.first.method, 'POST');
    });

    test('shipping-document: trả byte PDF; lỗi JSON vẫn đọc được thông '
        'điệp', () async {
      var fail = false;
      final backend = FakeBackend((o) async {
        expect(o.responseType, ResponseType.bytes);
        if (fail) return (400, apiError('Đơn chưa có vận đơn'));
        return (200, {'pdf': true});
      });
      final repo = OrderHubRemoteRepository(fakeDio(backend));
      final bytes = await repo.shippingDocument('SN1');
      expect(utf8.decode(bytes), '{"pdf":true}');

      fail = true;
      await expectLater(
        repo.shippingDocument('SN1'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Đơn chưa có vận đơn',
          ),
        ),
      );
    });

    test('handover: handedOver=false → HubActionRejected', () async {
      var handed = true;
      final backend = FakeBackend(
        (o) async => (200, ok({'orderSn': 'SN1', 'handedOver': handed})),
      );
      final repo = OrderHubRemoteRepository(fakeDio(backend));
      await repo.handover('SN1');
      expect(
        backend.requests.single.path,
        '${ApiPaths.shopeeOrder('SN1')}/handover',
      );
      handed = false;
      await expectLater(
        repo.handover('SN1'),
        throwsA(isA<HubActionRejected>()),
      );
    });
  });

  testWidgets('BE thật: Chuẩn bị hàng gửi ship rồi tải lại danh sách', (
    tester,
  ) async {
    var status = 'READY_TO_SHIP';
    final backend = FakeBackend((o) async {
      if (o.path.endsWith('/shipping-parameter')) {
        return (
          200,
          ok({'pickupAddresses': const [], 'dropoffBranches': const []}),
        );
      }
      if (o.path.endsWith('/ship')) {
        status = 'PROCESSED';
        return (200, ok({'orderSn': 'SN1', 'trackingNumber': 'SPX9'}));
      }
      return (
        200,
        ok({
          'orders': [
            {
              'orderSn': 'SN1',
              'orderStatus': status,
              'totalAmount': 100000,
              'createTime': _now.millisecondsSinceEpoch ~/ 1000,
              'shipByDate': _now.millisecondsSinceEpoch ~/ 1000 + 7200,
              'trackingNo': status == 'PROCESSED' ? 'SPX9' : null,
            },
          ],
          'more': false,
        }),
      );
    });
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
    await tapVisible(tester, find.byKey(const Key('hub_order_SN1')));
    expect(find.byType(SoMockBanner), findsNothing);

    await tapVisible(tester, find.byKey(const Key('hub_prepare')));
    expect(find.byKey(const Key('ship_no_branch')), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('ship_submit')));

    expect(backend.calls('${ApiPaths.shopeeOrder('SN1')}/ship'), 1);
    expect(backend.calls(ApiPaths.shopeeOrdersPage), 2);
    expect(
      find.text('Đã xác nhận giao hàng. Mã vận đơn: SPX9'),
      findsOneWidget,
    );
    expect(_status(tester), 'Đã chuẩn bị · Chờ bàn giao');
    expect(find.byKey(const Key('hub_handover')), findsOneWidget);
  });
}

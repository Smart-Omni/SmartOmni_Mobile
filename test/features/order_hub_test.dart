import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/features/order_hub/data/order_hub_repositories.dart';
import 'package:smartomni_mobile/features/order_hub/presentation/hub_order_detail_screen.dart';
import 'package:smartomni_mobile/features/order_hub/presentation/order_hub_providers.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

final _now = DateTime(2026, 12, 6, 14);

Future<void> _openHub(
  WidgetTester tester, {
  String email = 'staff@demo.vn',
  bool tallView = true,
}) async {
  await loginAs(
    tester,
    email,
    tallView: tallView,
    overrides: [
      clockProvider.overrideWithValue(() => _now),
      orderHubRepositoryProvider.overrideWithValue(
        OrderHubMockRepository(clock: () => _now),
      ),
    ],
  );
  await tester.tap(find.byKey(const Key('nav_orders')));
  await tester.pumpAndSettle();
}

int? _count(WidgetTester tester, String stage) =>
    tester.widget<SoFilterChip>(find.byKey(Key('hub_stage_$stage'))).count;

Future<void> _tap(WidgetTester tester, Finder f) => tapVisible(tester, f);

void main() {
  testWidgets('M-20: segmented Đơn hàng / Trả hàng, chip nhóm có số đếm '
      'của cả sàn (statusCounts), mặc định Tất cả', (tester) async {
    await _openHub(tester);

    expect(find.byKey(const Key('hub_tab')), findsOneWidget);
    expect(find.byKey(const Key('hub_mock_banner')), findsOneWidget);
    // Shopee: 11 đơn mẫu, trang đầu tải 8 nhưng số đếm là của mọi trang.
    expect(_count(tester, 'all'), 11);
    expect(_count(tester, 'toPrepare'), 3);
    expect(_count(tester, 'readyPickup'), 2);
    expect(_count(tester, 'cancelRequest'), 1);
    expect(_count(tester, 'shipping'), 2);
    expect(find.text('11 đơn'), findsOneWidget);
    expect(find.byType(SoOrderRow), findsNWidgets(8));

    // Trả hàng & hoàn tiền: PR 6.
    await _tap(tester, find.text('Trả hàng & hoàn tiền'));
    expect(find.byKey(const Key('hub_returns_soon')), findsOneWidget);
    expect(find.text('Sắp có trong bản tới'), findsOneWidget);
    expect(find.byType(SoOrderRow), findsNothing);
  });

  testWidgets('M-20: lọc Chờ chuẩn bị (hạn gần nhất trước), tìm theo SKU, '
      'tải thêm trang sau', (tester) async {
    await _openHub(tester);

    await _tap(tester, find.byKey(const Key('hub_load_more')));
    expect(find.byType(SoOrderRow), findsNWidgets(11));
    expect(find.text('Đã tải 11 đơn'), findsOneWidget);

    await _tap(tester, find.byKey(const Key('hub_stage_toPrepare')));
    final rows = tester
        .widgetList<SoOrderRow>(find.byType(SoOrderRow))
        .map((r) => r.orderCode)
        .toList();
    expect(rows, ['2612060001SPE', '2612060002SPE', '2612060003SPE']);
    final overdue = tester.widget<SoOrderRow>(
      find.byKey(const Key('hub_order_2612060001SPE')),
    );
    expect(overdue.meta, contains('Quá hạn 2g 0p'));

    await _tap(tester, find.byKey(const Key('hub_stage_all')));
    await _tap(tester, find.byKey(const Key('orders_search')));
    await tester.enterText(
      find.byKey(const Key('orders_search_field')),
      'tnr-hh',
    );
    await tester.pumpAndSettle();
    expect(find.byType(SoOrderRow), findsNWidgets(4));

    await tester.enterText(
      find.byKey(const Key('orders_search_field')),
      'không có',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hub_no_match')), findsOneWidget);
    await _tap(tester, find.text('Bỏ lọc'));
    expect(find.byType(SoOrderRow), findsNWidgets(11));
  });

  testWidgets('M-20: tồn đọng gồm đơn chờ lấy ≥ 24 giờ và đang giao đứng '
      '≥ 72 giờ', (tester) async {
    await _openHub(tester);
    await _tap(tester, find.byKey(const Key('hub_load_more')));
    await _tap(tester, find.byKey(const Key('hub_stage_stuck')));
    final rows = tester
        .widgetList<SoOrderRow>(find.byType(SoOrderRow))
        .toList();
    expect(rows.map((r) => r.orderCode), ['2611300007SPE', '2612040005SPE']);
    expect(rows.first.meta, contains('Đứng đơn 80 giờ · Nghi thất lạc'));
    expect(rows.last.statusLabel, 'Đã bàn giao (chờ lấy hàng)');
  });

  testWidgets('M-20: đổi sàn sang TikTok Shop, đồng bộ báo số đơn vào hàng '
      'đợi, mở chi tiết', (tester) async {
    await _openHub(tester);
    await _tap(tester, find.text(Platform.tiktokShop.label).first);
    expect(find.byType(SoOrderRow), findsNWidgets(4));
    expect(_count(tester, 'all'), 4);

    await _tap(tester, find.byKey(const Key('hub_sync')));
    expect(find.byKey(const Key('hub_sync_done')), findsOneWidget);
    expect(
      find.text('Đã đưa 4/4 đơn TikTok vào hàng đợi đồng bộ.'),
      findsOneWidget,
    );

    await _tap(tester, find.byKey(const Key('hub_order_577001234567890001')));
    expect(find.byType(HubOrderDetailScreen), findsOneWidget);
    expect(
      tester.widget<SoStatusTag>(find.byKey(const Key('hub_status'))).label,
      'Chờ chuẩn bị',
    );
    expect(find.text('Kem chống nắng SPF50'), findsNothing);
    expect(find.text('Serum Vitamin C 30ml'), findsOneWidget);
    expect(find.text('091****678'), findsOneWidget);
  });

  testWidgets('M-20 và chi tiết vừa 360dp, chữ 130%', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openHub(tester, tallView: false);
    expect(tester.takeException(), isNull);
    await _tap(tester, find.byKey(const Key('hub_order_2612050006SPE')));
    expect(find.byKey(const Key('hub_cancel_request_banner')), findsOneWidget);
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('BE thật', () {
    Future<FakeBackend> openRemote(
      WidgetTester tester,
      Future<(int, Object?)> Function(dynamic o) handle,
    ) async {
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
      return backend;
    }

    testWidgets('rỗng: không banner mẫu, gợi ý Đồng bộ đơn', (tester) async {
      await openRemote(
        tester,
        (o) async => (
          200,
          ok({
            'orders': const [],
            'more': false,
            'nextCursor': '',
            'totalCount': 0,
            'statusCounts': const {},
          }),
        ),
      );
      expect(find.byKey(const Key('hub_mock_banner')), findsNothing);
      expect(find.byKey(const Key('hub_empty')), findsOneWidget);
    });

    testWidgets('lỗi tải: trạng thái lỗi, Thử lại gọi lại', (tester) async {
      var fail = true;
      final backend = await openRemote(tester, (o) async {
        if (fail) return (400, apiError('Chưa kết nối Shopee'));
        return (200, ok({'orders': const [], 'more': false}));
      });
      expect(find.byKey(const Key('hub_error')), findsOneWidget);
      expect(find.text('Chưa kết nối Shopee'), findsOneWidget);
      fail = false;
      await _tap(tester, find.text('Thử lại'));
      expect(backend.calls(ApiPaths.shopeeOrdersPage), 2);
      expect(find.byKey(const Key('hub_empty')), findsOneWidget);
    });

    testWidgets('đồng bộ bị gateway cắt (504): báo máy chủ vẫn chạy, khóa '
        'nút, tự tải lại', (tester) async {
      final backend = await openRemote(tester, (o) async {
        if ((o as dynamic).path == ApiPaths.shopeeOrdersBatchSync) {
          return (504, '<html>504 Gateway Time-out</html>');
        }
        return (200, ok({'orders': const [], 'more': false}));
      });
      await _tap(tester, find.byKey(const Key('hub_sync')));
      expect(find.byKey(const Key('hub_sync_still_running')), findsOneWidget);
      expect(
        tester.widget<SoButton>(find.byKey(const Key('hub_sync'))).onPressed,
        isNull,
      );
      expect(backend.calls(ApiPaths.shopeeOrdersPage), 1);

      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(backend.calls(ApiPaths.shopeeOrdersPage), 2);

      await tester.pump(const Duration(minutes: 2));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SoButton>(find.byKey(const Key('hub_sync'))).onPressed,
        isNotNull,
      );
    });
  });
}

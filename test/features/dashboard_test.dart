import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/utils/formatters.dart';
import 'package:smartomni_mobile/features/auth/data/auth_mock_repository.dart';
import 'package:smartomni_mobile/features/order_hub/data/order_hub_repositories.dart';
import 'package:smartomni_mobile/features/order_hub/domain/hub_order.dart';
import 'package:smartomni_mobile/features/order_hub/presentation/order_hub_providers.dart';
import 'package:smartomni_mobile/features/order_hub/presentation/order_hub_screen.dart';
import 'package:smartomni_mobile/features/sales_calendar/data/sales_calendar_repositories.dart';
import 'package:smartomni_mobile/features/sales_calendar/domain/sales_calendar.dart';
import 'package:smartomni_mobile/features/sales_calendar/presentation/sales_calendar_providers.dart';
import 'package:smartomni_mobile/features/shop_health/data/shop_health_repositories.dart';
import 'package:smartomni_mobile/features/shop_health/domain/shop_health.dart';
import 'package:smartomni_mobile/features/shop_health/presentation/shop_health_providers.dart';

import '../helpers/test_app.dart';

Future<void> _loginAs(WidgetTester tester, String email) async {
  await pumpSmartOmniApp(tester);
  await openLogin(tester);
  await tester.enterText(find.byKey(const Key('login_email')), email);
  await tester.enterText(
    find.byKey(const Key('login_password')),
    MockAccounts.password,
  );
  await tester.tap(find.byKey(const Key('login_submit')));
  await tester.pumpAndSettle();
}

void _useNarrowPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _scrollToBottom(WidgetTester tester) async {
  await tester.drag(
    find.byType(CustomScrollView).first,
    const Offset(0, -2000),
  );
  await tester.pumpAndSettle();
}

/// Chữ số liệu (metricSm) của ô [key].
String? _tileValue(WidgetTester tester, String key) => tester
    .widgetList<Text>(
      find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text)),
    )
    .elementAt(1)
    .data;

/// Kéo để tải lại M-10: chạy đúng `onRefresh` của RefreshIndicator bọc
/// màn Tổng quan (kéo bằng tester.drag bị các tab khác che mất).
Future<void> _pullToRefresh(WidgetTester tester) async {
  final indicator = find.ancestor(
    of: find.byKey(const Key('dash_greeting')),
    matching: find.byType(RefreshIndicator),
  );
  unawaited(tester.state<RefreshIndicatorState>(indicator).show());
  await tester.pumpAndSettle();
}

/// Lỗi giả cho một khối: [fail] bật thì ném lỗi; đếm số lần gọi.
mixin _Flaky {
  bool fail = false;
  int calls = 0;

  Future<T> run<T>(Future<T> Function() body) {
    calls++;
    return fail ? Future.error(Exception('mất mạng')) : body();
  }
}

class _FlakyHealth extends ShopHealthMockRepository with _Flaky {
  @override
  Future<ShopHealth> fetch() => run(super.fetch);
}

class _FlakyCalendar extends SalesCalendarMockRepository with _Flaky {
  @override
  Future<CalendarMonth> month(int year, int month) =>
      run(() => super.month(year, month));
}

class _FlakyHub extends OrderHubMockRepository with _Flaky {
  @override
  Future<HubPage> fetchPage(Platform platform, {String? cursor}) =>
      run(() => super.fetchPage(platform, cursor: cursor));
}

void main() {
  group('Formatters', () {
    test('compactVnd rút gọn số lớn', () {
      expect(Formatters.compactVnd(3870000), '3,87 tr');
      expect(Formatters.compactVnd(12000000), '12 tr');
      expect(Formatters.compactVnd(1250000000), '1,25 tỷ');
      expect(Formatters.compactVnd(870000), '870.000 ₫');
    });

    test('percent làm tròn', () {
      expect(Formatters.percent(0.634), '63%');
      expect(Formatters.percent(0), '0%');
    });
  });

  testWidgets('Manager: khối 1, 2, 3, 5 + bán chạy theo số lượng, không có '
      'số tiền', (tester) async {
    await loginAs(tester, 'staff@demo.vn', tallView: true);

    expect(find.text('Shop Demo · Nhân viên'), findsOneWidget);
    // Chế độ mock: cả màn là mẫu nên có banner.
    expect(find.byType(SoMockBanner), findsOneWidget);
    expect(find.byKey(const Key('dash_greeting')), findsOneWidget);
    expect(_tileValue(tester, 'act_prepare'), '3');
    expect(_tileValue(tester, 'act_low_stock'), '4');
    expect(find.byKey(const Key('dash_upcoming_event')), findsOneWidget);
    expect(find.byKey(const Key('dash_health')), findsOneWidget);
    // Không có doanh thu, biểu đồ hay số tiền.
    for (final key in ['tile_revenue_today', 'tile_revenue', 'sales_chart']) {
      expect(find.byKey(Key(key)), findsNothing, reason: key);
    }
    expect(find.textContaining('Doanh thu'), findsNothing);
    expect(find.textContaining('₫'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is Text && RegExp(r'\d tr$').hasMatch(w.data ?? ''),
      ),
      findsNothing,
    );
    // Bán chạy xếp theo số lượng: hàng đầu bán nhiều nhất.
    expect(find.text('Bán chạy theo số lượng'), findsOneWidget);
    expect(find.byKey(const Key('top_units_0')), findsOneWidget);
    int units(int i) => int.parse(
      tester
          .widget<Text>(find.byKey(Key('top_units_$i')))
          .data!
          .replaceAll(RegExp(r'\D'), ''),
    );
    expect(units(0), greaterThanOrEqualTo(units(1)));
    expect(find.byType(SoOrderRow), findsNothing);

    await tapVisible(tester, find.byKey(const Key('act_prepare')));
    expect(find.byType(OrderHubScreen), findsOneWidget);
  });

  testWidgets('Admin (mock): action-first: chào + cửa hàng, Cần xử lý '
      'ngay, Sắp tới, doanh thu (1 ô nổi bật, đổi kỳ thì số đổi), sức khỏe', (
    tester,
  ) async {
    await loginAs(tester, 'admin@demo.vn', tallView: true);

    expect(find.text('Shop Demo · Chủ cửa hàng'), findsOneWidget);
    expect(find.byKey(const Key('dash_greeting')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('dash_store_name'))).data,
      'Shop Demo',
    );
    // Khối "Cần xử lý ngay" thay các ô việc cũ.
    expect(_tileValue(tester, 'act_prepare'), '3');
    expect(_tileValue(tester, 'act_cancel'), '1');
    expect(_tileValue(tester, 'act_returns'), '5+');
    expect(_tileValue(tester, 'act_low_stock'), '4');
    for (final key in ['tile_pending', 'tile_to_ship', 'tile_orders_today']) {
      expect(find.byKey(Key(key)), findsNothing, reason: key);
    }
    expect(find.byKey(const Key('dash_all_done')), findsNothing);
    expect(find.byKey(const Key('dash_upcoming_event')), findsOneWidget);
    expect(_tileValue(tester, 'tile_revenue_today'), '3,87 tr');
    // Bản 3: ô Doanh thu hôm nay là ô nổi bật duy nhất nhưng vẫn là thẻ
    // đặc (dữ liệu không đặt trên kính).
    expect(
      tester.widget<SoStatTile>(find.byKey(const Key('tile_revenue_today'))),
      isA<SoStatTile>().having((t) => t.highlighted, 'highlighted', isTrue),
    );
    for (final key in ['tile_revenue_today', 'act_prepare', 'tile_revenue']) {
      expect(
        tester.widget<SoStatTile>(find.byKey(Key(key))).highlighted,
        key == 'tile_revenue_today',
        reason: key,
      );
      expect(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(SoGlass),
        ),
        findsNothing,
        reason: key,
      );
    }
    expect(find.byType(SoOrderRow), findsNothing);
    final week = _tileValue(tester, 'tile_revenue');

    await tester.tap(find.text('30 ngày'));
    await tester.pumpAndSettle();
    expect(_tileValue(tester, 'tile_revenue'), isNot(week));

    await revealCentered(tester, find.byKey(const Key('top_product_0')));
    // Áo thun có ở cả 2 sàn: gộp lại nên đứng đầu.
    expect(
      find.descendant(
        of: find.byKey(const Key('top_product_0')),
        matching: find.text('Áo thun basic · Trắng/L'),
      ),
      findsOneWidget,
    );
    expect(find.text('chưa liên kết SKU'), findsOneWidget);
    expect(find.byKey(const Key('top_product_5')), findsNothing);

    await revealCentered(tester, find.byKey(const Key('dash_health')));
    expect(find.text('3 chỉ số cần chú ý'), findsOneWidget);
    expect(find.byKey(const Key('dash_health_shopeePenalty')), findsOneWidget);
  });

  group('Admin: bấm ô "Cần xử lý ngay" mở đúng màn đã lọc sẵn', () {
    bool chipSelected(WidgetTester tester, String key) =>
        tester.widget<SoFilterChip>(find.byKey(Key(key))).selected;

    testWidgets('Đơn chờ chuẩn bị → Đơn hàng · Shopee · Chờ chuẩn bị', (
      tester,
    ) async {
      await loginAs(tester, 'admin@demo.vn', tallView: true);
      await tapVisible(tester, find.byKey(const Key('act_prepare')));
      expect(find.byType(OrderHubScreen), findsOneWidget);
      expect(chipSelected(tester, 'hub_stage_toPrepare'), isTrue);
      expect(
        tester
            .widget<SoSegmented<Platform>>(find.byKey(const Key('hub_channel')))
            .selected,
        Platform.shopee,
      );
    });

    testWidgets('Yêu cầu hủy → Đơn hàng · Yêu cầu hủy; quay lại Tổng quan '
        'rồi bấm Trả hàng → tab Trả hàng · Cần xử lý', (tester) async {
      await loginAs(tester, 'admin@demo.vn', tallView: true);
      await tapVisible(tester, find.byKey(const Key('act_cancel')));
      expect(chipSelected(tester, 'hub_stage_cancelRequest'), isTrue);

      await tester.tap(find.byKey(const Key('nav_dashboard')));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('act_returns')));
      expect(find.byType(OrderHubScreen), findsOneWidget);
      expect(chipSelected(tester, 'ret_stage_needAction'), isTrue);
    });

    testWidgets('SKU sắp hết → Tồn kho lọc Cần chú ý', (tester) async {
      await loginAs(tester, 'admin@demo.vn', tallView: true);
      await tapVisible(tester, find.byKey(const Key('act_low_stock')));
      expect(chipSelected(tester, 'stock_filter_attention'), isTrue);
    });
  });

  testWidgets('M-10 vừa bề rộng 360dp cho cả Staff và Admin', (tester) async {
    _useNarrowPhone(tester);
    await _loginAs(tester, 'staff@demo.vn');
    await _scrollToBottom(tester);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Thêm'));
    await tester.pumpAndSettle();
    await revealCentered(tester, find.byKey(const Key('logout_tile')));
    await tester.tap(find.byKey(const Key('logout_tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('logout_confirm')));
    await tester.pumpAndSettle();
    await openLogin(tester);

    await tester.enterText(
      find.byKey(const Key('login_email')),
      'admin@demo.vn',
    );
    await tester.enterText(
      find.byKey(const Key('login_password')),
      MockAccounts.password,
    );
    await revealCentered(tester, find.byKey(const Key('login_submit')));
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();
    await _scrollToBottom(tester);
    expect(tester.takeException(), isNull);
  });

  for (final email in ['staff@demo.vn', 'admin@demo.vn']) {
    testWidgets('M-10 ($email) vừa 360dp khi chữ phóng 1.3: nhãn trạng '
        'thái co lại, không tràn', (tester) async {
      _useNarrowPhone(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _loginAs(tester, email);
      expect(tester.takeException(), isNull);
      await _scrollToBottom(tester);
      expect(tester.takeException(), isNull);
    });
  }

  group('M-10: mỗi khối tải độc lập', () {
    late _FlakyHealth health;
    late _FlakyCalendar calendar;
    late _FlakyHub hub;

    Future<void> open(WidgetTester tester, String email) async {
      health = _FlakyHealth();
      calendar = _FlakyCalendar();
      hub = _FlakyHub();
      await loginAs(
        tester,
        email,
        tallView: true,
        overrides: [
          shopHealthRepositoryProvider.overrideWithValue(health),
          salesCalendarRepositoryProvider.overrideWithValue(calendar),
          orderHubRepositoryProvider.overrideWithValue(hub),
        ],
      );
    }

    /// Chỉ khối có lỗi mới báo lỗi; các khối khác vẫn có số.
    void expectOthersFine(WidgetTester tester, {required String except}) {
      if (except != 'hub') expect(_tileValue(tester, 'act_prepare'), '3');
      expect(_tileValue(tester, 'act_low_stock'), '4');
      if (except != 'calendar') {
        expect(find.byKey(const Key('dash_upcoming_event')), findsOneWidget);
        expect(find.byKey(const Key('dash_upcoming_error')), findsNothing);
      }
      if (except != 'health') {
        expect(find.byKey(const Key('dash_health')), findsOneWidget);
        expect(find.byKey(const Key('dash_health_error')), findsNothing);
      }
    }

    for (final email in ['admin@demo.vn', 'staff@demo.vn']) {
      testWidgets('$email: Sức khỏe lỗi → chỉ khối đó báo lỗi, Thử lại tải '
          'lại', (tester) async {
        await open(tester, email);
        health.fail = true;
        // Lần đầu đã tải xong (thành công): làm lỗi rồi tải lại riêng khối.
        await _pullToRefresh(tester);
        expect(find.byKey(const Key('dash_health_error')), findsOneWidget);
        expectOthersFine(tester, except: 'health');

        health.fail = false;
        final before = health.calls;
        await tapVisible(
          tester,
          find.descendant(
            of: find.byKey(const Key('dash_health_error')),
            matching: find.text('Thử lại'),
          ),
        );
        expect(health.calls, before + 1);
        expect(find.byKey(const Key('dash_health_error')), findsNothing);
        expect(find.byKey(const Key('dash_health')), findsOneWidget);
      });
    }

    testWidgets('Lịch lỗi → chỉ "Sắp tới" báo lỗi, Thử lại tải lại', (
      tester,
    ) async {
      await open(tester, 'admin@demo.vn');
      calendar.fail = true;
      await _pullToRefresh(tester);
      expect(find.byKey(const Key('dash_upcoming_error')), findsOneWidget);
      expect(find.byKey(const Key('dash_upcoming_event')), findsNothing);
      expectOthersFine(tester, except: 'calendar');
      expect(find.byKey(const Key('tile_revenue_today')), findsOneWidget);

      calendar.fail = false;
      await tapVisible(
        tester,
        find.descendant(
          of: find.byKey(const Key('dash_upcoming_error')),
          matching: find.text('Thử lại'),
        ),
      );
      expect(find.byKey(const Key('dash_upcoming_event')), findsOneWidget);
    });

    testWidgets('Đơn sàn lỗi → 2 ô đơn báo "chạm để thử lại", ô trả hàng / '
        'tồn kho vẫn có số; chạm ô thì tải lại, không mở màn', (tester) async {
      await open(tester, 'admin@demo.vn');
      hub.fail = true;
      await _pullToRefresh(tester);
      for (final key in ['act_prepare', 'act_cancel']) {
        expect(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.textContaining('chạm để thử lại'),
          ),
          findsOneWidget,
          reason: key,
        );
      }
      expect(_tileValue(tester, 'act_returns'), '5+');
      expectOthersFine(tester, except: 'hub');

      hub.fail = false;
      await tapVisible(tester, find.byKey(const Key('act_prepare')));
      expect(find.byType(OrderHubScreen), findsNothing);
      expect(_tileValue(tester, 'act_prepare'), '3');
      expect(find.textContaining('chạm để thử lại'), findsNothing);
    });

    testWidgets('kéo để tải lại: gọi lại mọi khối (đơn sàn, lịch, sức '
        'khỏe)', (tester) async {
      await open(tester, 'admin@demo.vn');
      final calls = (hub.calls, calendar.calls, health.calls);
      await _pullToRefresh(tester);
      expect(hub.calls, greaterThan(calls.$1));
      expect(calendar.calls, greaterThan(calls.$2));
      expect(health.calls, greaterThan(calls.$3));
      expect(find.byKey(const Key('dash_health')), findsOneWidget);
      expect(_tileValue(tester, 'act_prepare'), '3');
    });
  });
}

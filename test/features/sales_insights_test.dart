import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/app/bootstrap.dart';
import 'package:smartomni_mobile/app/config/app_config.dart';
import 'package:smartomni_mobile/core/auth/user_role.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/network/api_response.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/core/utils/formatters.dart';
import 'package:smartomni_mobile/features/account/domain/account_repository.dart';
import 'package:smartomni_mobile/features/account/presentation/account_providers.dart';
import 'package:smartomni_mobile/features/auth/presentation/auth_controller.dart';
import 'package:smartomni_mobile/features/dashboard/data/sales_insights_repositories.dart';
import 'package:smartomni_mobile/features/dashboard/domain/sales_insights.dart';
import 'package:smartomni_mobile/features/dashboard/domain/today_counts.dart';
import 'package:smartomni_mobile/features/dashboard/presentation/dashboard_providers.dart';
import 'package:smartomni_mobile/features/dashboard/presentation/dashboard_screen.dart';
import 'package:smartomni_mobile/features/inventory/domain/inventory_item.dart';
import 'package:smartomni_mobile/features/inventory/presentation/inventory_providers.dart';
import 'package:smartomni_mobile/features/orders/domain/order.dart';
import 'package:smartomni_mobile/features/orders/presentation/orders_providers.dart';
import 'package:smartomni_mobile/l10n/l10n.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

final _now = DateTime(2026, 11, 29, 15);

Map<String, Object?> _channel({
  bool connected = true,
  String? shopName = 'Shop Demo Official',
  Object? sales = 5200000,
  int orders = 40,
  Object? trendPct = 12.5,
  Map<String, Object?>? deductions,
  List<Map<String, Object?>> products = const [],
}) => {
  'connected': connected,
  'shopName': shopName,
  'sales': sales,
  'orders': orders,
  'aov': 130000,
  'refunds': 200000,
  'cancelRate': 4.2,
  'trendPct': trendPct,
  'orderSeries': [
    {'label': '23', 'count': 5},
  ],
  'deductions':
      deductions ??
      {
        'platformFees': 400000,
        'sellerShippingCost': 100000,
        'buyerRefunds': 200000,
        'reverseShippingFee': 0,
        'otherAdjustments': 0,
        'totalDeductions': 700000,
        'receivedEstimate': 4500000,
        'estimated': false,
        'snapshotCoverageCount': 30,
      },
  'products': products,
  'unmappedSkuUnits': 0,
  'unmappedSkuSales': 0,
};

Map<String, Object?> _product(
  int? skuId,
  String sku,
  String name,
  int units,
  Object? sales, {
  bool? mapped,
}) => {
  'skuId': skuId,
  'sku': sku,
  'name': name,
  'units': units,
  'sales': sales,
  'mapped': mapped ?? skuId != null,
};

/// `SalesInsightsResponse` như BE `ae83b09` trả (camelCase, BigDecimal là số).
Map<String, Object?> _response({
  int periodDays = 7,
  Object? totalSales = 6800000,
  Map<String, Object?>? shopee,
  Map<String, Object?>? tiktok,
}) => {
  'periodDays': periodDays,
  'periodLabel': '23/11/2026 – 29/11/2026',
  'timezone': 'Asia/Ho_Chi_Minh',
  'currency': 'VND',
  'generatedAt': '2026-11-29T08:00:00Z',
  'earliestOrderAt': null,
  'latestOrderAt': '2026-11-29T07:00:00Z',
  'totalSales': totalSales,
  'totalOrders': 52,
  'totalRefunds': 260000,
  'shopee':
      shopee ??
      _channel(
        products: [
          _product(11, 'AT-TRANG-L', 'Áo thun · Trắng/L', 20, 2000000),
          _product(31, 'QJ-31', 'Quần jean · 31', 5, 1500000),
        ],
      ),
  'tiktok':
      tiktok ??
      _channel(
        shopName: 'Shop Demo TT',
        sales: 1600000,
        orders: 12,
        trendPct: null,
        deductions: {
          'platformFees': null,
          'sellerShippingCost': null,
          'buyerRefunds': 60000,
          'reverseShippingFee': null,
          'otherAdjustments': null,
          'totalDeductions': 60000,
          'receivedEstimate': 1540000,
          'estimated': true,
          'snapshotCoverageCount': 0,
        },
        products: [
          _product(11, 'AT-TRANG-L', 'Áo thun · Trắng/L', 8, 900000),
          _product(null, 'TT-889', 'Mũ len', 3, 300000),
        ],
      ),
  'chart': [
    for (var d = 23; d <= 29; d++)
      {'label': '$d', 'shopeeSales': 700000 + d, 'tiktokSales': 200000},
  ],
};

Order _order(int id, OrderStatus status, DateTime createdAt) => Order(
  id: id,
  platform: Platform.shopee,
  platformOrderId: 'SP$id',
  status: status,
  totalAmount: 100000,
  items: const [],
  createdAt: createdAt,
);

PageResult<Order> _page(List<Order> items, {int totalPages = 1}) => PageResult(
  items: items,
  page: 0,
  size: dashboardOrdersPageSize,
  totalElements: items.length,
  totalPages: totalPages,
);

void main() {
  group('SalesInsights.fromJson', () {
    test('đọc đủ trường của BE', () {
      final s = SalesInsights.fromJson(_response());
      expect(s.periodDays, 7);
      expect(s.periodLabel, '23/11/2026 – 29/11/2026');
      expect(s.currency, 'VND');
      expect(s.generatedAt, DateTime.utc(2026, 11, 29, 8));
      expect(s.totalSales, 6800000);
      expect(s.totalOrders, 52);
      expect(s.totalRefunds, 260000);
      expect(s.averageOrderValue, closeTo(130769.2, 0.1));
      expect(s.shopee.connected, isTrue);
      expect(s.shopee.shopName, 'Shop Demo Official');
      expect(s.shopee.cancelRate, 4.2);
      expect(s.shopee.trendPct, 12.5);
      expect(s.shopee.deductions!.receivedEstimate, 4500000);
      expect(s.shopee.deductions!.estimated, isFalse);
      expect(s.chart, hasLength(7));
      expect(s.chart.first.label, '23');
      expect(s.chart.first.sales(Platform.tiktokShop), 200000);
    });

    test('số null giữ null, không thành 0', () {
      final s = SalesInsights.fromJson(
        _response(
          totalSales: null,
          tiktok: _channel(sales: null, trendPct: null),
        ),
      );
      expect(s.totalSales, isNull);
      expect(s.averageOrderValue, isNull);
      expect(s.tiktok.sales, isNull);
      expect(s.tiktok.trendPct, isNull);
      final d = SalesInsights.fromJson(_response()).tiktok.deductions!;
      expect(d.platformFees, isNull);
      expect(d.sellerShippingCost, isNull);
      expect(d.buyerRefunds, 60000);
      expect(d.estimated, isTrue);
      expect(Formatters.vnd(null), '—');
      expect(Formatters.compactVnd(null), '—');
      expect(Formatters.percentValue(null, signed: true), '—');
    });

    test('BigDecimal dạng chuỗi vẫn đọc được; thiếu sàn thì chưa kết nối', () {
      final s = SalesInsights.fromJson({
        'periodDays': 30,
        'totalSales': '1250000.50',
        'shopee': null,
      });
      expect(s.totalSales, 1250000.5);
      expect(s.shopee.connected, isFalse);
      expect(s.shopee.products, isEmpty);
      expect(s.chart, isEmpty);
    });
  });

  test('topProducts: gộp cùng SKU hai sàn, xếp theo doanh thu, tối đa 5', () {
    final top = topProducts(SalesInsights.fromJson(_response()));
    expect([for (final p in top) p.sku], ['AT-TRANG-L', 'QJ-31', 'TT-889']);
    expect(top.first.units, 28);
    expect(top.first.sales, 2900000);
    expect(top.last.mapped, isFalse);

    final many = SalesInsights.fromJson(
      _response(
        shopee: _channel(
          products: [
            for (var i = 1; i <= 7; i++)
              _product(i, 'S$i', 'SP $i', i, i == 7 ? null : i * 1000),
          ],
        ),
        tiktok: _channel(),
      ),
    );
    final five = topProducts(many);
    expect(five, hasLength(5));
    expect([for (final p in five) p.sku], ['S6', 'S5', 'S4', 'S3', 'S2']);
  });

  test('percentValue: phần trăm có dấu, dấu phẩy thập phân', () {
    expect(Formatters.percentValue(12.5), '12,5%');
    expect(Formatters.percentValue(12.5, signed: true), '+12,5%');
    expect(Formatters.percentValue(-3.1, signed: true), '−3,1%');
    expect(Formatters.percentValue(0, signed: true), '0%');
  });

  group('countOrders', () {
    test('đủ đơn: số chính xác', () {
      final c = countOrders(
        _page([
          _order(
            1,
            OrderStatus.pending,
            _now.subtract(const Duration(hours: 1)),
          ),
          _order(
            2,
            OrderStatus.toShip,
            _now.subtract(const Duration(hours: 2)),
          ),
          _order(
            3,
            OrderStatus.pending,
            _now.subtract(const Duration(days: 2)),
          ),
        ]),
        _now,
      );
      expect(formatCount(c.today), '2');
      expect(formatCount(c.pending), '2');
      expect(formatCount(c.toShip), '1');
    });

    test('còn trang sau: chờ xử lý "n+"; hôm nay chính xác khi đã qua '
        'đơn hôm trước', () {
      final c = countOrders(
        _page([
          _order(
            1,
            OrderStatus.pending,
            _now.subtract(const Duration(hours: 1)),
          ),
          _order(
            2,
            OrderStatus.pending,
            _now.subtract(const Duration(days: 1)),
          ),
        ], totalPages: 3),
        _now,
      );
      expect(formatCount(c.today), '1');
      expect(formatCount(c.pending), '2+');

      final allToday = countOrders(
        _page([
          _order(
            1,
            OrderStatus.pending,
            _now.subtract(const Duration(hours: 1)),
          ),
        ], totalPages: 3),
        _now,
      );
      expect(formatCount(allToday.today), '1+');
    });

    test('ô Chờ xử lý / Chờ giao: không bao giờ "0+"; "Đã xử lý hết" chỉ '
        'khi đếm chính xác bằng 0', () {
      const inexactZero = (value: 0, exact: false);
      const exactZero = (value: 0, exact: true);
      const inexactSome = (value: 3, exact: false);
      expect(formatCount(inexactZero), '—');
      expect(formatCount(exactZero), '0');
      expect(formatCount(inexactSome), '3+');
      expect(countNoteOf(inexactZero), CountNote.seeOrders);
      expect(countNoteOf(exactZero), CountNote.allHandled);
      expect(countNoteOf(inexactSome), CountNote.hasWork);
      expect(countNoteOf((value: 1, exact: true)), CountNote.hasWork);
    });
  });

  group('todayRangeVn', () {
    test('00:00 giờ Việt Nam -> 17:00 UTC hôm trước, to = bây giờ', () {
      final now = DateTime.utc(2026, 11, 29, 8, 30); // 15:30 giờ VN
      final r = todayRangeVn(now);
      expect(r.from, DateTime.utc(2026, 11, 28, 17));
      expect(r.to, now);
      expect(r.from.isUtc && r.to.isUtc, isTrue);
    });

    test('sau 17:00 UTC đã là ngày mới ở Việt Nam', () {
      final r = todayRangeVn(DateTime.utc(2026, 11, 29, 18)); // 01:00 ngày 30
      expect(r.from, DateTime.utc(2026, 11, 29, 17));
    });

    test('đúng 00:00 giờ VN: to vẫn sau from (BE đòi to > from)', () {
      final r = todayRangeVn(DateTime.utc(2026, 11, 28, 17));
      expect(r.to.isAfter(r.from), isTrue);
    });
  });

  test('fetchRange gửi from/to dạng Instant UTC', () async {
    final backend = FakeBackend((o) async => (200, ok(_response())));
    await SalesInsightsRemoteRepository(fakeDio(backend)).fetchRange(
      DateTime.utc(2026, 11, 28, 17),
      DateTime.utc(2026, 11, 29, 8, 30),
    );
    expect(backend.requests.single.queryParameters, {
      'from': '2026-11-28T17:00:00.000Z',
      'to': '2026-11-29T08:30:00.000Z',
    });
  });

  test('Remote gọi GET /api/v1/ai/insights/sales?periodDays=', () async {
    final backend = FakeBackend((o) async => (200, ok(_response())));
    final repo = SalesInsightsRemoteRepository(fakeDio(backend));
    await repo.fetch(InsightsPeriod.days30);
    final req = backend.requests.single;
    expect(req.method, 'GET');
    expect(req.path, ApiPaths.salesInsights);
    expect(req.path, '/api/v1/ai/insights/sales');
    expect(req.queryParameters, {'periodDays': 30});
  });

  group('M-10 BE thật', () {
    late FakeBackend backend;

    Future<void> pump(
      WidgetTester tester, {
      UserRole role = UserRole.tenantAdmin,
      Map<String, Object?> Function(int periodDays)? body,
      bool todayFails = false,
    }) async {
      tester.view.physicalSize = const Size(360, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      backend = FakeBackend((o) async {
        if (o.queryParameters.containsKey('from')) {
          return todayFails
              ? (500, apiError('Lỗi'))
              : (200, ok(_response(totalSales: 1250000)));
        }
        final days = o.queryParameters['periodDays'] as int;
        return (200, ok((body ?? (d) => _response(periodDays: d))(days)));
      });
      await tester.pumpWidget(
        ProviderScope(
          retry: noAutoRetry,
          overrides: [
            appConfigProvider.overrideWithValue(testConfig),
            clockProvider.overrideWithValue(() => _now),
            currentRoleProvider.overrideWithValue(role),
            ordersUseRemoteProvider.overrideWithValue(true),
            inventoryUseRemoteProvider.overrideWithValue(true),
            salesInsightsUseRemoteProvider.overrideWithValue(true),
            salesInsightsRepositoryProvider.overrideWithValue(
              SalesInsightsRemoteRepository(fakeDio(backend)),
            ),
            accountProfileProvider.overrideWith(
              (ref) async => const AccountProfile(
                email: 'admin@shop.vn',
                storeName: 'Shop Thật',
              ),
            ),
            dashboardOrdersProvider.overrideWith(
              (ref) async => _page([
                _order(
                  1,
                  OrderStatus.pending,
                  _now.subtract(const Duration(hours: 1)),
                ),
              ]),
            ),
            inventoryListProvider.overrideWith(
              (ref) async => const [
                InventoryItem(
                  skuId: 11,
                  skuCode: 'AT-TRANG-L',
                  productName: 'Áo thun',
                  quantityOnHand: 0,
                ),
              ],
            ),
          ],
          child: MaterialApp(
            theme: SoTheme.light(),
            locale: const Locale('vi'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const DashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    String? text(WidgetTester tester, String key) =>
        tester.widget<Text>(find.byKey(Key(key))).data;

    /// Chữ số liệu của ô [key].
    String? text2(WidgetTester tester, String key) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(Text),
          ),
        )
        .elementAt(1)
        .data;

    testWidgets('Admin: không banner mẫu, số thật, cảnh báo AI "Sắp có"', (
      tester,
    ) async {
      await pump(tester);

      expect(find.byType(SoMockBanner), findsNothing);
      expect(find.text('Shop Thật · Chủ cửa hàng'), findsOneWidget);
      expect(find.text('6,8 tr'), findsOneWidget);
      // Ô kính "Doanh thu hôm nay": from = 00:00 giờ VN, to = bây giờ (UTC).
      expect(text2(tester, 'tile_revenue_today'), '1,25 tr');
      final today = backend.requests.singleWhere(
        (r) => r.queryParameters.containsKey('from'),
      );
      expect(today.queryParameters, {
        'from': '2026-11-28T17:00:00.000Z',
        'to': _now.toUtc().toIso8601String(),
      });
      expect(find.text('52'), findsOneWidget);
      expect(find.byKey(const Key('insights_period_label')), findsOneWidget);
      expect(find.byKey(const Key('sales_chart')), findsOneWidget);

      expect(text(tester, 'channel_cancel_shopee'), '4,2%');
      expect(text(tester, 'channel_trend_shopee'), '+12,5%');
      expect(text(tester, 'channel_received_shopee'), '4.500.000 ₫');
      // TikTok: trendPct null -> "—", dự kiến nhận là ước tính.
      expect(text(tester, 'channel_trend_tiktokShop'), '—');
      expect(find.text('Dự kiến nhận (ước tính)'), findsOneWidget);

      expect(find.byKey(const Key('top_unmapped_2')), findsOneWidget);
      expect(find.text('chưa liên kết SKU'), findsOneWidget);

      expect(find.byKey(const Key('ai_alerts_soon')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('ai_alerts_soon')),
          matching: find.text('Sắp có'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('đổi kỳ 30 / 90 ngày gọi lại API với periodDays mới', (
      tester,
    ) async {
      await pump(tester);
      List<Object?> periods() => [
        for (final r in backend.requests)
          if (r.queryParameters.containsKey('periodDays'))
            r.queryParameters['periodDays'],
      ];
      expect(periods(), [7]);

      await tester.tap(find.text('30 ngày'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('90 ngày'));
      await tester.pumpAndSettle();
      expect(periods(), [7, 30, 90]);
      // Đổi kỳ không gọi lại doanh thu hôm nay.
      expect(
        backend.requests.where((r) => r.queryParameters.containsKey('from')),
        hasLength(1),
      );
    });

    testWidgets('sàn chưa kết nối: nhãn "Chưa kết nối", không có số; số '
        'tiền null hiện "—"', (tester) async {
      await pump(
        tester,
        body: (d) => _response(
          periodDays: d,
          totalSales: null,
          tiktok: _channel(
            connected: false,
            shopName: null,
            sales: 0,
            orders: 0,
          ),
        ),
      );

      expect(
        find.byKey(const Key('channel_disconnected_tiktokShop')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('channel_disconnected_shopee')),
        findsNothing,
      );
      expect(find.byKey(const Key('channel_sales_tiktokShop')), findsNothing);
      expect(
        find.byKey(const Key('channel_connect_tiktokShop')),
        findsOneWidget,
      );
      // Tổng doanh thu null: ô Doanh thu và Giá trị TB đơn là "—".
      expect(
        find.descendant(
          of: find.byKey(const Key('tile_revenue')),
          matching: find.text('—'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('tile_aov')),
          matching: find.text('—'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('lỗi riêng ô Doanh thu hôm nay: ô đó "—", các ô khác vẫn '
        'có số', (tester) async {
      await pump(tester, todayFails: true);

      expect(text2(tester, 'tile_revenue_today'), '—');
      expect(
        find.descendant(
          of: find.byKey(const Key('tile_revenue_today')),
          matching: find.text('Không tải được'),
        ),
        findsOneWidget,
      );
      expect(text2(tester, 'tile_revenue'), '6,8 tr');
      expect(text2(tester, 'tile_pending'), '1');
      expect(find.byKey(const Key('insights_error')), findsNothing);
    });

    testWidgets('Staff: không gọi API doanh thu, không thấy doanh thu', (
      tester,
    ) async {
      await pump(tester, role: UserRole.staff);

      expect(backend.requests, isEmpty);
      expect(find.byType(SoMockBanner), findsNothing);
      expect(find.textContaining('Doanh thu'), findsNothing);
      expect(find.byKey(const Key('tile_orders_today')), findsOneWidget);
      expect(find.byKey(const Key('ai_alerts_soon')), findsOneWidget);
    });

    testWidgets('BE lỗi: báo lỗi ở phần doanh thu, ô việc vẫn hiện', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          retry: noAutoRetry,
          overrides: [
            appConfigProvider.overrideWithValue(testConfig),
            currentRoleProvider.overrideWithValue(UserRole.tenantAdmin),
            ordersUseRemoteProvider.overrideWithValue(true),
            salesInsightsRepositoryProvider.overrideWithValue(
              SalesInsightsRemoteRepository(
                fakeDio(FakeBackend((o) async => (500, apiError('Lỗi')))),
              ),
            ),
            accountProfileProvider.overrideWith(
              (ref) async => const AccountProfile(email: 'a@b.vn'),
            ),
            dashboardOrdersProvider.overrideWith((ref) async => _page([])),
            inventoryListProvider.overrideWith((ref) async => const []),
          ],
          child: MaterialApp(
            theme: SoTheme.light(),
            locale: const Locale('vi'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const DashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('insights_error')), findsOneWidget);
      expect(find.byKey(const Key('tile_pending')), findsOneWidget);
      expect(find.byKey(const Key('tile_revenue_today')), findsOneWidget);
      expect(find.byKey(const Key('tile_revenue')), findsNothing);
    });
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smartomni_mobile/app/router/routes.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/features/ai_insights/presentation/ai_screens.dart';
import 'package:smartomni_mobile/features/sales_calendar/data/calendar_json.dart';
import 'package:smartomni_mobile/features/sales_calendar/data/sales_calendar_repositories.dart';
import 'package:smartomni_mobile/features/sales_calendar/domain/sales_calendar.dart';
import 'package:smartomni_mobile/features/sales_calendar/presentation/sales_calendar_providers.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

/// Chủ nhật 06/12/2026.
final _now = DateTime(2026, 12, 6, 10);

CalendarEvent _ev(
  String key,
  DateTime start, [
  DateTime? end,
  CalendarSource source = CalendarSource.platform,
]) => CalendarEvent(
  eventKey: key,
  name: key,
  source: source,
  templateKey: source == CalendarSource.platform ? key : null,
  startDate: start,
  endDate: end ?? start,
);

/// Mở M-71 thẳng bằng route.
Future<SalesCalendarMockRepository> _openCalendar(
  WidgetTester tester, {
  String email = 'staff@demo.vn',
  bool tallView = true,
  List<Override> overrides = const [],
  SalesCalendarMockRepository? repo,
}) async {
  final r = repo ?? SalesCalendarMockRepository(clock: () => _now);
  await loginAs(
    tester,
    email,
    tallView: tallView,
    overrides: [
      clockProvider.overrideWithValue(() => _now),
      salesCalendarRepositoryProvider.overrideWithValue(r),
      ...overrides,
    ],
  );
  final ctx = tester.element(find.byType(Navigator).first);
  unawaited(GoRouter.of(ctx).push(Routes.merchantSalesCalendar));
  await tester.pumpAndSettle();
  return r;
}

void main() {
  test('Tổng quan "Sắp tới": sự kiện gần nhất chưa kết thúc, đang diễn ra '
      'trước, bỏ mốc Không tham gia và sự kiện đã qua', () {
    final past = _ev('past', DateTime(2026, 12, 1), DateTime(2026, 12, 3));
    final ongoing = _ev(
      'ongoing',
      DateTime(2026, 12, 5),
      DateTime(2026, 12, 8),
    );
    final later = _ev('later', DateTime(2026, 12, 12));
    final skipped = CalendarEvent(
      eventKey: 'skip',
      name: 'skip',
      source: CalendarSource.platform,
      startDate: DateTime(2026, 12, 7),
      endDate: DateTime(2026, 12, 7),
      decision: CalendarDecision.skip,
    );
    expect(CalendarRules.next([later, skipped, past, ongoing], _now), ongoing);
    expect(CalendarRules.next([later, skipped, past], _now), later);
    expect(CalendarRules.next([past, skipped], _now), isNull);
    expect(CalendarRules.daysUntil(later, _now), 6);
    expect(
      CalendarRules.daysUntil(_ev('t', DateTime(2026, 12, 6, 20)), _now),
      0,
    );
    expect(CalendarRules.daysUntil(ongoing, _now), -1);
  });

  group('CalendarRules', () {
    test('cells: tuần bắt đầu thứ Hai, đủ hàng 7 ô', () {
      // 01/12/2026 là thứ Ba.
      final c = CalendarRules.cells(2026, 12);
      expect(c.length, 35);
      expect(c.first, isNull);
      expect(c[1], DateTime(2026, 12, 1));
      expect(c[31], DateTime(2026, 12, 31));
      expect(c.last, isNull);
      // 02/2027 bắt đầu thứ Hai, 28 ngày: đúng 4 hàng.
      expect(CalendarRules.cells(2027, 2).length, 28);
    });

    test('shift qua năm', () {
      expect(CalendarRules.shift(2026, 12, 1), (2027, 1));
      expect(CalendarRules.shift(2026, 1, -1), (2025, 12));
    });

    test('byDate: sự kiện nhiều ngày có mặt mọi ngày, cắt theo tháng', () {
      final map = CalendarRules.byDate(
        [
          _ev('a', DateTime(2026, 11, 29), DateTime(2026, 12, 2)),
          _ev('b', DateTime(2026, 12, 2)),
          _ev('c', DateTime(2027, 1, 1)),
        ],
        2026,
        12,
      );
      expect(map.keys, [DateTime(2026, 12, 1), DateTime(2026, 12, 2)]);
      expect(map[DateTime(2026, 12, 2)]!.map((e) => e.eventKey), ['a', 'b']);
    });

    test(
      'inMonth: chạm tháng, mỗi eventKey một lần, sớm trước rồi theo tên',
      () {
        final list = CalendarRules.inMonth(
          [
            _ev('z', DateTime(2026, 12, 3)),
            _ev('b', DateTime(2026, 12, 1)),
            _ev('a', DateTime(2026, 12, 3)),
            _ev('b', DateTime(2026, 12, 1)),
            _ev('x', DateTime(2026, 11, 30)),
          ],
          2026,
          12,
        );
        expect(list.map((e) => e.eventKey), ['b', 'a', 'z']);
      },
    );

    test('quyền thao tác theo nguồn', () {
      final tpl = _ev('t', DateTime(2026, 12, 12));
      final live = _ev('l', _now, _now, CalendarSource.live);
      expect(CalendarRules.canDecide(tpl), isTrue);
      expect(CalendarRules.canDecide(live), isFalse);
      expect(CalendarRules.readOnly(live), isTrue);
      expect(CalendarRules.showsForecast(live), isFalse);
      expect(CalendarRules.showsForecast(tpl), isTrue);
    });

    test('parseUplift: trống = tự động, 0–500, nhận dấu phẩy', () {
      expect(CalendarRules.parseUplift(''), (null, null));
      expect(CalendarRules.parseUplift('12,5'), (12.5, null));
      expect(CalendarRules.parseUplift('abc'), (null, UpliftError.notNumber));
      expect(CalendarRules.parseUplift('501'), (null, UpliftError.outOfRange));
      expect(CalendarRules.parseUplift('-1'), (null, UpliftError.outOfRange));
    });

    test('effectiveUplift: BE → shop đặt → dự báo', () {
      const p = UpliftPrediction(predictedUpliftPct: 30);
      final base = CalendarEvent(
        eventKey: 'k',
        name: 'k',
        source: CalendarSource.platform,
        startDate: _now,
        endDate: _now,
        prediction: p,
      );
      expect(CalendarRules.effectiveUplift(base), 30);
      expect(
        CalendarRules.effectiveUplift(
          CalendarEvent(
            eventKey: 'k',
            name: 'k',
            source: CalendarSource.platform,
            startDate: _now,
            endDate: _now,
            prediction: p,
            expectedUpliftPct: 50,
          ),
        ),
        50,
      );
    });
  });

  test('JSON: ngày LocalDate, isPast/isOngoing, dự báo, mốc mùa', () {
    final m = calendarMonthFromJson(
      {
        'year': 2026,
        'month': 12,
        'seasonNotes': [
          {'eventKey': 's1', 'name': 'Cuối năm', 'platform': 'BOTH'},
        ],
        'events': [
          {
            'eventKey': 'platform:12.12',
            'templateKey': '12.12',
            'source': 'platform',
            'name': '12.12',
            'platform': 'SHOPEE',
            'startDate': '2026-12-12',
            'endDate': '2026-12-12',
            'decision': 'JOIN',
            'isPast': false,
            'isOngoing': true,
            'appliesTo': 'SKU',
            'skuIds': [1, 2],
            'prediction': {
              'predictedUpliftPct': 85.5,
              'confidence': 'HIGH',
              'source': 'HISTORICAL_SAME_TYPE',
              'sampleEventCount': 2,
              'sampleEventNames': ['11.11'],
            },
          },
          {'eventKey': 'bad'},
        ],
      },
      2026,
      12,
    );
    final e = m.events.single;
    expect(e.startDate, DateTime(2026, 12, 12));
    expect(e.platform, CalendarPlatform.shopee);
    expect(e.decision, CalendarDecision.join);
    expect([e.isPast, e.isOngoing, e.appliesToSkus], [false, true, true]);
    expect(e.skuIds, [1, 2]);
    expect(e.prediction!.confidence, ForecastConfidence.high);
    expect(e.prediction!.basis, ForecastBasis.sameType);
    expect(m.seasonNotes.single.name, 'Cuối năm');
    expect(calendarDateJson(DateTime(2026, 1, 5)), '2026-01-05');
  });

  test('remote: month, decisions (mã mốc được mã hóa)', () async {
    final backend = FakeBackend(
      (o) async => (200, ok({'year': 2026, 'month': 12, 'events': []})),
    );
    final repo = SalesCalendarRemoteRepository(fakeDio(backend));
    await repo.month(2026, 12);
    expect(backend.requests.last.path, ApiPaths.calendarMonth);
    expect(backend.requests.last.queryParameters, {'year': 2026, 'month': 12});

    await repo.setDecision(
      'shopee 12.12',
      decision: CalendarDecision.skip,
      upliftPct: 20,
      notes: 'n',
    );
    final put = backend.requests.last;
    expect(put.method, 'PUT');
    expect(put.path, '/api/v1/ai/calendar/decisions/shopee%2012.12');
    expect(put.data, {
      'decision': 'SKIP',
      'expectedUpliftPct': 20.0,
      'notes': 'n',
    });

    await repo.clearDecision('shopee 12.12');
    expect(backend.requests.last.method, 'DELETE');
  });

  testWidgets('M-71: tháng, chọn ngày, chuyển tháng', (tester) async {
    await _openCalendar(tester);
    expect(find.byKey(const Key('cal_mock_banner')), findsOneWidget);
    expect(find.text('Tháng 12, 2026'), findsOneWidget);
    // Flash sale (5–8), Shopee 12.12, TikTok 12.12, Livestream (18), Ngày lương.
    expect(find.text('Sự kiện trong tháng (5)'), findsOneWidget);
    expect(find.text('Mùa mua sắm cuối năm'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('cal_day_2026-12-12')));
    expect(find.text('Ngày 12/12/2026 (2)'), findsOneWidget);
    expect(find.text('Ngày lương'), findsNothing);
    await tapVisible(tester, find.byKey(const Key('cal_show_month')));
    expect(find.text('Sự kiện trong tháng (5)'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('cal_day_2026-12-01')));
    expect(find.byKey(const Key('cal_empty')), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('cal_next')));
    expect(find.text('Tháng 1, 2027'), findsOneWidget);
    expect(find.text('Shopee 1.1 Sale'), findsOneWidget);
    expect(find.text('Flash Sale trên Shopee'), findsNothing);
  });

  testWidgets('mốc sàn: dự báo, Tham gia, ghi đè mức tăng, bỏ chọn', (
    tester,
  ) async {
    final repo = await _openCalendar(tester);
    const row = Key('cal_event_platform:shopee-12.12');
    await tapVisible(tester, find.byKey(row));
    expect(find.textContaining('+85%', findRichText: true), findsOneWidget);
    expect(find.text('Độ tin cậy cao'), findsOneWidget);
    expect(find.textContaining('Dựa trên 2 đợt sale'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('cal_join')));
    expect(find.text('Đã lưu kế hoạch tham gia'), findsOneWidget);
    expect(repo.decisions['shopee-12.12'], (CalendarDecision.join, null));
    expect(
      find.descendant(of: find.byKey(row), matching: find.text('Tham gia')),
      findsOneWidget,
    );

    await tapVisible(tester, find.byKey(row));
    await tapVisible(tester, find.byKey(const Key('cal_manual_toggle')));
    await tester.enterText(find.byKey(const Key('cal_manual_uplift')), '600');
    await tapVisible(tester, find.byKey(const Key('cal_manual_save')));
    expect(find.byKey(const Key('cal_manual_error')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('cal_manual_uplift')), '120');
    await tapVisible(tester, find.byKey(const Key('cal_manual_save')));
    expect(repo.decisions['shopee-12.12'], (CalendarDecision.join, 120.0));

    await tapVisible(tester, find.byKey(row));
    expect(find.text('Dự báo tùy chỉnh'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('cal_forecast')),
        matching: find.textContaining('+120%', findRichText: true),
      ),
      findsOneWidget,
    );
    await tapVisible(tester, find.byKey(const Key('cal_manual_toggle')));
    await tapVisible(tester, find.byKey(const Key('cal_manual_reset')));
    expect(repo.decisions['shopee-12.12'], (CalendarDecision.join, null));

    await tapVisible(tester, find.byKey(row));
    await tapVisible(tester, find.byKey(const Key('cal_skip')));
    expect(repo.decisions['shopee-12.12']!.$1, CalendarDecision.skip);
    await tapVisible(tester, find.byKey(row));
    await tapVisible(tester, find.byKey(const Key('cal_clear')));
    expect(find.text('Đã bỏ lựa chọn tham gia'), findsOneWidget);
    expect(repo.decisions, isEmpty);
  });

  testWidgets('khuyến mãi đang chạy trên sàn: chỉ đọc', (tester) async {
    await _openCalendar(tester);
    await tapVisible(tester, find.byKey(const Key('cal_event_live:flash')));
    expect(find.byKey(const Key('cal_live_note')), findsOneWidget);
    expect(find.byKey(const Key('cal_forecast')), findsNothing);
    expect(find.byKey(const Key('cal_join')), findsNothing);
  });

  testWidgets('BE thật: không banner mẫu, lỗi → Thử lại', (tester) async {
    var fail = true;
    final backend = FakeBackend((o) async {
      if (fail) return (500, apiError('Lỗi máy chủ'));
      return (200, ok({'year': 2026, 'month': 12, 'events': []}));
    });
    await loginAs(
      tester,
      'admin@demo.vn',
      tallView: true,
      overrides: [
        clockProvider.overrideWithValue(() => _now),
        salesCalendarUseRemoteProvider.overrideWithValue(true),
        salesCalendarRepositoryProvider.overrideWithValue(
          SalesCalendarRemoteRepository(fakeDio(backend)),
        ),
      ],
    );
    final ctx = tester.element(find.byType(Navigator).first);
    unawaited(GoRouter.of(ctx).push(Routes.merchantSalesCalendar));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cal_error')), findsOneWidget);
    expect(find.byKey(const Key('cal_mock_banner')), findsNothing);
    fail = false;
    await tapVisible(tester, find.text('Thử lại'));
    expect(find.text('Sự kiện trong tháng (0)'), findsOneWidget);
    expect(backend.calls(ApiPaths.calendarMonth), 2);
  });

  testWidgets('M-71 và sheet vừa 360dp, chữ 130%', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openCalendar(tester, tallView: false);
    expect(tester.takeException(), isNull);
    await tapVisible(
      tester,
      find.byKey(const Key('cal_event_platform:shopee-12.12')),
    );
    await tapVisible(tester, find.byKey(const Key('cal_manual_toggle')));
    expect(tester.takeException(), isNull);
  });

  group('sự kiện shop', () {
    test(
      'validate: tên, ngày, giảm giá 0–100, mức tăng 0–500, SKU, ghi chú',
      () {
        Set<ShopEventError> v({
          String name = 'A',
          DateTime? start,
          DateTime? end,
          String discount = '',
          String uplift = '',
          bool skus = false,
          List<int> ids = const [],
          String details = '',
        }) => ShopEventRules.validate(
          name: name,
          start: start ?? DateTime(2026, 12, 20),
          end: end,
          discount: discount,
          uplift: uplift,
          appliesToSkus: skus,
          skuIds: ids,
          details: details,
        );
        expect(v(), isEmpty);
        expect(v(name: '  '), {ShopEventError.noName});
        expect(v(name: 'x' * 101), {ShopEventError.nameTooLong});
        expect(v(end: DateTime(2026, 12, 19)), {ShopEventError.endBeforeStart});
        expect(v(discount: '101'), {ShopEventError.discountRange});
        expect(v(discount: '15,5'), isEmpty);
        expect(v(uplift: '600'), {ShopEventError.upliftRange});
        expect(v(skus: true), {ShopEventError.noSkus});
        expect(v(skus: true, ids: [1]), isEmpty);
        expect(v(details: 'x' * 301), {ShopEventError.detailsTooLong});
        expect(
          ShopEventRules.validate(
            name: 'A',
            start: null,
            end: null,
            discount: '',
            uplift: '',
            appliesToSkus: false,
            skuIds: const [],
            details: '',
          ),
          {ShopEventError.noStart},
        );
      },
    );

    test('toJson như web: kết thúc mặc định = bắt đầu, ALL thì bỏ SKU', () {
      final d = ShopEventDraft(
        name: '  Live  ',
        startDate: DateTime(2026, 12, 20),
        platform: CalendarPlatform.shopee,
        eventType: ShopEventType.promotion,
        discountPercent: 15,
        skuIds: const [1, 2],
        details: '  ',
      );
      expect(d.toJson(calendarDateJson), {
        'name': 'Live',
        'platform': 'SHOPEE',
        'eventType': 'Khuyến mãi riêng',
        'startDate': '2026-12-20',
        'endDate': '2026-12-20',
        'discountPercent': 15.0,
        'expectedUpliftPct': null,
        'appliesTo': 'ALL',
        'skuIds': <int>[],
        'details': null,
      });
      expect(ShopEventType.fromCode('Flash'), ShopEventType.other);
      expect(ShopEventType.fromCode(null), ShopEventType.promotion);
    });

    test('remote: tạo, sửa, xóa, hiệu quả', () async {
      final backend = FakeBackend(
        (o) async => (
          200,
          ok({
            'state': 'AVAILABLE',
            'baselineQuality': 'PARTIAL',
            'baselineDays': 14,
            'eventRevenue': 1000000,
            'eventOrders': 3,
            'eventUnits': 5,
            'revenueUpliftPct': -12.5,
            'topSkus': [
              {'skuId': 1, 'skuCode': 'A', 'name': 'B', 'units': 4},
            ],
          }),
        ),
      );
      final repo = SalesCalendarRemoteRepository(fakeDio(backend));
      final draft = ShopEventDraft(
        name: 'X',
        startDate: DateTime(2026, 12, 20),
        appliesToSkus: true,
        skuIds: const [7],
      );
      await repo.createEvent(draft);
      expect(backend.requests.last.method, 'POST');
      expect(backend.requests.last.path, ApiPaths.calendarEvents);
      expect((backend.requests.last.data as Map)['skuIds'], [7]);
      await repo.updateEvent(5, draft);
      expect(backend.requests.last.method, 'PUT');
      expect(backend.requests.last.path, '/api/v1/ai/calendar/events/5');
      await repo.deleteEvent(5);
      expect(backend.requests.last.method, 'DELETE');
      final impact = await repo.impact('platform:12.12 sale');
      expect(
        backend.requests.last.path,
        '/api/v1/ai/calendar/events/platform%3A12.12%20sale/impact',
      );
      expect(impact.available, isTrue);
      expect(impact.partialBaseline, isTrue);
      expect(impact.revenueUpliftPct, -12.5);
      expect(impact.topSkus.single.units, 4);
    });

    testWidgets('thêm sự kiện cho ngày đang chọn, kiểm form', (tester) async {
      final repo = await _openCalendar(tester);
      await tapVisible(tester, find.byKey(const Key('cal_day_2026-12-20')));
      await tapVisible(tester, find.byKey(const Key('cal_add')));
      expect(find.text('Thêm đợt sale riêng'), findsOneWidget);
      expect(find.text('20/12/2026'), findsNWidgets(2));

      await tapVisible(tester, find.byKey(const Key('ev_submit')));
      expect(find.byKey(const Key('ev_name_error')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('ev_name')),
        'Sale giữa tháng',
      );
      await tapVisible(tester, find.byKey(const Key('ev_platform_SHOPEE')));
      await tapVisible(tester, find.byKey(const Key('ev_type_promotion')));
      await tester.enterText(find.byKey(const Key('ev_discount')), '150');
      await tapVisible(tester, find.byKey(const Key('ev_submit')));
      expect(find.byKey(const Key('ev_discount_error')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('ev_discount')), '20');

      await tapVisible(tester, find.byKey(const Key('ev_scope_sku')));
      await tapVisible(tester, find.byKey(const Key('ev_submit')));
      expect(find.byKey(const Key('ev_sku_error')), findsOneWidget);
      final firstSku = find
          .byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith('ev_sku_') &&
                (w.key! as ValueKey<String>).value != 'ev_sku_error',
          )
          .first;
      await tapVisible(tester, firstSku);
      await tapVisible(tester, find.byKey(const Key('ev_submit')));

      expect(find.text('Đã thêm sự kiện vào lịch'), findsOneWidget);
      final added = repo.shopEvents.last;
      expect(added.name, 'Sale giữa tháng');
      expect(added.platform, CalendarPlatform.shopee);
      expect(added.eventType, 'Khuyến mãi riêng');
      expect(added.startDate, DateTime(2026, 12, 20));
      expect(added.discountPercent, 20);
      expect(added.skuIds, hasLength(1));
      expect(find.text('Sale giữa tháng'), findsOneWidget);
    });

    testWidgets('sửa rồi xóa sự kiện shop', (tester) async {
      final repo = await _openCalendar(tester);
      const row = Key('cal_event_shop-1');
      await tapVisible(tester, find.byKey(row));
      await tapVisible(tester, find.byKey(const Key('cal_edit')));
      expect(find.text('Chỉnh sửa đợt sale'), findsOneWidget);
      expect(find.text('Livestream ra mắt bộ sưu tập'), findsWidgets);
      await tester.enterText(find.byKey(const Key('ev_name')), 'Live Noel');
      await tapVisible(tester, find.byKey(const Key('ev_submit')));
      expect(find.text('Đã cập nhật sự kiện'), findsOneWidget);
      expect(repo.shopEvents.single.name, 'Live Noel');
      expect(repo.shopEvents.single.discountPercent, 15);

      await tapVisible(tester, find.byKey(row));
      await tapVisible(tester, find.byKey(const Key('cal_delete')));
      await tapVisible(tester, find.byKey(const Key('hub_confirm_ok')));
      expect(find.text('Đã xóa sự kiện'), findsOneWidget);
      expect(repo.shopEvents, isEmpty);
      expect(find.byKey(row), findsNothing);
    });

    testWidgets('hiệu quả thực tế: Manager không thấy số tiền', (tester) async {
      await _openCalendar(tester);
      await tapVisible(tester, find.byKey(const Key('cal_prev')));
      await tapVisible(
        tester,
        find.byKey(const Key('cal_event_platform:payday-11')),
      );
      expect(find.byKey(const Key('cal_impact')), findsOneWidget);
      expect(find.text('64 đơn (92 sp)'), findsOneWidget);
      expect(find.text('+35%'), findsOneWidget);
      expect(find.text('Doanh số sự kiện'), findsNothing);
      expect(find.textContaining('₫'), findsNothing);
      // Đã qua: không còn khối dự báo.
      expect(find.byKey(const Key('cal_forecast')), findsNothing);
    });

    testWidgets('hiệu quả thực tế: Admin thấy doanh số', (tester) async {
      await _openCalendar(tester, email: 'admin@demo.vn');
      await tapVisible(tester, find.byKey(const Key('cal_prev')));
      await tapVisible(
        tester,
        find.byKey(const Key('cal_event_platform:payday-11')),
      );
      expect(find.text('Doanh số sự kiện'), findsOneWidget);
      expect(find.text('+42%'), findsOneWidget);
      expect(find.text('SKU bán chạy trong sự kiện'), findsOneWidget);
    });

    testWidgets('Xem dự báo mở màn Dự báo AI', (tester) async {
      await _openCalendar(tester);
      await tapVisible(
        tester,
        find.byKey(const Key('cal_event_platform:shopee-12.12')),
      );
      await tapVisible(tester, find.byKey(const Key('cal_view_forecast')));
      expect(find.byType(SkuForecastScreen), findsOneWidget);
    });

    testWidgets('form vừa 360dp, chữ 130%', (tester) async {
      useNarrowPhone(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _openCalendar(tester, tallView: false);
      await tapVisible(tester, find.byKey(const Key('cal_add')));
      await tapVisible(tester, find.byKey(const Key('ev_scope_sku')));
      await tapVisible(tester, find.byKey(const Key('ev_uplift_toggle')));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Manager mở Lịch bán hàng từ nhóm Phân tích của tab Thêm', (
    tester,
  ) async {
    await loginAs(
      tester,
      'staff@demo.vn',
      tallView: true,
      overrides: [
        clockProvider.overrideWithValue(() => _now),
        salesCalendarRepositoryProvider.overrideWithValue(
          SalesCalendarMockRepository(clock: () => _now),
        ),
      ],
    );
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('menu_sales_calendar')));
    expect(find.text('Tháng 12, 2026'), findsOneWidget);
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smartomni_mobile/app/router/routes.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/tiktok_settlements/data/settlement_repositories.dart';
import 'package:smartomni_mobile/features/tiktok_settlements/domain/settlement.dart';
import 'package:smartomni_mobile/features/tiktok_settlements/presentation/settlement_providers.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

final _now = DateTime(2026, 12, 6, 10);

Future<void> _open(
  WidgetTester tester, {
  bool tallView = true,
  List<Override> overrides = const [],
}) async {
  await loginAs(
    tester,
    'admin@demo.vn',
    tallView: tallView,
    overrides: [clockProvider.overrideWithValue(() => _now), ...overrides],
  );
  final ctx = tester.element(find.byType(Navigator).first);
  unawaited(GoRouter.of(ctx).push(Routes.merchantSettlements));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => MockDelay.enabled = false);

  test('khoảng ngày: 30 ngày gần nhất, giây epoch đầu / cuối ngày', () {
    final r = SettlementRules.defaultRange(_now);
    expect(r.from, DateTime(2026, 11, 7));
    expect(r.to, DateTime(2026, 12, 6));
    final s = SettlementRules.epochSeconds(r);
    expect(s.from, DateTime(2026, 11, 7).millisecondsSinceEpoch ~/ 1000);
    expect(
      s.to,
      DateTime(2026, 12, 6, 23, 59, 59).millisecondsSinceEpoch ~/ 1000,
    );
    expect(SettlementRules.valid((from: r.to, to: r.to)), isTrue);
    expect(SettlementRules.valid((from: r.to, to: r.from)), isFalse);
  });

  test('remote: settlements, escrow, sync', () async {
    final backend = FakeBackend((o) async {
      if (o.path.endsWith('/settlements')) {
        return (
          200,
          ok({
            'settlements': [
              {
                'statementId': '5779',
                'statementTime': 1765000000,
                'settlementAmount': 120000,
                'currency': 'VND',
                'status': 'COMPLETED',
              },
            ],
            'nextPageToken': 'abc',
            'total': 21,
            'estimated': true,
            'source': 'ESTIMATED_FROM_ORDERS',
            'totals': {'orderCount': 21, 'totalAmount': 999000},
          }),
        );
      }
      if (o.path.contains('/escrow/')) {
        return (200, ok({'orderId': '5779', 'buyerTotalAmount': 100000}));
      }
      return (200, ok({'settledSynced': 3, 'unsettledSynced': 1, 'failed': 0}));
    });
    final repo = SettlementRemoteRepository(fakeDio(backend));
    final range = SettlementRules.defaultRange(_now);
    final s = SettlementRules.epochSeconds(range);
    final page = await repo.page(range, pageToken: 'tok');
    expect(backend.requests.last.queryParameters, {
      'fromDate': s.from,
      'toDate': s.to,
      'pageSize': 20,
      'pageToken': 'tok',
    });
    expect(page.estimated, isTrue);
    expect(page.nextPageToken, 'abc');
    expect(page.totals!.orderCount, 21);
    expect(
      page.rows.single.statementTime,
      DateTime.fromMillisecondsSinceEpoch(1765000000 * 1000),
    );
    await repo.page(range);
    expect(
      backend.requests.last.queryParameters.containsKey('pageToken'),
      isFalse,
    );

    final e = await repo.escrow('57 79');
    expect(backend.requests.last.path, '/api/v1/tiktok/finance/escrow/57%2079');
    expect(e.feesUnknown, isTrue);

    final sync = await repo.sync(range);
    expect(backend.requests.last.method, 'POST');
    expect(backend.requests.last.path, ApiPaths.tiktokFinanceSync);
    expect(sync, (settled: 3, unsettled: 1, failed: 0));
  });

  testWidgets('T-70: ước tính, tổng, phân trang, tiền về, đồng bộ', (
    tester,
  ) async {
    await _open(tester);
    expect(find.byKey(const Key('stl_mock_banner')), findsOneWidget);
    expect(find.byKey(const Key('stl_estimated')), findsOneWidget);
    expect(find.text('07/11/2026'), findsOneWidget);
    expect(find.text('Trang 1 · 23 dòng'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('stl_next')));
    expect(find.text('Trang 2 · 23 dòng'), findsOneWidget);
    expect(find.byKey(const Key('stl_577900083761')), findsOneWidget);
    expect(find.byKey(const Key('stl_577900083021')), findsNothing);
    await tapVisible(tester, find.byKey(const Key('stl_prev')));
    expect(find.text('Trang 1 · 23 dòng'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('stl_577900083021')));
    expect(find.byKey(const Key('stl_escrow')), findsOneWidget);
    expect(find.text('Đơn TikTok Shop 577900083021'), findsOneWidget);
    expect(find.byKey(const Key('stl_escrow_no_fees')), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('stl_escrow_close')));

    await tapVisible(tester, find.byKey(const Key('stl_sync')));
    expect(
      find.text('Đã đồng bộ 18 khoản đã đối soát, 5 chưa đối soát, 0 lỗi.'),
      findsOneWidget,
    );
  });

  testWidgets('T-70 BE thật: chưa kết nối TikTok → nút Kết nối', (
    tester,
  ) async {
    final backend = FakeBackend(
      (o) async => (
        409,
        {
          ...apiError('TikTok Shop is not connected'),
          'errorCode': 'TIKTOK_NOT_CONNECTED',
        },
      ),
    );
    await _open(
      tester,
      overrides: [
        settlementsUseRemoteProvider.overrideWithValue(true),
        settlementRepositoryProvider.overrideWithValue(
          SettlementRemoteRepository(fakeDio(backend)),
        ),
      ],
    );
    expect(find.byKey(const Key('stl_mock_banner')), findsNothing);
    expect(find.byKey(const Key('stl_disconnected')), findsOneWidget);
    expect(find.text('Kết nối TikTok Shop'), findsOneWidget);
  });

  testWidgets('T-70 vừa 360dp, chữ 130%', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, tallView: false);
    expect(tester.takeException(), isNull);
  });
}

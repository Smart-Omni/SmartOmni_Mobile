import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/features/shop_health/data/shop_health_json.dart';
import 'package:smartomni_mobile/features/shop_health/data/shop_health_repositories.dart';
import 'package:smartomni_mobile/features/shop_health/domain/shop_health.dart';
import 'package:smartomni_mobile/features/shop_health/presentation/shop_health_providers.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

final _now = DateTime(2026, 12, 6, 10);

Map<String, Object?> _healthJson({
  int penalty = 0,
  double lsr = 1,
  double ldr = 1,
  int due = 0,
  bool tiktok = true,
}) => {
  'updatedAt': '2026-12-06T03:00:00Z',
  'timezone': 'Asia/Ho_Chi_Minh',
  'totalDueSoon': due,
  'shopee': {
    'state': 'AVAILABLE',
    'connected': true,
    'quarterLabel': 'Q4/2026',
    'weekLabel': '23/11 – 29/11',
    'penaltyPoints': penalty,
    'penaltyEvents': [
      {
        'referenceId': 9,
        'violationType': 3,
        'label': 'Giao trễ',
        'points': 1,
        'issueTimeEpochSec': 1764000000,
      },
    ],
    'ongoingPunishments': [
      {'referenceId': 1, 'punishmentType': 2},
    ],
    'lsr': {
      'state': 'AVAILABLE',
      'currentPeriod': lsr,
      'lastPeriod': 2.5,
      'targetValue': 10,
      'targetComparator': '<',
      'affectedCount': 4,
    },
    'nfr': {'currentPeriod': 0.5, 'targetValue': 10},
    'dueSoon': due,
    'lateOrdersCount': 0,
  },
  'tiktok': {
    'state': tiktok ? 'ESTIMATED' : 'UNAVAILABLE',
    'unavailableReason': tiktok ? null : 'Chưa kết nối TikTok Shop',
    'connected': tiktok,
    'windowLabel': '7 ngày gần nhất',
    'checkedOrders': 50,
    'estimatedLdr': ldr,
    'lateDispatchCount': 1,
    'sfcrState': 'MISSING_FIELDS',
    'collectionDelayState': 'ESTIMATED',
    'collectionDelayRate': 0,
    'lateCollectionCount': 0,
    'dueSoon': 0,
  },
};

Future<void> _openHealth(
  WidgetTester tester, {
  String email = 'staff@demo.vn',
  List<Override> overrides = const [],
}) async {
  await loginAs(
    tester,
    email,
    tallView: true,
    overrides: [clockProvider.overrideWithValue(() => _now), ...overrides],
  );
  await tester.tap(find.byKey(const Key('nav_more')));
  await tester.pumpAndSettle();
  await tapVisible(tester, find.byKey(const Key('menu_shop_health')));
}

void main() {
  group('HealthRules (như web)', () {
    test('penaltyTone: 0 ổn, 1–2 chú ý, từ 3 nguy cơ', () {
      expect(HealthRules.penaltyTone(null), isNull);
      expect(HealthRules.penaltyTone(0), HealthTone.healthy);
      expect(HealthRules.penaltyTone(2), HealthTone.warning);
      expect(HealthRules.penaltyTone(3), HealthTone.danger);
    });

    test('rateTone: ≥ mục tiêu nguy cơ, ≥ 60% mục tiêu chú ý', () {
      expect(HealthRules.rateTone(null, 10), isNull);
      expect(HealthRules.rateTone(5.9, 10), HealthTone.healthy);
      expect(HealthRules.rateTone(6, 10), HealthTone.warning);
      expect(HealthRules.rateTone(10, 10), HealthTone.danger);
      expect(HealthRules.rateTone(2.4, 4), HealthTone.warning);
      // Thiếu mục tiêu: dùng 10%.
      expect(HealthRules.rateTone(9, null), HealthTone.warning);
    });

    test('barFraction: giá trị × 5%, tối thiểu 3% khi > 0, tối đa 100%', () {
      expect(HealthRules.barFraction(0), 0);
      expect(HealthRules.barFraction(0.2), 0.03);
      expect(HealthRules.barFraction(4), 0.2);
      expect(HealthRules.barFraction(40), 1);
    });

    test('readings: mục cần chú ý lên đầu, bỏ chỉ số chưa có dữ liệu', () {
      final h = shopHealthFromJson(
        _healthJson(penalty: 1, lsr: 12, ldr: 1, due: 2),
      );
      final r = HealthRules.readings(h);
      expect(r.map((e) => e.check), [
        HealthCheck.shopeeLsr, // nguy cơ
        HealthCheck.shopeePenalty, // chú ý
        HealthCheck.dueSoon, // chú ý
        HealthCheck.shopeeNfr,
        HealthCheck.tiktokLdr,
        HealthCheck.tiktokCollection,
      ]);
      expect(r.where((e) => e.needsAttention).length, 3);
      expect(HealthRules.tiktokFirst(r), isFalse);

      final tk = HealthRules.readings(shopHealthFromJson(_healthJson(ldr: 5)));
      expect(tk.first.check, HealthCheck.tiktokLdr);
      expect(HealthRules.tiktokFirst(tk), isTrue);

      final off = HealthRules.readings(
        shopHealthFromJson(_healthJson(tiktok: false)),
      );
      expect(off.any((e) => e.check.name.startsWith('tiktok')), isFalse);
    });
  });

  test('JSON: điểm phạt, hạn chế, tỷ lệ, giờ epoch', () {
    final h = shopHealthFromJson(_healthJson(penalty: 2, lsr: 3.5));
    final s = h.shopee!;
    expect(s.available, isTrue);
    expect(s.penaltyPoints, 2);
    expect(s.ongoingPunishments, 1);
    expect(s.penaltyEvents.single.issuedAt, isNotNull);
    expect([s.lsr!.current, s.lsr!.last, s.lsr!.affectedCount], [3.5, 2.5, 4]);
    expect(h.tiktok!.available, isTrue);
    expect(h.tiktok!.sfcrEstimated, isFalse);
    expect(h.updatedAt, isNotNull);
    expect(shopHealthFromJson(null).shopee, isNull);
  });

  test('remote: GET /api/v1/ai/insights/health', () async {
    final backend = FakeBackend((o) async => (200, ok(_healthJson())));
    final h = await ShopHealthRemoteRepository(fakeDio(backend)).fetch();
    expect(backend.requests.single.path, ApiPaths.shopHealth);
    expect(h.shopee!.quarterLabel, 'Q4/2026');
  });

  testWidgets('Manager mở từ Thêm: mục cần chú ý lên đầu, (i) giải thích', (
    tester,
  ) async {
    await _openHealth(tester);
    expect(find.byKey(const Key('health_mock_banner')), findsOneWidget);
    // Mẫu: 3 điểm phạt (nguy cơ), LSR 6,8% (chú ý), 5 đơn sắp hạn (chú ý).
    expect(find.text('3 chỉ số cần chú ý'), findsOneWidget);
    final penalty = tester.getTopLeft(
      find.byKey(const Key('health_attention_shopeePenalty')),
    );
    final lsr = tester.getTopLeft(
      find.byKey(const Key('health_attention_shopeeLsr')),
    );
    final due = tester.getTopLeft(
      find.byKey(const Key('health_attention_dueSoon')),
    );
    expect(penalty.dy < lsr.dy && lsr.dy < due.dy, isTrue);
    expect(find.text('6,8%'), findsNWidgets(2));
    expect(find.text('1 hạn chế đang áp dụng'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('health_info_shopeeNfr')));
    expect(find.byKey(const Key('health_hint_shopeeNfr')), findsOneWidget);
    expect(find.textContaining('khuyến nghị < 2%'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('health_hint_close')));
    expect(find.byKey(const Key('health_hint_shopeeNfr')), findsNothing);
  });

  group('BE thật', () {
    testWidgets('không banner mẫu; TikTok chưa kết nối; lỗi → Thử lại', (
      tester,
    ) async {
      var fail = true;
      final backend = FakeBackend((o) async {
        if (fail) return (500, apiError('Lỗi máy chủ'));
        return (200, ok(_healthJson(tiktok: false)));
      });
      await _openHealth(
        tester,
        email: 'admin@demo.vn',
        overrides: [
          shopHealthUseRemoteProvider.overrideWithValue(true),
          shopHealthRepositoryProvider.overrideWithValue(
            ShopHealthRemoteRepository(fakeDio(backend)),
          ),
        ],
      );
      expect(find.byKey(const Key('health_error')), findsOneWidget);
      expect(find.byKey(const Key('health_mock_banner')), findsNothing);
      fail = false;
      await tapVisible(tester, find.text('Thử lại'));
      expect(find.text('Các chỉ số đang ổn'), findsOneWidget);
      expect(find.text('Chưa kết nối TikTok Shop'), findsOneWidget);
      expect(backend.calls(ApiPaths.shopHealth), 2);
    });
  });

  testWidgets('vừa 360dp, chữ 130%', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await loginAs(
      tester,
      'staff@demo.vn',
      overrides: [
        clockProvider.overrideWithValue(() => _now),
        shopHealthRepositoryProvider.overrideWithValue(
          ShopHealthMockRepository(clock: () => _now),
        ),
      ],
    );
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('menu_shop_health')));
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -3000),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

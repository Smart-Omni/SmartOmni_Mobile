import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smartomni_mobile/app/router/routes.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/voucher_requests/data/voucher_request_repositories.dart';
import 'package:smartomni_mobile/features/voucher_requests/domain/voucher_request.dart';
import 'package:smartomni_mobile/features/voucher_requests/presentation/voucher_request_providers.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

final _now = DateTime(2026, 12, 6, 10);

VoucherRequest _r(
  int id,
  RewardStatus s, {
  Platform? platform,
  String name = 'Hạng Vàng',
  DateTime? at,
}) => VoucherRequest(
  id: id,
  campaignName: name,
  status: s,
  platform: platform,
  customerId: id * 10,
  requestedAt: at,
);

Future<void> _open(
  WidgetTester tester, {
  bool tallView = true,
  List<Override> overrides = const [],
}) async {
  await loginAs(
    tester,
    'staff@demo.vn',
    tallView: tallView,
    overrides: [clockProvider.overrideWithValue(() => _now), ...overrides],
  );
  final ctx = tester.element(find.byType(Navigator).first);
  unawaited(GoRouter.of(ctx).push(Routes.merchantVoucherRequests));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => MockDelay.enabled = false);

  test('trạng thái: SUCCESS/FULFILLED = Đã cấp; sàn chữ thường', () {
    expect(RewardStatus.fromCode('FULFILLED'), RewardStatus.issued);
    expect(RewardStatus.fromCode('success'), RewardStatus.issued);
    expect(RewardStatus.fromCode('PROCESSING').waiting, isTrue);
    expect(RewardStatus.fromCode('X'), RewardStatus.other);
    expect(rewardPlatform('tiktok-shop'), Platform.tiktokShop);
    expect(rewardPlatform('tiktok_shop'), Platform.tiktokShop);
    expect(rewardPlatform('shopee'), Platform.shopee);
    expect(rewardPlatform('lazada'), isNull);
  });

  test('filter: trạng thái, sàn, tìm bỏ dấu, mới trước', () {
    final all = [
      _r(
        1,
        RewardStatus.issued,
        platform: Platform.shopee,
        at: DateTime(2026, 12, 1),
      ),
      _r(
        2,
        RewardStatus.failed,
        platform: Platform.tiktokShop,
        at: DateTime(2026, 12, 3),
      ),
      _r(
        3,
        RewardStatus.issued,
        platform: Platform.tiktokShop,
        name: 'Hạng Bạc',
        at: DateTime(2026, 12, 2),
      ),
    ];
    expect(VoucherRequestRules.filter(all).map((r) => r.id), [2, 3, 1]);
    expect(
      VoucherRequestRules.filter(
        all,
        status: RewardStatus.issued,
      ).map((r) => r.id),
      [3, 1],
    );
    expect(
      VoucherRequestRules.filter(
        all,
        platform: Platform.tiktokShop,
        query: 'hang bac',
      ).map((r) => r.id),
      [3],
    );
    expect(VoucherRequestRules.filter(all, query: '20').map((r) => r.id), [2]);
  });

  test('remote: GET /loyalty/reward-requests', () async {
    final backend = FakeBackend(
      (o) async => (
        200,
        ok([
          {
            'id': 7,
            'campaignName': 'Hạng Vàng – giảm 10%',
            'platform': 'shopee',
            'shopName': 'Shop A',
            'customerId': 12,
            'discountPercent': 10,
            'status': 'ISSUED',
            'code': 'SOVIP',
            'requestedAt': '2026-12-05T03:00:00Z',
          },
        ]),
      ),
    );
    final list = await VoucherRequestRemoteRepository(fakeDio(backend)).list();
    expect(backend.requests.single.path, ApiPaths.loyaltyRewardRequestsAdmin);
    final r = list.single;
    expect(
      [r.platform, r.status, r.code, r.customerId],
      [Platform.shopee, RewardStatus.issued, 'SOVIP', 12],
    );
  });

  testWidgets('M-81 Manager: chỉ số, thẻ, lọc, tìm', (tester) async {
    await _open(tester);
    expect(find.byKey(const Key('vr_mock_banner')), findsOneWidget);
    expect(find.text('Khách #1024 · Giảm 10%'), findsOneWidget);
    expect(find.text('SOVIP'), findsOneWidget);
    expect(find.text('Hết mã trong lô voucher TikTok Shop'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('vr_status_failed')));
    expect(find.byKey(const Key('vr_38')), findsOneWidget);
    expect(find.byKey(const Key('vr_41')), findsNothing);
    await tapVisible(tester, find.byKey(const Key('vr_status_all')));

    await tapVisible(tester, find.byKey(const Key('vr_platform_shopee')));
    expect(find.byKey(const Key('vr_41')), findsOneWidget);
    expect(find.byKey(const Key('vr_40')), findsNothing);
    await tapVisible(tester, find.byKey(const Key('vr_platform_all')));

    await tester.enterText(find.byKey(const Key('vr_search')), 'kim cuong');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('vr_35')), findsOneWidget);
    expect(find.byKey(const Key('vr_41')), findsNothing);
    await tester.enterText(find.byKey(const Key('vr_search')), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Không có yêu cầu phù hợp.'), findsOneWidget);
  });

  testWidgets('M-81 BE thật: rỗng, lỗi → Thử lại', (tester) async {
    var fail = true;
    final backend = FakeBackend((o) async {
      if (fail) return (500, apiError('Lỗi máy chủ'));
      return (200, ok(<Object>[]));
    });
    await _open(
      tester,
      overrides: [
        voucherRequestsUseRemoteProvider.overrideWithValue(true),
        voucherRequestRepositoryProvider.overrideWithValue(
          VoucherRequestRemoteRepository(fakeDio(backend)),
        ),
      ],
    );
    expect(find.byKey(const Key('vr_error')), findsOneWidget);
    expect(find.byKey(const Key('vr_mock_banner')), findsNothing);
    fail = false;
    await tapVisible(tester, find.text('Thử lại'));
    expect(find.byKey(const Key('vr_empty')), findsOneWidget);
  });

  testWidgets('M-81 vừa 360dp, chữ 130%', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, tallView: false);
    expect(tester.takeException(), isNull);
  });
}

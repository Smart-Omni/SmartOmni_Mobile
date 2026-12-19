import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smartomni_mobile/app/router/routes.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/loyalty/domain/loyalty_rules.dart';
import 'package:smartomni_mobile/features/loyalty_members/data/loyalty_member_repositories.dart';
import 'package:smartomni_mobile/features/loyalty_members/presentation/customers_screen.dart';
import 'package:smartomni_mobile/features/loyalty_members/presentation/loyalty_member_providers.dart';
import 'package:smartomni_mobile/features/voucher_requests/domain/voucher_request.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

final _now = DateTime(2026, 12, 19, 10);

Map<String, Object?> _member(int id, {bool consent = true}) => {
  'customerId': id,
  'memberCode': 'SO$id',
  'fullName': 'Khách $id',
  'email': consent ? 'k$id@gmail.com' : 'k***@gmail.com',
  'phone': consent ? '0901234567' : '09******67',
  'emailVerified': true,
  'contactConsent': consent,
  'joinedAt': '2026-10-01T03:00:00Z',
  'totalPoints': 1620,
  'tier': 'Diamond',
  'claimedOrders': 14,
  'totalSpent': 1620000.00,
  'lastClaimedAt': '2026-12-18T03:00:00Z',
};

Future<void> _open(
  WidgetTester tester, {
  String email = 'staff@demo.vn',
  String route = Routes.merchantCustomers,
  List<Override> overrides = const [],
}) async {
  await loginAs(
    tester,
    email,
    tallView: true,
    overrides: [clockProvider.overrideWithValue(() => _now), ...overrides],
  );
  final ctx = tester.element(find.byType(Navigator).first);
  unawaited(GoRouter.of(ctx).push(route));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => MockDelay.enabled = false);

  group('parse', () {
    test('trang đủ trường', () {
      final p = loyaltyMemberPageFromJson({
        'content': [_member(7), _member(8, consent: false)],
        'page': 0,
        'size': 20,
        'totalElements': 41,
        'totalPages': 3,
        'summary': {'members': 120, 'earned': 41, 'consented': 30},
      });
      expect(p.items, hasLength(2));
      expect(p.hasMore, isTrue);
      expect(
        [p.summary.members, p.summary.earned, p.summary.consented],
        [120, 41, 30],
      );
      final m = p.items.first;
      expect(m.memberCode, 'SO7');
      expect(m.tier, LoyaltyTier.diamond);
      expect(m.totalSpent, 1620000);
      expect(m.claimedOrders, 14);
      expect(m.lastClaimedAt, isNotNull);
      // Liên hệ đã che: giữ nguyên chuỗi BE trả.
      expect(p.items.last.email, 'k***@gmail.com');
      expect(p.items.last.contactConsent, isFalse);
    });

    test('thiếu trường không lỗi', () {
      final p = loyaltyMemberPageFromJson({
        'content': [
          {'customerId': 3},
        ],
      });
      final m = p.items.single;
      expect(m.emailVerified, isFalse);
      expect(m.contactConsent, isFalse);
      expect(m.memberCode, isNull);
      expect(m.displayName, '#3');
      expect(m.tier, LoyaltyTier.standard);
      expect(p.summary.members, 0);
      expect(p.hasMore, isFalse);
    });

    test('chi tiết: đơn, chi tiêu theo sàn, voucher', () {
      final d = loyaltyMemberDetailFromJson({
        'customer': _member(7),
        'orders': [
          {
            'orderId': 1,
            'platform': 'shopee',
            'platformOrderId': '241201ABC',
            'amount': 250000,
            'points': 250,
            'claimedAt': '2026-12-01T00:00:00Z',
          },
        ],
        'spendByPlatform': [
          {'platform': 'tiktok_shop', 'orders': 2, 'amount': 300000},
        ],
        'vouchers': [
          {'id': 9, 'campaignName': 'Vàng', 'status': 'ISSUED', 'code': 'X1'},
        ],
      })!;
      expect(d.orders.single.platform, Platform.shopee);
      expect(d.orders.single.points, 250);
      expect(d.spendByPlatform.single.platform, Platform.tiktokShop);
      expect(d.vouchers.single.status, RewardStatus.issued);
      expect(loyaltyMemberDetailFromJson({}), isNull);
    });
  });

  test('Remote gửi q, earned, page, size', () async {
    late Uri uri;
    final backend = FakeBackend((o) async {
      uri = o.uri;
      return (
        200,
        ok({
          'content': <Object>[],
          'page': 1,
          'size': 20,
          'totalElements': 0,
          'totalPages': 0,
        }),
      );
    });
    await LoyaltyMemberRemoteRepository(
      fakeDio(backend),
    ).list(query: ' hieu ', page: 1);
    expect(uri.path, ApiPaths.loyaltyCustomers);
    expect(uri.queryParameters, {
      'q': 'hieu',
      'earned': 'true',
      'page': '1',
      'size': '20',
    });
  });

  testWidgets('M-82 Manager: chỉ số, danh sách, tìm (debounce)', (
    tester,
  ) async {
    await _open(tester);
    expect(find.byKey(const Key('cust_mock_banner')), findsOneWidget);
    expect(find.text('5'), findsOneWidget); // Thành viên
    expect(find.text('4'), findsOneWidget); // Đã tích điểm
    expect(find.text('2'), findsOneWidget); // Đồng ý chia sẻ
    // earned=true: khách chưa tích điểm không có trong danh sách.
    expect(find.byKey(const Key('cust_1024')), findsOneWidget);
    expect(find.byKey(const Key('cust_2001')), findsNothing);
    expect(find.text('Diamond'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('cust_search')), 'khoa');
    await tester.pump(const Duration(milliseconds: 100));
    // Chưa hết debounce: danh sách cũ.
    expect(find.byKey(const Key('cust_1024')), findsOneWidget);
    await tester.pump(CustomersScreen.debounce);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cust_1031')), findsOneWidget);
    expect(find.byKey(const Key('cust_1024')), findsNothing);

    // Email đã che không tìm được.
    await tester.enterText(find.byKey(const Key('cust_search')), 'k***');
    await tester.pump(CustomersScreen.debounce);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cust_empty')), findsOneWidget);
    expect(find.text('Không có khách phù hợp.'), findsOneWidget);
  });

  testWidgets('M-83: chưa đồng ý thì hiện đúng liên hệ đã che + ghi chú', (
    tester,
  ) async {
    await _open(tester, email: 'admin@demo.vn');
    await tapVisible(tester, find.byKey(const Key('cust_1031')));
    expect(find.text('Trần Minh Khoa'), findsWidgets);
    expect(find.text('k***@gmail.com'), findsOneWidget);
    expect(find.text('09******89'), findsOneWidget);
    expect(find.byKey(const Key('cust_no_consent_note')), findsOneWidget);
    expect(find.byKey(const Key('cust_badge_verified')), findsOneWidget);
    expect(find.byKey(const Key('cust_badge_consent')), findsNothing);
    expect(find.byKey(const Key('cust_spend')), findsOneWidget);
    expect(find.byKey(const Key('cust_orders')), findsOneWidget);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tapVisible(tester, find.byKey(const Key('cust_voucher_copy_1031')));
    expect(copied, 'SOVIP1031');
    expect(find.text('Đã sao chép'), findsOneWidget);
  });

  testWidgets('M-83: đã đồng ý thì có huy hiệu, không ghi chú', (tester) async {
    await _open(tester, route: Routes.merchantCustomer(1024));
    expect(find.text('thuha@gmail.com'), findsOneWidget);
    expect(find.byKey(const Key('cust_badge_consent')), findsOneWidget);
    expect(find.byKey(const Key('cust_no_consent_note')), findsNothing);
  });

  testWidgets('M-82 BE thật: cuộn tải trang sau', (tester) async {
    final pages = <String>[];
    final backend = FakeBackend((o) async {
      final page = int.parse(o.uri.queryParameters['page']!);
      pages.add('$page');
      return (
        200,
        ok({
          'content': [for (var i = 0; i < 20; i++) _member(page * 100 + i)],
          'page': page,
          'size': 20,
          'totalElements': 40,
          'totalPages': 2,
          'summary': {'members': 40, 'earned': 40, 'consented': 40},
        }),
      );
    });
    await _open(
      tester,
      overrides: [
        loyaltyMembersUseRemoteProvider.overrideWithValue(true),
        loyaltyMemberRepositoryProvider.overrideWithValue(
          LoyaltyMemberRemoteRepository(fakeDio(backend)),
        ),
      ],
    );
    expect(find.byKey(const Key('cust_mock_banner')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('cust_119')),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(pages, ['0', '1']);
  });

  testWidgets('M-82 vừa 360dp, chữ 130%', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await loginAs(tester, 'staff@demo.vn');
    final ctx = tester.element(find.byType(Navigator).first);
    unawaited(GoRouter.of(ctx).push(Routes.merchantCustomer(1031)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

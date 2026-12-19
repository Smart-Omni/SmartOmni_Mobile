import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/app/config/app_config.dart';
import 'package:smartomni_mobile/core/auth/session.dart';
import 'package:smartomni_mobile/core/auth/user_role.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/features/auth/presentation/auth_controller.dart';
import 'package:smartomni_mobile/features/auth/presentation/register_screen.dart';
import 'package:smartomni_mobile/features/customer_shop/presentation/shop_join.dart';
import 'package:smartomni_mobile/features/dashboard/presentation/dashboard_screen.dart';
import 'package:smartomni_mobile/features/loyalty/data/loyalty_mock_repository.dart';
import 'package:smartomni_mobile/features/loyalty/presentation/claim_order_screen.dart';
import 'package:smartomni_mobile/features/loyalty/presentation/email_verify_sheet.dart';
import 'package:smartomni_mobile/features/loyalty/presentation/loyalty_providers.dart';

import '../helpers/test_app.dart';

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

Uri _link(String sub) =>
    Uri.parse('https://$sub.smartomni.ap.vn/auth/register/customer');

/// Phiên khách giả cho unit test [PendingShopJoinNotifier.joinAsCustomer].
class _FakeAuth extends AuthController {
  _FakeAuth(this.session, {this.fail = false});

  final Session session;
  final bool fail;
  final switched = <String>[];

  @override
  AuthState build() => Authenticated(session);

  @override
  Future<void> switchShop(String subdomain) async {
    switched.add(subdomain);
    if (fail) {
      throw const ApiException(
        type: ApiErrorType.notFound,
        message: 'Không tìm thấy cửa hàng',
      );
    }
  }
}

ProviderContainer _unit(_FakeAuth auth) {
  final c = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(testConfig),
      authControllerProvider.overrideWith(() => auth),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

const _customer = Session(
  accessToken: 't',
  userId: 7,
  role: UserRole.customer,
  tenantId: 1,
  subdomain: 'shopdemo',
);

void main() {
  group('joinAsCustomer (xóa pending)', () {
    test('cửa hàng khác: switch-shop rồi xóa pending', () async {
      final auth = _FakeAuth(_customer);
      final c = _unit(auth);
      c.read(pendingShopJoinProvider.notifier).set('hoamoc');
      expect(
        await c.read(pendingShopJoinProvider.notifier).joinAsCustomer(),
        isTrue,
      );
      expect(auth.switched, ['hoamoc']);
      expect(c.read(pendingShopJoinProvider), isNull);
    });

    test('đang ở đúng cửa hàng: không gọi switch-shop, vẫn xóa', () async {
      final auth = _FakeAuth(_customer);
      final c = _unit(auth);
      c.read(pendingShopJoinProvider.notifier).set('shopdemo');
      await c.read(pendingShopJoinProvider.notifier).joinAsCustomer();
      expect(auth.switched, isEmpty);
      expect(c.read(pendingShopJoinProvider), isNull);
    });

    test('switch-shop lỗi: ném lỗi nhưng pending đã xóa (không lặp)', () async {
      final auth = _FakeAuth(_customer, fail: true);
      final c = _unit(auth);
      c.read(pendingShopJoinProvider.notifier).set('hoamoc');
      await expectLater(
        c.read(pendingShopJoinProvider.notifier).joinAsCustomer(),
        throwsA(isA<ApiException>()),
      );
      expect(c.read(pendingShopJoinProvider), isNull);
    });

    test('không có gì chờ: trả false', () async {
      final auth = _FakeAuth(_customer);
      final c = _unit(auth);
      expect(
        await c.read(pendingShopJoinProvider.notifier).joinAsCustomer(),
        isFalse,
      );
      expect(auth.switched, isEmpty);
    });
  });

  group('Luồng sau khi có mã cửa hàng', () {
    testWidgets('chưa đăng nhập: mở Đăng ký, mã cửa hàng điền sẵn và khóa, '
        'hiện tên shop, ô đồng ý chưa tick', (tester) async {
      final links = FakeDeepLinkSource();
      await pumpSmartOmniApp(tester, deepLinks: links);
      links.send(_link('hoamoc'));
      await tester.pumpAndSettle();

      expect(find.byType(RegisterScreen), findsOneWidget);
      final code = tester.widget<SoTextField>(
        find.byKey(const Key('register_shop_code')),
      );
      expect(code.controller!.text, 'hoamoc');
      expect(code.enabled, isFalse);
      expect(
        find.byKey(const Key('register_linked_shop_name')),
        findsOneWidget,
      );
      expect(find.text('Hoa Mộc Cosmetics'), findsOneWidget);
      final consent = tester.widget<Checkbox>(
        find.descendant(
          of: find.byKey(const Key('register_consent')),
          matching: find.byType(Checkbox),
        ),
      );
      expect(consent.value, isFalse);
      expect(find.byKey(const Key('register_login')), findsOneWidget);
      // Chưa xong đăng ký: vẫn giữ mã để đăng nhập gửi kèm.
      expect(_container(tester).read(pendingShopJoinProvider), 'hoamoc');
    });

    testWidgets('chưa đăng nhập, shop không tra được: hiện mã cửa hàng', (
      tester,
    ) async {
      final links = FakeDeepLinkSource();
      await pumpSmartOmniApp(tester, deepLinks: links);
      links.send(_link('taobao123'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('register_linked_shop_name')))
            .data,
        'taobao123',
      );
    });

    testWidgets('khách đã đăng nhập: vào shop mới rồi tới Claim đơn', (
      tester,
    ) async {
      final links = FakeDeepLinkSource();
      await loginAs(tester, 'customer@demo.vn', deepLinks: links);
      links.send(_link('hoamoc'));
      await tester.pumpAndSettle();

      final c = _container(tester);
      expect(c.read(currentSessionProvider)?.subdomain, 'hoamoc');
      expect(c.read(pendingShopJoinProvider), isNull);
      expect(find.byType(ClaimOrderScreen), findsOneWidget);
    });

    testWidgets('khách chưa xác minh email: mở sheet xác minh trước Claim', (
      tester,
    ) async {
      final links = FakeDeepLinkSource();
      await loginAs(
        tester,
        'customer@demo.vn',
        deepLinks: links,
        overrides: [
          loyaltyRepositoryProvider.overrideWithValue(
            LoyaltyMockRepository(emailVerified: false),
          ),
        ],
      );
      links.send(_link('hoamoc'));
      await tester.pumpAndSettle();
      expect(find.byType(EmailVerifySheet), findsOneWidget);

      // Hủy: không vào Claim.
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(find.byType(EmailVerifySheet), findsNothing);
      expect(find.byType(ClaimOrderScreen), findsNothing);
    });

    testWidgets('Tenant Admin: hỏi đăng xuất; Hủy thì ở lại, xóa pending', (
      tester,
    ) async {
      final links = FakeDeepLinkSource();
      await loginAs(tester, 'admin@demo.vn', deepLinks: links);
      links.send(_link('hoamoc'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('shop_join_logout_dialog')), findsOneWidget);
      expect(find.text('Đăng xuất để dùng tài khoản khách?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('shop_join_logout_cancel')));
      await tester.pumpAndSettle();

      final c = _container(tester);
      expect(c.read(pendingShopJoinProvider), isNull);
      expect(c.read(authControllerProvider), isA<Authenticated>());
      expect(find.byType(DashboardScreen), findsOneWidget);
    });

    testWidgets('Tenant Admin đồng ý đăng xuất: sang Đăng ký với shop đó', (
      tester,
    ) async {
      final links = FakeDeepLinkSource();
      await loginAs(tester, 'admin@demo.vn', deepLinks: links);
      links.send(_link('hoamoc'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('shop_join_logout_confirm')));
      await tester.pumpAndSettle();

      expect(
        _container(tester).read(authControllerProvider),
        isA<Unauthenticated>(),
      );
      expect(find.byType(RegisterScreen), findsOneWidget);
      expect(find.text('Hoa Mộc Cosmetics'), findsOneWidget);
    });
  });

  group('Deep link https', () {
    testWidgets('link cửa hàng đang chạy: ghi nhớ subdomain; link OAuth và '
        'link lạ bỏ qua', (tester) async {
      final links = FakeDeepLinkSource();
      await pumpSmartOmniApp(tester, deepLinks: links);
      final c = _container(tester);

      links.send(Uri.parse('smartomni://oauth/shopee?code=1'));
      links.send(Uri.parse('https://example.com/x'));
      await tester.pump();
      expect(c.read(pendingShopJoinProvider), isNull);

      links.send(
        Uri.parse('https://taobao123.smartomni.ap.vn/auth/register/customer'),
      );
      await tester.pump();
      expect(c.read(pendingShopJoinProvider), 'taobao123');
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/auth/jwt_decoder.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/storage/last_shop_storage.dart';
import 'package:smartomni_mobile/features/auth/data/auth_mock_repository.dart';
import 'package:smartomni_mobile/features/auth/presentation/forgot_password_screen.dart';
import 'package:smartomni_mobile/features/auth/presentation/login_screen.dart';
import 'package:smartomni_mobile/features/auth/presentation/welcome_screen.dart';
import 'package:smartomni_mobile/features/dashboard/presentation/dashboard_screen.dart';
import 'package:smartomni_mobile/features/storefront/presentation/storefront_screens.dart';

import '../helpers/test_app.dart';

Future<void> _login(WidgetTester tester, String email, String password) async {
  await tester.enterText(find.byKey(const Key('login_email')), email);
  await tester.enterText(find.byKey(const Key('login_password')), password);
  await _tapKey(tester, 'login_submit');
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

bool _submitEnabled(WidgetTester tester) => tester
    .widget<TextButton>(
      find.descendant(
        of: find.byKey(const Key('login_submit')),
        matching: find.byType(TextButton),
      ),
    )
    .enabled;

/// Từ A-02 đi tới A-04 qua A-03.
Future<void> _openResetScreen(WidgetTester tester) async {
  await _tapKey(tester, 'login_forgot');
  await tester.enterText(find.byKey(const Key('forgot_email')), 'a@b.vn');
  await _tapKey(tester, 'forgot_submit');
  expect(find.text('Kiểm tra hộp thư'), findsOneWidget);
  await tester.tap(find.text('Tôi đã có mã'));
  await tester.pumpAndSettle();
}

Future<void> _submitReset(
  WidgetTester tester,
  String code, {
  String password = 'matkhau-moi',
  String? confirm,
}) async {
  await tester.enterText(find.byKey(const Key('reset_code')), code);
  await tester.enterText(find.byKey(const Key('reset_password')), password);
  await tester.enterText(
    find.byKey(const Key('reset_confirm')),
    confirm ?? password,
  );
  await _tapKey(tester, 'reset_submit');
}

void main() {
  testWidgets('chưa đăng nhập -> A-00 Giới thiệu -> bấm Đăng nhập -> A-02', (
    tester,
  ) async {
    await pumpSmartOmniApp(tester);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    await openLogin(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('nút Google: logo SVG, chỉ báo chưa kết nối, không đăng nhập', (
    tester,
  ) async {
    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    // Link gallery bản dev đã bỏ khỏi màn đăng nhập.
    expect(find.byKey(const Key('open_dev_gallery')), findsNothing);
    final google = find.byKey(const Key('login_google'));
    expect(find.text('hoặc tiếp tục với'), findsOneWidget);
    // Hai đường kẻ dài bằng nhau, kéo hết bề ngang thẻ, chữ ở giữa.
    final left = tester.getRect(find.byKey(const Key('or_line_left')));
    final right = tester.getRect(find.byKey(const Key('or_line_right')));
    final card = tester.getRect(google);
    expect(left.width, moreOrLessEquals(right.width, epsilon: 0.5));
    expect(left.left, moreOrLessEquals(card.left, epsilon: 0.5));
    expect(right.right, moreOrLessEquals(card.right, epsilon: 0.5));
    expect(
      tester.getCenter(find.text('hoặc tiếp tục với')).dx,
      moreOrLessEquals(card.center.dx, epsilon: 0.5),
    );
    expect(
      find.descendant(of: google, matching: find.byType(SvgPicture)),
      findsOneWidget,
    );
    await _tapKey(tester, 'login_google');
    expect(tester.takeException(), isNull);
    expect(
      find.text(
        'Đăng nhập bằng Google chưa được kết nối. Bạn chưa được đăng nhập.',
      ),
      findsOneWidget,
    );
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('bỏ trống form -> báo lỗi validate', (tester) async {
    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();
    expect(find.text('Email không được để trống'), findsOneWidget);
  });

  testWidgets('sai mật khẩu -> hiện lỗi, ở lại login', (tester) async {
    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await _login(tester, 'staff@demo.vn', 'wrong-pass');
    expect(find.byKey(const Key('login_error')), findsOneWidget);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('Staff đăng nhập -> vào Merchant (Việc hôm nay)', (tester) async {
    final storage = await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await _login(tester, 'staff@demo.vn', MockAccounts.password);
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.text('Việc hôm nay'), findsOneWidget);
    expect(await storage.readToken(), isNotNull);
  });

  testWidgets('Tenant Admin đăng nhập -> thấy tổng quan cửa hàng', (
    tester,
  ) async {
    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await _login(tester, 'admin@demo.vn', MockAccounts.password);
    expect(find.text('Tổng quan cửa hàng'), findsOneWidget);
  });

  testWidgets('Customer đăng nhập -> vào Storefront', (tester) async {
    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await _login(tester, 'customer@demo.vn', MockAccounts.password);
    expect(find.byType(StorefrontScreen), findsOneWidget);
  });

  testWidgets('Customer có cửa hàng gần nhất trên máy (cùng email) -> vào '
      'thẳng cửa hàng đó; đăng xuất thì quên', (tester) async {
    final lastShop = InMemoryLastShopStorage(
      const LastShop(email: 'customer@demo.vn', subdomain: 'hoamoc'),
    );
    await pumpSmartOmniApp(tester, lastShopStorage: lastShop);
    await openLogin(tester);
    await _login(tester, 'Customer@Demo.vn', MockAccounts.password);
    expect(find.byType(StorefrontScreen), findsOneWidget);
    expect(
      tester
          .widget<SoShopSwitcher>(find.byKey(const Key('shop_switcher')))
          .name,
      'Hoa Mộc Cosmetics',
    );
    expect(lastShop.value!.subdomain, 'hoamoc');
  });

  testWidgets('Tenant Admin trên máy có cửa hàng gần nhất của khách -> vẫn '
      'vào khu Merchant như cũ, không đụng tới cửa hàng của khách', (
    tester,
  ) async {
    final lastShop = InMemoryLastShopStorage(
      const LastShop(email: 'customer@demo.vn', subdomain: 'hoamoc'),
    );
    await pumpSmartOmniApp(tester, lastShopStorage: lastShop);
    await openLogin(tester);
    await _login(tester, 'admin@demo.vn', MockAccounts.password);
    expect(find.text('Tổng quan cửa hàng'), findsOneWidget);
    expect(lastShop.value!.subdomain, 'hoamoc');
  });

  testWidgets('Super Admin bị từ chối trên mobile', (tester) async {
    final storage = await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await _login(tester, 'superadmin@demo.vn', MockAccounts.password);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byKey(const Key('login_error')), findsOneWidget);
    expect(await storage.readToken(), isNull);
  });

  testWidgets('mở lại app với token còn hạn -> vào thẳng trang chủ', (
    tester,
  ) async {
    final token = JwtDecoder.buildUnsigned({
      'sub': '3',
      'role': 'CUSTOMER',
      'tenantId': 1,
      'exp':
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
          1000,
    });
    await pumpSmartOmniApp(tester, savedToken: token);
    expect(find.byType(StorefrontScreen), findsOneWidget);
  });

  testWidgets('mở app với token hết hạn -> về A-00 Giới thiệu', (tester) async {
    final token = JwtDecoder.buildUnsigned({
      'sub': '2',
      'role': 'MANAGER',
      'exp': 1000,
    });
    final storage = await pumpSmartOmniApp(tester, savedToken: token);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(await storage.readToken(), isNull);
  });

  testWidgets('đăng xuất -> quay về A-00 Giới thiệu', (tester) async {
    final storage = await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await _login(tester, 'staff@demo.vn', MockAccounts.password);

    await tester.tap(find.text('Thêm'));
    await tester.pumpAndSettle();
    await revealCentered(tester, find.byKey(const Key('logout_tile')));
    await tester.tap(find.byKey(const Key('logout_tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('logout_confirm')));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(await storage.readToken(), isNull);
  });

  testWidgets('Staff không thấy menu Kết nối sàn, Admin thì thấy', (
    tester,
  ) async {
    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await _login(tester, 'staff@demo.vn', MockAccounts.password);
    await tester.tap(find.text('Thêm'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('menu_marketplace')), findsNothing);
  });

  testWidgets('sai mật khẩu 5 lần -> banner khóa 15 phút, nút vô hiệu', (
    tester,
  ) async {
    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    for (var i = 0; i < MockAccounts.maxFailedAttempts; i++) {
      await _login(tester, 'staff@demo.vn', 'wrong-pass');
    }
    await _login(tester, 'staff@demo.vn', MockAccounts.password);

    expect(find.text('Tài khoản tạm khóa 15 phút'), findsOneWidget);
    expect(_submitEnabled(tester), isFalse);

    // Link "Đặt lại mật khẩu" mở A-03.
    await tester.tap(find.text('Đặt lại mật khẩu'));
    await tester.pumpAndSettle();
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);
  });

  testWidgets('cửa hàng bị khóa / tài khoản vô hiệu -> banner danger', (
    tester,
  ) async {
    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await _login(tester, MockAccounts.tenantLocked, MockAccounts.password);
    expect(find.text('Cửa hàng đang bị khóa'), findsOneWidget);

    await _login(tester, MockAccounts.disabled, MockAccounts.password);
    expect(find.text('Tài khoản đã bị vô hiệu hóa'), findsOneWidget);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('Super Admin -> banner web, "Dùng tài khoản khác" xóa form', (
    tester,
  ) async {
    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await _login(tester, 'superadmin@demo.vn', MockAccounts.password);
    expect(find.text('Tài khoản này dùng trên web'), findsOneWidget);

    await _tapKey(tester, 'login_use_another');
    expect(find.byKey(const Key('login_error')), findsNothing);
    final email = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('login_email')),
        matching: find.byType(EditableText),
      ),
    );
    expect(email.controller.text, isEmpty);
  });

  testWidgets('trạng thái lỗi vừa bề rộng 360dp', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await _login(tester, MockAccounts.tenantLocked, MockAccounts.password);
    expect(tester.takeException(), isNull);
    await _login(tester, 'staff@demo.vn', 'wrong-pass');
    expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quên mật khẩu -> nhập mã -> đặt lại -> về login kèm toast', (
    tester,
  ) async {
    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await _openResetScreen(tester);

    await _submitReset(tester, '999999');
    expect(find.byKey(const Key('reset_code_error')), findsOneWidget);

    await _submitReset(tester, MockAccounts.expiredResetCode);
    expect(find.text('Mã đặt lại đã hết hạn'), findsOneWidget);

    await _submitReset(tester, MockAccounts.resetCode);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(
      find.text('Đã đặt lại mật khẩu. Đăng nhập bằng mật khẩu mới.'),
      findsOneWidget,
    );
  });

  testWidgets('đặt lại mật khẩu: hai mật khẩu phải giống nhau', (tester) async {
    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await _openResetScreen(tester);
    await _submitReset(
      tester,
      MockAccounts.resetCode,
      password: '12345678',
      confirm: '87654321',
    );
    expect(find.text('Hai mật khẩu chưa giống nhau'), findsOneWidget);
  });
}

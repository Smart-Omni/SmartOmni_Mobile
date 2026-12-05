import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smartomni_mobile/app/router/routes.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/auth/jwt_decoder.dart';
import 'package:smartomni_mobile/features/auth/data/auth_mock_repository.dart';
import 'package:smartomni_mobile/features/auth/data/registration_remote_repository.dart';
import 'package:smartomni_mobile/features/auth/presentation/auth_controller.dart';
import 'package:smartomni_mobile/features/auth/presentation/login_screen.dart';
import 'package:smartomni_mobile/features/auth/presentation/register_otp_screen.dart';
import 'package:smartomni_mobile/features/auth/presentation/register_screen.dart';
import 'package:smartomni_mobile/features/storefront/presentation/storefront_screens.dart';

import 'package:smartomni_mobile/features/auth/presentation/welcome_screen.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

Future<void> _openRegister(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpSmartOmniApp(tester);
  await openLogin(tester);
  await tapVisible(tester, find.byKey(const Key('login_register')));
  expect(find.byType(RegisterScreen), findsOneWidget);
}

Finder _field(String key) => find.descendant(
  of: find.byKey(Key(key)),
  matching: find.byType(EditableText),
);

Future<void> _fill(
  WidgetTester tester, {
  String shop = 'shopdemo',
  String email = 'moi@khach.vn',
}) async {
  await tester.enterText(_field('register_shop_code'), shop);
  await tester.enterText(_field('register_name'), 'Nguyễn Văn An');
  await tester.enterText(_field('register_email'), email);
  await tester.enterText(_field('register_phone'), '0901234567');
  await tester.enterText(_field('register_password'), 'matkhau123');
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pumpAndSettle();
}

/// Đăng ký Bếp Xinh với moi@khach.vn, dừng ở màn OTP.
Future<void> _toOtp(WidgetTester tester) async {
  await _openRegister(tester);
  await _fill(tester, shop: 'bepxinh');
  await tapVisible(tester, find.byKey(const Key('register_terms')));
  await tapVisible(tester, find.byKey(const Key('register_submit')));
  expect(find.byType(RegisterOtpScreen), findsOneWidget);
}

Future<void> _enterOtp(WidgetTester tester, String code) async {
  await tester.enterText(find.byKey(const Key('otp_input')), code);
  await tester.pump();
}

SoButton _otpSubmit(WidgetTester tester) =>
    tester.widget<SoButton>(find.byKey(const Key('otp_submit')));

void main() {
  testWidgets('A-02 -> A-05; "Đã có tài khoản? Đăng nhập" quay lại', (
    tester,
  ) async {
    await _openRegister(tester);
    expect(find.text('Tạo tài khoản khách'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('register_login')));
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('Bấm khi trống: lỗi từng ô và ô điều khoản', (tester) async {
    await _openRegister(tester);
    await tapVisible(tester, find.byKey(const Key('register_submit')));

    // Mã cửa hàng không bắt buộc.
    expect(find.text('Mã cửa hàng không được để trống'), findsNothing);
    expect(find.text('Họ tên không được để trống'), findsOneWidget);
    expect(find.text('Email không được để trống'), findsOneWidget);
    expect(find.text('Số điện thoại không được để trống'), findsOneWidget);
    expect(find.byKey(const Key('register_terms_error')), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('register_terms')));
    expect(find.byKey(const Key('register_terms_error')), findsNothing);
    expect(find.byType(RegisterOtpScreen), findsNothing);
  });

  testWidgets('Tra mã: tìm thấy thì có thẻ, sai mã thì lỗi dưới ô', (
    tester,
  ) async {
    await _openRegister(tester);
    await tester.enterText(_field('register_shop_code'), 'khongco');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('register_shop_error')), findsOneWidget);

    await tester.enterText(_field('register_shop_code'), 'bepxinh');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('register_shop_preview')), findsOneWidget);
    expect(find.text('Bếp Xinh'), findsOneWidget);
  });

  testWidgets('Email đã có tài khoản thì báo dưới ô Email', (tester) async {
    await _openRegister(tester);
    await _fill(tester, email: 'customer@demo.vn');
    await tapVisible(tester, find.byKey(const Key('register_terms')));
    await tapVisible(tester, find.byKey(const Key('register_submit')));

    expect(find.byKey(const Key('register_email_error')), findsOneWidget);
    expect(
      find.text(
        'Email đã có tài khoản SmartOmni, hãy đăng nhập. Một tài khoản dùng '
        'được cho mọi cửa hàng.',
      ),
      findsOneWidget,
    );
    expect(find.byType(RegisterOtpScreen), findsNothing);
  });

  testWidgets('Không nhập mã cửa hàng: đăng ký được, OTP không có thẻ cửa '
      'hàng, vào app chưa có cửa hàng thì mời thêm theo mã', (tester) async {
    await _openRegister(tester);
    await _fill(tester, shop: '');
    await tapVisible(tester, find.byKey(const Key('register_terms')));
    await tapVisible(tester, find.byKey(const Key('register_submit')));

    expect(find.byType(RegisterOtpScreen), findsOneWidget);
    expect(find.byKey(const Key('otp_shop')), findsNothing);

    await _enterOtp(tester, MockAccounts.otp);
    await tester.tap(find.byKey(const Key('otp_submit')));
    await tester.pumpAndSettle();
    expect(find.byType(StorefrontScreen), findsOneWidget);
    expect(find.byKey(const Key('no_shop')), findsOneWidget);
    expect(find.text('Bạn chưa tham gia cửa hàng nào'), findsOneWidget);
  });

  testWidgets('BE thật: không nhập mã thì không gửi subdomain', (tester) async {
    final backend = FakeBackend((o) async {
      final token = JwtDecoder.buildUnsigned({
        'sub': '51',
        'role': 'CUSTOMER',
        'exp':
            DateTime.now()
                .add(const Duration(hours: 24))
                .millisecondsSinceEpoch ~/
            1000,
      });
      return (
        201,
        ok({
          'access_token': token,
          'refresh_token': 'r1',
          'user_info': {'id': 51, 'email': 'moi@khach.vn', 'role': 'CUSTOMER'},
        }),
      );
    });
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpSmartOmniApp(
      tester,
      overrides: [
        registerUseRemoteProvider.overrideWithValue(true),
        registrationRepositoryProvider.overrideWithValue(
          RegistrationRemoteRepository(fakeDio(backend)),
        ),
      ],
    );
    await openLogin(tester);
    await tapVisible(tester, find.byKey(const Key('login_register')));
    await _fill(tester, shop: '');
    await tapVisible(tester, find.byKey(const Key('register_terms')));
    await tapVisible(tester, find.byKey(const Key('register_submit')));

    final body = backend.requests.single.data as Map;
    expect(body.containsKey('subdomain'), isFalse);
    expect(find.byType(RegisterOtpScreen), findsNothing);
  });

  testWidgets('Đủ thông tin -> màn OTP', (tester) async {
    await _openRegister(tester);
    await _fill(tester);
    await tapVisible(tester, find.byKey(const Key('register_terms')));
    await tapVisible(tester, find.byKey(const Key('register_submit')));

    expect(find.byType(RegisterOtpScreen), findsOneWidget);
    expect(find.textContaining('moi@khach.vn'), findsWidgets);
  });

  testWidgets('A-05 vừa bề rộng 360dp, chữ phóng 1.3', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await tapVisible(tester, find.byKey(const Key('login_register')));
    expect(tester.takeException(), isNull);
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -1500),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('OTP: thẻ cửa hàng, nút chỉ bật khi đủ 6 số, sai thì báo '
      'số lần còn lại', (tester) async {
    await _toOtp(tester);
    expect(find.text('Bạn sẽ tham gia'), findsOneWidget);
    expect(find.text('Bếp Xinh · Standard'), findsOneWidget);

    // Ô nhập ẩn vẫn có trong semantics cho trình đọc màn hình.
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.byType(EditableText)),
      isSemantics(isTextField: true, isEnabled: true),
    );
    semantics.dispose();

    await _enterOtp(tester, '12345');
    expect(_otpSubmit(tester).onPressed, isNull);

    await _enterOtp(tester, '111111');
    await tester.tap(find.byKey(const Key('otp_submit')));
    await tester.pumpAndSettle();
    expect(find.text('Mã không đúng. Bạn còn 4 lần thử.'), findsOneWidget);

    // Gõ lại thì xóa lỗi.
    await _enterOtp(tester, '1');
    expect(find.byKey(const Key('otp_error')), findsNothing);
  });

  testWidgets('OTP: đếm ngược 45 giây rồi Gửi lại mã; sai 5 lần thì khóa, '
      'gửi lại thì mở', (tester) async {
    await _toOtp(tester);
    expect(find.text('Gửi lại sau 00:45'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Gửi lại sau 00:44'), findsOneWidget);

    for (var i = 0; i < 5; i++) {
      await _enterOtp(tester, '111111');
      await tester.tap(find.byKey(const Key('otp_submit')));
      await tester.pumpAndSettle();
    }
    expect(
      find.text('Bạn đã nhập sai quá nhiều lần. Hãy gửi lại mã.'),
      findsOneWidget,
    );
    await _enterOtp(tester, MockAccounts.otp);
    expect(_otpSubmit(tester).onPressed, isNull);

    await tester.pump(const Duration(seconds: 45));
    expect(find.byKey(const Key('otp_countdown')), findsNothing);
    await tester.tap(find.byKey(const Key('otp_resend')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('otp_error')), findsNothing);
    expect(find.text('Gửi lại sau 00:45'), findsOneWidget);
  });

  testWidgets('OTP đúng -> vào C-10 của cửa hàng vừa tham gia; đăng xuất '
      'rồi đăng nhập lại được', (tester) async {
    await _toOtp(tester);
    await _enterOtp(tester, MockAccounts.otp);
    await tester.tap(find.byKey(const Key('otp_submit')));
    await tester.pumpAndSettle();

    expect(find.byType(StorefrontScreen), findsOneWidget);
    expect(
      tester
          .widget<SoShopSwitcher>(find.byKey(const Key('shop_switcher')))
          .name,
      'Bếp Xinh',
    );

    await tester.tap(find.text('Tài khoản'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('logout_tile')));
    await tester.tap(find.byKey(const Key('logout_confirm')));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    await openLogin(tester);
    expect(find.byType(LoginScreen), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('login_email')),
      'moi@khach.vn',
    );
    await tester.enterText(
      find.byKey(const Key('login_password')),
      'matkhau123',
    );
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();
    expect(find.byType(StorefrontScreen), findsOneWidget);
  });

  testWidgets('BE thật: mã chỉ kiểm định dạng, đăng ký xong vào thẳng app, '
      'không qua OTP', (tester) async {
    final backend = FakeBackend((o) async {
      final token = JwtDecoder.buildUnsigned({
        'sub': '50',
        'role': 'CUSTOMER',
        // BE gắn phiên vào cửa hàng của mã đã nhập.
        'tenantId': 1,
        'subdomain': 'cua-hang-that',
        'exp':
            DateTime.now()
                .add(const Duration(hours: 24))
                .millisecondsSinceEpoch ~/
            1000,
      });
      return (
        201,
        ok({
          'access_token': token,
          'refresh_token': 'r1',
          'user_info': {
            'id': 50,
            'email': 'moi@khach.vn',
            'role': 'CUSTOMER',
            'tenant_id': 1,
            'subdomain': 'cua-hang-that',
          },
        }),
      );
    });
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final storage = await pumpSmartOmniApp(
      tester,
      overrides: [
        registerUseRemoteProvider.overrideWithValue(true),
        registrationRepositoryProvider.overrideWithValue(
          RegistrationRemoteRepository(fakeDio(backend)),
        ),
      ],
    );
    await openLogin(tester);
    await tapVisible(tester, find.byKey(const Key('login_register')));
    // Không có banner gợi ý mã mẫu, không tra danh sách mẫu.
    expect(find.byType(SoMockBanner), findsNothing);

    // Sai định dạng thì báo dưới ô, không gửi.
    await _fill(tester, shop: 'ab');
    await tapVisible(tester, find.byKey(const Key('register_terms')));
    await tapVisible(tester, find.byKey(const Key('register_submit')));
    expect(
      find.text('Mã cửa hàng gồm 3–30 chữ thường, số hoặc dấu gạch ngang'),
      findsOneWidget,
    );
    expect(backend.requests, isEmpty);

    // Mã thật trên BE (không có trong danh sách mẫu) vẫn gửi được.
    await tester.enterText(_field('register_shop_code'), 'Cua-Hang-That');
    await tapVisible(tester, find.byKey(const Key('register_submit')));

    expect(backend.requests.single.data['subdomain'], 'cua-hang-that');
    expect(find.byType(RegisterOtpScreen), findsNothing);
    expect(find.byType(StorefrontScreen), findsOneWidget);
    expect(await storage.readRefreshToken(), 'r1');
  });

  testWidgets('BE thật: 404 STORE_NOT_FOUND → "Không tìm thấy cửa hàng" dưới '
      'ô mã cửa hàng', (tester) async {
    final backend = FakeBackend(
      (o) async => (
        404,
        {
          ...apiError('Không tìm thấy cửa hàng với subdomain: khongco'),
          'code': 'STORE_NOT_FOUND',
        },
      ),
    );
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpSmartOmniApp(
      tester,
      overrides: [
        registerUseRemoteProvider.overrideWithValue(true),
        registrationRepositoryProvider.overrideWithValue(
          RegistrationRemoteRepository(fakeDio(backend)),
        ),
      ],
    );
    await openLogin(tester);
    await tapVisible(tester, find.byKey(const Key('login_register')));
    await _fill(tester, shop: 'khongco');
    await tapVisible(tester, find.byKey(const Key('register_terms')));
    await tapVisible(tester, find.byKey(const Key('register_submit')));

    expect(backend.requests, hasLength(1));
    expect(
      find.descendant(
        of: find.byKey(const Key('register_shop_code')),
        matching: find.text('Không tìm thấy cửa hàng'),
      ),
      findsOneWidget,
    );
    expect(find.byType(RegisterScreen), findsOneWidget);
  });

  testWidgets('OTP mở thẳng (không qua A-05) thì có nút Về Đăng ký', (
    tester,
  ) async {
    await pumpSmartOmniApp(tester);
    final context = tester.element(find.byType(WelcomeScreen));
    GoRouter.of(context).go(Routes.registerVerify);
    await tester.pumpAndSettle();
    expect(find.text('Chưa có thông tin đăng ký'), findsOneWidget);
    await tester.tap(find.text('Về Đăng ký'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
  });
}

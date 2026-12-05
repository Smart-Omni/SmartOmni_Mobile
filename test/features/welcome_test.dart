import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/features/auth/presentation/login_screen.dart';
import 'package:smartomni_mobile/features/auth/presentation/register_screen.dart';
import 'package:smartomni_mobile/features/auth/presentation/welcome_screen.dart';
import 'package:smartomni_mobile/features/marketplace/presentation/marketplace_oauth.dart';
import 'package:smartomni_mobile/l10n/l10n.dart';

import '../helpers/test_app.dart';

Future<List<Uri>> _pumpWelcome(WidgetTester tester) async {
  final opened = <Uri>[];
  await pumpSmartOmniApp(
    tester,
    overrides: [
      urlOpenerProvider.overrideWithValue((url) async {
        opened.add(url);
        return true;
      }),
    ],
  );
  return opened;
}

final _scrollable = find.descendant(
  of: find.byKey(const Key('welcome_scroll')),
  matching: find.byType(Scrollable),
);

void main() {
  tearDown(() => AppLocale.current = const Locale('vi'));

  testWidgets('A-00 hiện đủ các phần như trang chủ web', (tester) async {
    // Khung cao để ListView dựng hết các phần.
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pumpWelcome(tester);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byKey(const Key('welcome_login')), findsOneWidget);

    for (final text in [
      'BÁN HÀNG ĐA KÊNH, RÕ RÀNG HƠN',
      'Một không gian làm việc cho mọi kênh bán hàng.',
      'Bạn muốn mua sắm?',
      'TÍNH NĂNG CỐT LÕI',
      'Mọi công cụ thiết yếu, tại một nơi.',
      'Danh mục & SKU',
      'Đơn hàng',
      'Tồn kho',
      'Quản lý & Phân quyền',
      'CÁCH HOẠT ĐỘNG',
      'Từ lần kết nối đầu tiên đến ngày làm việc nhẹ nhàng hơn.',
      'Tạo không gian làm việc và chọn gói dịch vụ',
      'Kết nối và xác nhận gian hàng sàn TMĐT',
      'Hoàn tất đồng bộ sản phẩm ban đầu',
      'Vào bảng điều khiển',
      'Mời đội ngũ của bạn',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.bySemanticsLabel('Shopee'), findsOneWidget);
    expect(find.bySemanticsLabel('TikTok Shop'), findsOneWidget);
    expect(find.byKey(const Key('welcome_language')), findsOneWidget);
    expect(find.byKey(const Key('welcome_login_bottom')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bấm Đăng nhập -> /login', (tester) async {
    await _pumpWelcome(tester);
    await tapVisible(tester, find.byKey(const Key('welcome_login_hero')));
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('bấm Đăng ký khách hàng -> /register', (tester) async {
    await _pumpWelcome(tester);
    await tapVisible(tester, find.byKey(const Key('welcome_register')));
    expect(find.byType(RegisterScreen), findsOneWidget);
  });

  testWidgets('Dùng thử miễn phí mở trang đăng ký web ở trình duyệt', (
    tester,
  ) async {
    final opened = await _pumpWelcome(tester);
    await tapVisible(tester, find.byKey(const Key('welcome_free_trial')));
    expect(opened, [Uri.parse('https://smartomni.ap.vn/auth/register')]);
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  testWidgets('nút VI/EN đổi ngôn ngữ ngay', (tester) async {
    await _pumpWelcome(tester);
    await revealCentered(tester, find.byKey(const Key('welcome_language')));
    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('HOW IT WORKS'),
      -200,
      scrollable: _scrollable,
    );
    expect(find.text('HOW IT WORKS'), findsOneWidget);
  });

  testWidgets('A-00 vừa bề rộng 360dp, chữ phóng 1.3', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpWelcome(tester);
    expect(tester.takeException(), isNull);
    await tester.drag(_scrollable, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

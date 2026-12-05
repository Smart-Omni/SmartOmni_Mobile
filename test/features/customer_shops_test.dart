import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/features/auth/data/auth_mock_repository.dart';
import 'package:smartomni_mobile/features/customer_shop/domain/customer_shop.dart';
import 'package:smartomni_mobile/features/customer_shop/presentation/customer_shop_providers.dart';
import 'package:smartomni_mobile/features/customer_shop/presentation/customer_shops_screen.dart';

import 'package:smartomni_mobile/features/auth/presentation/welcome_screen.dart';

import '../helpers/test_app.dart';

Future<void> _openShops(
  WidgetTester tester, {
  List<Override> overrides = const [],
}) async {
  await loginAs(
    tester,
    'customer@demo.vn',
    tallView: true,
    overrides: overrides,
  );
  await tester.tap(find.byKey(const Key('shop_switcher')));
  await tester.pumpAndSettle();
  expect(find.byType(CustomerShopsScreen), findsOneWidget);
}

String _switcherName(WidgetTester tester) =>
    tester.widget<SoShopSwitcher>(find.byKey(const Key('shop_switcher'))).name;

Future<void> _typeCode(WidgetTester tester, String code) async {
  await tester.enterText(
    find.descendant(
      of: find.byKey(const Key('add_shop_code')),
      matching: find.byType(EditableText),
    ),
    code,
  );
  // Tự tra sau khi ngừng gõ 0,5 giây.
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('C-00: 2 cửa hàng, cửa hàng đang xem có nhãn; chọn thì đổi', (
    tester,
  ) async {
    await _openShops(tester);

    expect(find.text('Cửa hàng của bạn'), findsOneWidget);
    expect(find.byType(SoMockBanner), findsOneWidget);
    expect(find.byKey(const Key('shop_1')), findsOneWidget);
    expect(find.byKey(const Key('shop_2')), findsOneWidget);
    expect(find.text('620 điểm'), findsOneWidget);
    expect(find.text('Gold'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('shop_1')),
        matching: find.byKey(const Key('shop_current')),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('shop_2')));
    await tester.pumpAndSettle();

    expect(find.byType(CustomerShopsScreen), findsNothing);
    expect(_switcherName(tester), 'Hoa Mộc Cosmetics');
    expect(find.text('Son kem lì Hoa Mộc'), findsOneWidget);
  });

  testWidgets('Thêm cửa hàng: mã sai báo lỗi; mã đúng thì '
      'tham gia và về C-10', (tester) async {
    await _openShops(tester);
    await tester.tap(find.byKey(const Key('shops_add')));
    await tester.pumpAndSettle();
    expect(find.text('Thêm cửa hàng'), findsWidgets);

    SoButton join() =>
        tester.widget<SoButton>(find.byKey(const Key('add_shop_join')));
    expect(join().onPressed, isNull);

    await _typeCode(tester, 'khongco');
    expect(find.text('Không tìm thấy cửa hàng với mã này.'), findsOneWidget);
    expect(join().onPressed, isNull);

    // Quét QR chưa có: báo ngay dưới ô.
    await tester.tap(find.byKey(const Key('add_shop_qr')));
    await tester.pump();
    expect(
      find.text('Quét mã QR sắp có, hãy nhập mã cửa hàng.'),
      findsOneWidget,
    );

    await _typeCode(tester, 'bepxinh');
    expect(find.byKey(const Key('add_shop_preview')), findsOneWidget);
    expect(find.text('Bếp Xinh'), findsOneWidget);
    expect(join().onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('add_shop_join')));
    await tester.pumpAndSettle();

    expect(find.byType(CustomerShopsScreen), findsNothing);
    expect(_switcherName(tester), 'Bếp Xinh');
    expect(find.text('Đã tham gia Bếp Xinh'), findsOneWidget);
  });

  testWidgets('C-00 và sheet vừa bề rộng 360dp', (tester) async {
    useNarrowPhone(tester);
    await loginAs(tester, 'customer@demo.vn');
    await tester.tap(find.byKey(const Key('shop_switcher')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('shops_add')));
    await tester.pumpAndSettle();
    await _typeCode(tester, 'bepxinh');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Đăng xuất rồi đăng nhập lại: không giữ cửa hàng đã chọn', (
    tester,
  ) async {
    await _openShops(tester);
    await tester.tap(find.byKey(const Key('shop_2')));
    await tester.pumpAndSettle();
    expect(_switcherName(tester), 'Hoa Mộc Cosmetics');

    await tester.tap(find.byIcon(LucideIcons.user));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('logout_tile')));
    await tester.tap(find.byKey(const Key('logout_confirm')));
    await tester.pumpAndSettle();
    // Tự đăng xuất -> A-00 Giới thiệu -> Đăng nhập.
    expect(find.byType(WelcomeScreen), findsOneWidget);
    await openLogin(tester);

    await tester.enterText(
      find.byKey(const Key('login_email')),
      'customer@demo.vn',
    );
    await tester.enterText(
      find.byKey(const Key('login_password')),
      MockAccounts.password,
    );
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();

    expect(_switcherName(tester), 'Shop Demo');
  });

  testWidgets('Cửa hàng tạm khóa: nhãn "Đang tạm khóa", chạm thì báo lỗi, '
      'không chuyển; chưa có hạng thì ghi "Chưa có hạng"', (tester) async {
    await _openShops(
      tester,
      overrides: [
        myShopsProvider.overrideWith(
          (ref) async => const [
            CustomerShop(
              tenantId: 1,
              code: 'shopdemo',
              name: 'Shop Demo',
              points: 620,
              tierName: 'Gold',
            ),
            CustomerShop(
              tenantId: 9,
              code: 'tiemcu',
              name: 'Tiệm Cũ',
              points: 0,
              locked: true,
            ),
          ],
        ),
      ],
    );
    expect(find.text('Chưa có hạng'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('shop_9')),
        matching: find.byKey(const Key('shop_locked')),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('shop_9')));
    await tester.pumpAndSettle();
    expect(find.byType(CustomerShopsScreen), findsOneWidget);
    expect(
      find.text('Cửa hàng này đang tạm khóa, chưa chuyển sang được.'),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('shop_1')),
        matching: find.byKey(const Key('shop_current')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Chuyển cửa hàng lỗi: báo lỗi, giữ cửa hàng cũ', (tester) async {
    await _openShops(
      tester,
      overrides: [
        myShopsProvider.overrideWith(
          (ref) async => const [
            CustomerShop(
              tenantId: 1,
              code: 'shopdemo',
              name: 'Shop Demo',
              points: 620,
              tierName: 'Gold',
            ),
            // Mã không có trên hệ thống mock: switch-shop trả STORE_NOT_FOUND.
            CustomerShop(
              tenantId: 8,
              code: 'dongcua',
              name: 'Đóng Cửa',
              points: 10,
              tierName: 'Standard',
            ),
          ],
        ),
      ],
    );
    await tester.tap(find.byKey(const Key('shop_8')));
    await tester.pumpAndSettle();

    expect(find.text('Không tìm thấy cửa hàng với mã này.'), findsOneWidget);
    expect(find.byType(CustomerShopsScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('shop_1')),
        matching: find.byKey(const Key('shop_current')),
      ),
      findsOneWidget,
    );
  });
}

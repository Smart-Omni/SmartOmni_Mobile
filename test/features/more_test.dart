import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/features/ai_insights/presentation/ai_screens.dart';
import 'package:smartomni_mobile/features/marketplace/domain/marketplace_connection.dart';
import 'package:smartomni_mobile/features/marketplace/presentation/marketplace_screen.dart';
import 'package:smartomni_mobile/features/merchant_more/presentation/merchant_more_screen.dart';

import 'package:smartomni_mobile/features/auth/presentation/welcome_screen.dart';

import '../helpers/test_app.dart';

Future<void> _openMore(WidgetTester tester, String email) async {
  await loginAs(tester, email, tallView: true);
  await tester.tap(find.byKey(const Key('nav_more')));
  await tester.pumpAndSettle();
}

String _tag(WidgetTester tester, String key) =>
    tester.widget<SoStatusTag>(find.byKey(Key(key))).label;

void main() {
  test('nhãn trạng thái kết nối sàn', () {
    expect(ConnectionStatus.connected.tag, ('Đã kết nối', SoStatus.success));
    expect(ConnectionStatus.error.tag, ('Lỗi kết nối', SoStatus.danger));
    expect(null.tag, ('Chưa kết nối', SoStatus.neutral));
  });

  testWidgets('Staff: hồ sơ + Công cụ, không có Quản trị cửa hàng', (
    tester,
  ) async {
    await _openMore(tester, 'staff@demo.vn');

    expect(find.text('Lê Nhân Viên'), findsOneWidget);
    expect(find.text('staff@demo.vn'), findsOneWidget);
    expect(find.text('Nhân viên · Shop Demo'), findsOneWidget);
    // Mã cửa hàng (subdomain) thay cho TENANT-id; không còn dòng "Bản dev".
    expect(find.text('TENANT-1'), findsNothing);
    expect(find.textContaining('Bản dev'), findsNothing);
    expect(find.text('Mã cửa hàng:'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('profile_store_code')),
        matching: find.text('shopdemo'),
      ),
      findsOneWidget,
    );
    expect(find.text('Công cụ'), findsOneWidget);
    expect(find.text('Quản trị cửa hàng'), findsNothing);
    expect(find.byKey(const Key('menu_marketplace')), findsNothing);

    await tapVisible(tester, find.byKey(const Key('menu_ai')));
    expect(find.byType(SkuForecastScreen), findsOneWidget);
    expect(find.text('Chọn SKU'), findsWidgets);
  });

  testWidgets('Admin: Kết nối sàn hiện trạng thái 2 sàn, mở được T-10', (
    tester,
  ) async {
    await _openMore(tester, 'admin@demo.vn');

    expect(find.text('Quản trị cửa hàng'), findsOneWidget);
    expect(_tag(tester, 'connection_shopee'), 'Đã kết nối');
    expect(_tag(tester, 'connection_tiktokShop'), 'Lỗi kết nối');

    await tapVisible(tester, find.byKey(const Key('menu_marketplace')));
    expect(find.byType(MarketplaceScreen), findsOneWidget);
  });

  testWidgets('Đăng xuất: hủy thì ở lại, xác nhận thì về A-00 Giới thiệu', (
    tester,
  ) async {
    await _openMore(tester, 'admin@demo.vn');

    await tapVisible(tester, find.byKey(const Key('logout_tile')));
    expect(find.text('Bạn có chắc muốn đăng xuất?'), findsOneWidget);
    await tapVisible(tester, find.text('Hủy'));
    expect(find.byType(MerchantMoreScreen), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('logout_tile')));
    await tapVisible(tester, find.byKey(const Key('logout_confirm')));
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  testWidgets('M-50 bản Admin vừa bề rộng 360dp', (tester) async {
    useNarrowPhone(tester);
    await loginAs(tester, 'admin@demo.vn');
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('M-50: sao chép mã cửa hàng vào clipboard, báo Đã sao chép', (
    tester,
  ) async {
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
    await _openMore(tester, 'admin@demo.vn');

    await tapVisible(tester, find.byKey(const Key('profile_store_code_copy')));
    expect(copied, 'shopdemo');
    expect(find.text('Đã sao chép'), findsOneWidget);
  });
}

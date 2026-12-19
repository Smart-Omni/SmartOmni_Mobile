import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/features/customer_shop/presentation/shop_join.dart';
import 'package:smartomni_mobile/features/customer_shop/presentation/shop_scan_screen.dart';

import '../helpers/test_app.dart';

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

Future<void> _openScan(WidgetTester tester) async {
  await pumpSmartOmniApp(tester);
  await tapVisible(tester, find.byKey(const Key('welcome_scan_shop')));
  expect(find.byType(ShopScanScreen), findsOneWidget);
}

void main() {
  testWidgets('A-00 mở màn quét; QR lạ báo lỗi, link cửa hàng thì ghi nhớ', (
    tester,
  ) async {
    await _openScan(tester);
    final scan = tester.state<ShopScanScreenState>(find.byType(ShopScanScreen));

    scan.handleCode('https://example.com/promo');
    await tester.pump();
    expect(
      find.text('Mã QR không phải của cửa hàng SmartOmni'),
      findsOneWidget,
    );
    expect(_container(tester).read(pendingShopJoinProvider), isNull);

    scan.handleCode('https://taobao123.smartomni.ap.vn/auth/register/customer');
    expect(_container(tester).read(pendingShopJoinProvider), 'taobao123');
  });

  testWidgets('nhập mã cửa hàng bằng tay: kiểm định dạng rồi ghi nhớ', (
    tester,
  ) async {
    await _openScan(tester);
    await tester.tap(find.byKey(const Key('scan_enter_code')));
    await tester.pumpAndSettle();

    final field = find.descendant(
      of: find.byKey(const Key('scan_code')),
      matching: find.byType(EditableText),
    );
    await tester.tap(find.byKey(const Key('scan_code_submit')));
    await tester.pumpAndSettle();
    expect(_container(tester).read(pendingShopJoinProvider), isNull);

    await tester.enterText(field, 'taobao123');
    await tester.tap(find.byKey(const Key('scan_code_submit')));
    await tester.pumpAndSettle();
    expect(_container(tester).read(pendingShopJoinProvider), 'taobao123');
  });
}

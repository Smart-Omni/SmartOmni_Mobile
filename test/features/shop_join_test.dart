import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/features/customer_shop/presentation/shop_join.dart';

import '../helpers/test_app.dart';

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

void main() {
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

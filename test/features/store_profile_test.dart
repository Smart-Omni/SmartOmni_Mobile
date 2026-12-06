import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/features/marketplace/presentation/marketplace_oauth.dart';
import 'package:smartomni_mobile/features/store_profile/data/store_profile_repositories.dart';
import 'package:smartomni_mobile/features/store_profile/domain/store_profile.dart';
import 'package:smartomni_mobile/features/store_profile/presentation/store_profile_screen.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

/// `TenantProfileResponse` như BE gửi (camelCase).
Map<String, Object?> _tenant({Map<String, Object?>? storefront}) => {
  'id': 3,
  'companyName': 'Công ty Shop Demo',
  'subdomain': 'shopdemo',
  'planType': 'FREE',
  'features': {'planName': 'PRO', 'maxShops': 10},
  'storefront':
      storefront ??
      {
        'storeName': 'Shop Demo',
        'logoUrl': 'https://cdn.vn/logo.png',
        'bannerUrl': null,
        'primaryColor': '#234738',
        'supportPhone': '0901234567',
        'address': '1 Lê Lợi',
      },
};

Future<void> _openStoreProfile(WidgetTester tester, {List<Uri>? opened}) async {
  await loginAs(
    tester,
    'admin@demo.vn',
    tallView: true,
    overrides: [
      urlOpenerProvider.overrideWithValue((url) async {
        opened?.add(url);
        return true;
      }),
    ],
  );
  await tester.tap(find.byKey(const Key('nav_more')));
  await tester.pumpAndSettle();
  await tapVisible(tester, find.byKey(const Key('menu_store_profile')));
  expect(find.byType(StoreProfileScreen), findsOneWidget);
}

void main() {
  group('StoreProfileRules', () {
    test('mã màu hex #RGB / #RRGGBB', () {
      expect(StoreProfileRules.isHexColor('#171717'), isTrue);
      expect(StoreProfileRules.isHexColor('#abc'), isTrue);
      expect(StoreProfileRules.isHexColor('171717'), isFalse);
      expect(StoreProfileRules.isHexColor('#12345'), isFalse);
      expect(StoreProfileRules.argbOf('#abc'), 0xFFAABBCC);
      expect(StoreProfileRules.argbOf('#234738'), 0xFF234738);
      expect(StoreProfileRules.argbOf('xx'), isNull);
    });

    test('link gian hàng theo subdomain', () {
      expect(
        StoreProfileRules.storefrontUrl('shopdemo'),
        'https://shopdemo.smartomni.ap.vn',
      );
      expect(StoreProfileRules.storefrontUrl(' '), isNull);
    });

    test('màu gợi ý không có tím', () {
      expect(StoreProfileRules.presetColors, isNot(contains('#7C3AED')));
    });
  });

  group('StoreProfileRemoteRepository', () {
    test('GET tenants/me: storefront, gói ưu tiên features.planName', () async {
      final backend = FakeBackend((o) async => (200, ok(_tenant())));
      final p = await StoreProfileRemoteRepository(
        fakeDio(backend),
      ).getProfile();
      expect(backend.requests.single.path, ApiPaths.tenantsMe);
      expect(p.subdomain, 'shopdemo');
      expect(p.plan, 'PRO');
      expect(p.storefront.storeName, 'Shop Demo');
      expect(p.storefront.logoUrl, 'https://cdn.vn/logo.png');
      expect(p.storefront.bannerUrl, '');
      expect(p.storefront.primaryColor, '#234738');
      expect(p.storefrontUrl, 'https://shopdemo.smartomni.ap.vn');
    });

    test('storefront trống -> tên cửa hàng là companyName', () async {
      final backend = FakeBackend(
        (o) async => (200, ok(_tenant(storefront: {'storeName': ' '}))),
      );
      final p = await StoreProfileRemoteRepository(
        fakeDio(backend),
      ).getProfile();
      expect(p.storefront.storeName, 'Công ty Shop Demo');
    });

    test('PUT tenants/storefront gửi đủ trường, trống thì null', () async {
      final backend = FakeBackend((o) async => (200, ok(_tenant())));
      await StoreProfileRemoteRepository(fakeDio(backend)).updateStorefront(
        const StorefrontConfig(
          storeName: ' Shop Mới ',
          logoUrl: 'https://cdn.vn/l.png',
          primaryColor: '#171717',
        ),
      );
      final req = backend.requests.single;
      expect(req.method, 'PUT');
      expect(req.path, ApiPaths.tenantsStorefront);
      expect(req.data, {
        'storeName': 'Shop Mới',
        'logoUrl': 'https://cdn.vn/l.png',
        'bannerUrl': null,
        'primaryColor': '#171717',
        'supportPhone': null,
        'address': null,
      });
    });
  });

  testWidgets('T-60: gói, mã cửa hàng, mở gian hàng trên trình duyệt', (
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
    final opened = <Uri>[];
    await _openStoreProfile(tester, opened: opened);

    expect(find.byKey(const Key('store_plan')), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('store_code_copy')));
    expect(copied, 'shopdemo');
    expect(find.text('Đã sao chép'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('store_open_storefront')));
    expect(opened, [Uri.parse('https://shopdemo.smartomni.ap.vn')]);
  });

  testWidgets('T-60: tên trống thì báo lỗi; chọn màu, Lưu, báo đã cập nhật', (
    tester,
  ) async {
    await _openStoreProfile(tester);

    await tester.enterText(find.byKey(const Key('store_name')), ' ');
    await tapVisible(tester, find.byKey(const Key('store_profile_save')));
    expect(find.text('Đã cập nhật hồ sơ cửa hàng'), findsNothing);

    await tester.enterText(find.byKey(const Key('store_color')), '#12');
    await tapVisible(tester, find.byKey(const Key('store_profile_save')));
    expect(find.text('Mã màu dạng #RRGGBB, vd. #171717'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('store_name')), 'Shop Mới');
    await tapVisible(tester, find.byKey(const Key('store_color_#2563EB')));
    final color = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('store_color')),
        matching: find.byType(EditableText),
      ),
    );
    expect(color.controller.text, '#2563EB');

    await tapVisible(tester, find.byKey(const Key('store_profile_save')));
    expect(find.text('Đã cập nhật hồ sơ cửa hàng'), findsOneWidget);

    // Thẻ hồ sơ M-50 lấy tên mới.
    await tester.tap(find.byKey(const Key('so_app_bar_leading')));
    await tester.pumpAndSettle();
    expect(find.text('Chủ cửa hàng · Shop Mới'), findsOneWidget);
  });

  testWidgets('T-60 vừa 360dp', (tester) async {
    useNarrowPhone(tester);
    await loginAs(tester, 'admin@demo.vn');
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('menu_store_profile')));
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

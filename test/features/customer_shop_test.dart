import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/app/config/app_config.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/storage/last_shop_storage.dart';
import 'package:smartomni_mobile/core/storage/token_storage.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/auth/data/auth_mock_repository.dart';
import 'package:smartomni_mobile/features/auth/data/mock_account_store.dart';
import 'package:smartomni_mobile/features/auth/presentation/auth_controller.dart';
import 'package:smartomni_mobile/features/customer_shop/data/customer_shop_mock_repository.dart';
import 'package:smartomni_mobile/features/customer_shop/domain/customer_shop.dart';
import 'package:smartomni_mobile/features/customer_shop/presentation/customer_shop_providers.dart';
import 'package:smartomni_mobile/features/loyalty/domain/loyalty_rules.dart';
import 'package:smartomni_mobile/features/loyalty/presentation/loyalty_providers.dart';
import 'package:smartomni_mobile/features/storefront/data/storefront_repositories.dart';
import 'package:smartomni_mobile/features/storefront/presentation/storefront_screens.dart';

import '../helpers/test_app.dart';

/// Khách demo đã đăng nhập (mock), phiên gắn cửa hàng [tenantId]
/// (`null` = phiên chưa gắn cửa hàng).
Future<ProviderContainer> _signedIn({
  required int? tenantId,
  List<Override> overrides = const [],
}) async {
  final token = mockSession(
    userId: 3,
    role: 'CUSTOMER',
    tenantId: tenantId,
    email: 'customer@demo.vn',
    now: DateTime.now(),
  ).accessToken;
  final c = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(testConfig),
      tokenStorageProvider.overrideWithValue(InMemoryTokenStorage(token)),
      lastShopStorageProvider.overrideWithValue(InMemoryLastShopStorage()),
      ...overrides,
    ],
  );
  addTearDown(c.dispose);
  c.read(authControllerProvider);
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
    if (c.read(authControllerProvider) is! AuthUnknown) break;
  }
  expect(c.read(authControllerProvider), isA<Authenticated>());
  return c;
}

Matcher _apiError(ApiErrorType type) =>
    throwsA(isA<ApiException>().having((e) => e.type, 'type', type));

void main() {
  setUp(() => MockDelay.enabled = false);

  group('mã cửa hàng', () {
    test('normalizeShopCode: bỏ dấu cách, viết thường', () {
      expect(normalizeShopCode(' Shop Demo '), 'shopdemo');
      expect(normalizeShopCode('HOAMOC'), 'hoamoc');
    });

    test('hasJoined so theo mã đã chuẩn hóa', () {
      const shops = [
        CustomerShop(tenantId: 1, code: 'shopdemo', name: 'A', points: 0),
      ];
      expect(hasJoined(shops, 'shop demo'), isTrue);
      expect(hasJoined(shops, 'bepxinh'), isFalse);
    });

    test(
      'màu hạng theo tên hạng BE trả; tên lạ hoặc chưa có hạng: Standard',
      () {
        CustomerShop shop(String? tier) => CustomerShop(
          tenantId: 1,
          code: 'x',
          name: 'X',
          points: 620,
          tierName: tier,
        );
        expect(shop('Gold').tier, LoyaltyTier.gold);
        expect(shop('Khách VIP').tier, LoyaltyTier.standard);
        expect(shop(null).tier, LoyaltyTier.standard);
      },
    );
  });

  group('CustomerShopMockRepository', () {
    test('có sẵn 2 cửa hàng', () async {
      final shops = await CustomerShopMockRepository().listMyShops();
      expect(shops.map((s) => s.code), ['shopdemo', 'hoamoc']);
      // Mock tính hạng theo điểm.
      expect(shops.map((s) => s.tierName), ['Gold', 'Standard']);
    });

    test('xem trước: có mã thì trả cửa hàng, sai mã thì notFound', () async {
      final repo = CustomerShopMockRepository();
      expect((await repo.previewShop('bepxinh')).name, 'Bếp Xinh');
      expect(
        () => repo.previewShop('KHONGCO'),
        _apiError(ApiErrorType.notFound),
      );
    });

    test('chuyển cửa hàng: phiên mới mang tenant đó; cửa hàng mới thì '
        'tham gia (0 điểm); đã tham gia thì chỉ chuyển', () async {
      final store = MockAccountStore();
      final auth = AuthMockRepository(store: store);
      final repo = CustomerShopMockRepository(
        store: store,
        email: 'customer@demo.vn',
      );
      final current = mockSession(
        userId: 3,
        role: 'CUSTOMER',
        tenantId: 1,
        email: 'customer@demo.vn',
        now: DateTime.now(),
      );
      final session = await auth.switchShop(' bepxinh ', current: current);
      expect(session.tenantId, 3);
      expect(session.subdomain, 'bepxinh');
      expect(session.userId, 3);
      final shops = await repo.listMyShops();
      expect(shops.map((s) => s.code), ['shopdemo', 'hoamoc', 'bepxinh']);
      expect(shops.last.points, 0);

      final back = await auth.switchShop('SHOPDEMO', current: session);
      expect(back.tenantId, 1);
      expect(await repo.listMyShops(), hasLength(3));
      expect(
        () => auth.switchShop('KHONGCO', current: current),
        _apiError(ApiErrorType.notFound),
      );
    });
  });

  group('cửa hàng đang xem = cửa hàng của phiên', () {
    test('mặc định theo tenant của phiên; switchShop đổi token thì đổi '
        'theo', () async {
      final c = await _signedIn(tenantId: 1);
      expect((await c.read(currentShopProvider.future))!.name, 'Shop Demo');

      await c.read(authControllerProvider.notifier).switchShop('hoamoc');
      final session = c.read(currentSessionProvider)!;
      expect(session.tenantId, 2);
      expect(session.subdomain, 'hoamoc');
      expect(
        (await c.read(currentShopProvider.future))!.name,
        'Hoa Mộc Cosmetics',
      );
      expect(await c.read(storefrontSubdomainProvider.future), 'hoamoc');
    });

    test('tenant của phiên không có trong danh sách -> null', () async {
      final c = await _signedIn(tenantId: 99);
      expect(await c.read(currentShopProvider.future), isNull);
    });

    test('phiên chưa gắn cửa hàng -> null, không có subdomain, sản phẩm '
        'rỗng, điểm 0', () async {
      final c = await _signedIn(tenantId: null);
      expect(await c.read(currentShopProvider.future), isNull);
      expect(await c.read(storefrontSubdomainProvider.future), isNull);
      expect((await c.read(storefrontPageProvider(0).future)).items, isEmpty);
      final summary = await c.read(loyaltySummaryProvider.future);
      expect(summary.totalPoints, 0);
      // Vẫn liệt kê được cửa hàng để khách chọn.
      expect(await c.read(myShopsProvider.future), hasLength(2));
    });

    test('chưa tham gia cửa hàng nào thì null', () async {
      final c = await _signedIn(
        tenantId: 1,
        overrides: [myShopsProvider.overrideWith((ref) async => const [])],
      );
      expect(await c.read(currentShopProvider.future), isNull);
    });

    test('sản phẩm C-10 và C-11 đọc theo cửa hàng đang xem (mock)', () async {
      final container = await _signedIn(tenantId: 1);
      final sub = container.listen(storefrontPageProvider(0), (_, _) {});
      addTearDown(sub.close);

      final shop1 = (await container.read(
        storefrontPageProvider(0).future,
      )).items;
      expect(shop1, isNotEmpty);
      expect(shop1.any((p) => p.id == 2001), isFalse);

      await container
          .read(authControllerProvider.notifier)
          .switchShop('hoamoc');
      final shop2 = (await container.read(
        storefrontPageProvider(0).future,
      )).items;
      expect(shop2.map((p) => p.id), [2001, 2002, 2003]);

      final detail = await container.read(
        storefrontProductProvider(2002).future,
      );
      expect(detail.name, 'Sữa rửa mặt trà xanh');
    });
  });

  test('StorefrontMockRepository: sản phẩm của cửa hàng khác thì notFound', () {
    expect(
      () => StorefrontMockRepository().getProduct('shopdemo', 2001),
      _apiError(ApiErrorType.notFound),
    );
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/app/config/app_config.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/auth/data/auth_mock_repository.dart';
import 'package:smartomni_mobile/features/auth/presentation/auth_controller.dart';
import 'package:smartomni_mobile/features/customer_shop/data/customer_shop_mock_repository.dart';
import 'package:smartomni_mobile/features/customer_shop/domain/customer_shop.dart';
import 'package:smartomni_mobile/features/customer_shop/presentation/customer_shop_providers.dart';
import 'package:smartomni_mobile/features/loyalty/domain/loyalty_rules.dart';
import 'package:smartomni_mobile/features/storefront/data/storefront_repositories.dart';
import 'package:smartomni_mobile/features/storefront/presentation/storefront_screens.dart';

import '../helpers/test_app.dart';

/// Provider cửa hàng đọc theo phiên đăng nhập; test thuần không dựng auth.
ProviderContainer _container([List<Override> overrides = const []]) =>
    ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(testConfig),
        currentSessionProvider.overrideWithValue(null),
        ...overrides,
      ],
    );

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
      final repo = CustomerShopMockRepository();
      final current = mockSession(
        userId: 3,
        role: 'CUSTOMER',
        tenantId: 1,
        email: 'customer@demo.vn',
        now: DateTime.now(),
      );
      final session = await repo.switchShop(' bepxinh ', current: current);
      expect(session.tenantId, 3);
      expect(session.subdomain, 'bepxinh');
      expect(session.userId, 3);
      final shops = await repo.listMyShops();
      expect(shops.map((s) => s.code), ['shopdemo', 'hoamoc', 'bepxinh']);
      expect(shops.last.points, 0);

      final back = await repo.switchShop('SHOPDEMO', current: session);
      expect(back.tenantId, 1);
      expect(await repo.listMyShops(), hasLength(3));
      expect(
        () => repo.switchShop('KHONGCO', current: current),
        _apiError(ApiErrorType.notFound),
      );
    });
  });

  group('cửa hàng đang xem', () {
    late ProviderContainer container;

    setUp(() {
      container = _container();
      addTearDown(container.dispose);
    });

    test('mặc định là cửa hàng đầu tiên; chọn thì đổi theo', () async {
      expect((await container.read(currentShopProvider.future))!.tenantId, 1);

      container.read(selectedShopIdProvider.notifier).select(2);
      expect((await container.read(currentShopProvider.future))!.tenantId, 2);
    });

    test(
      'chọn cửa hàng không còn trong danh sách thì về cửa hàng đầu',
      () async {
        container.read(selectedShopIdProvider.notifier).select(99);
        expect((await container.read(currentShopProvider.future))!.tenantId, 1);
      },
    );

    test('chưa tham gia cửa hàng nào thì null, sản phẩm rỗng', () async {
      final empty = _container([
        myShopsProvider.overrideWith((ref) async => const []),
      ]);
      addTearDown(empty.dispose);
      expect(await empty.read(currentShopProvider.future), isNull);
      expect(await empty.read(storefrontSubdomainProvider.future), isNull);
      expect(
        (await empty.read(storefrontPageProvider(0).future)).items,
        isEmpty,
      );
    });

    test('sản phẩm C-10 và C-11 đọc theo cửa hàng đang xem (mock)', () async {
      final sub = container.listen(storefrontPageProvider(0), (_, _) {});
      addTearDown(sub.close);

      final shop1 = (await container.read(
        storefrontPageProvider(0).future,
      )).items;
      expect(shop1, isNotEmpty);
      expect(shop1.any((p) => p.id == 2001), isFalse);

      container.read(selectedShopIdProvider.notifier).select(2);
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

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/auth/jwt_decoder.dart';
import 'package:smartomni_mobile/core/auth/session.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/network/api_response.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/auth/data/auth_remote_repository.dart';
import 'package:smartomni_mobile/features/chatbot/presentation/chatbot_screen.dart';
import 'package:smartomni_mobile/features/customer_shop/presentation/customer_shop_providers.dart';
import 'package:smartomni_mobile/features/storefront/data/storefront_repositories.dart';
import 'package:smartomni_mobile/features/storefront/domain/storefront_repository.dart';
import 'package:smartomni_mobile/features/storefront/presentation/storefront_screens.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

StorefrontOffer _offer(
  Platform p, {
  double? price = 159000,
  bool available = true,
  String? url = 'https://shop.example/a',
}) =>
    StorefrontOffer(platform: p, price: price, available: available, url: url);

StorefrontProduct _product(
  int id,
  String name,
  List<StorefrontOffer> offers, {
  String variant = 'Standard',
}) => StorefrontProduct(
  id: id,
  name: name,
  variants: [StorefrontVariant(id: id * 10, name: variant, offers: offers)],
);

final _products = [
  _product(1, 'Áo thun cổ tròn', [
    _offer(Platform.shopee),
    _offer(Platform.tiktokShop, price: 149000),
  ]),
  _product(2, 'Kem chống nắng', [_offer(Platform.shopee, available: false)]),
  _product(3, 'Túi tote canvas', [_offer(Platform.tiktokShop)]),
];

PageResult<StorefrontProduct> _page(
  List<StorefrontProduct> items, {
  int page = 0,
  int totalPages = 1,
}) => PageResult(
  items: items,
  page: page,
  size: storefrontPageSize,
  totalElements: items.length,
  totalPages: totalPages,
);

Finder _inCard(int id, Finder finder) => find.descendant(
  of: find.byKey(Key('storefront_product_$id')),
  matching: finder,
);

/// `PublicStorefrontProductDto` như BE `ae83b09` trả.
Map<String, Object?> _dto({
  int id = 1,
  Object? imageUrl = 'https://cdn.example/a.jpg',
  List<Object?>? variants,
}) => {
  'id': id,
  'name': 'Áo thun',
  'description': 'Cotton 100%.',
  'imageUrl': imageUrl,
  'variants':
      variants ??
      [
        {
          'id': 10,
          'variantName': 'Đen / Cỡ S',
          'offers': [
            {
              'platform': 'tiktok_shop',
              'price': 159000,
              'currency': 'VND',
              'available': true,
              'url': 'https://shop.tiktok.com/view/product/1',
            },
            {
              'platform': 'shopee',
              'price': '169000.00',
              'currency': null,
              'available': false,
              'url': null,
            },
            {'platform': 'lazada', 'price': 1, 'available': true},
          ],
        },
      ],
};

void main() {
  setUp(() => MockDelay.enabled = false);

  group('parse PublicStorefrontProductDto', () {
    test('đủ trường; sàn lạ bị bỏ; giá chuỗi; currency mặc định VND', () {
      final p = StorefrontProduct.fromJson(_dto());
      expect(p.id, 1);
      expect(p.name, 'Áo thun');
      expect(p.description, 'Cotton 100%.');
      expect(p.imageUrl, 'https://cdn.example/a.jpg');
      final v = p.variants.single;
      expect(v.name, 'Đen / Cỡ S');
      expect(v.offers, hasLength(2));
      final tiktok = v.offerOn(Platform.tiktokShop)!;
      expect(tiktok.price, 159000);
      expect(tiktok.canBuy, isTrue);
      final shopee = v.offerOn(Platform.shopee)!;
      expect(shopee.price, 169000);
      expect(shopee.currency, 'VND');
      expect(shopee.available, isFalse);
      expect(shopee.url, isNull);
      expect(shopee.canBuy, isFalse);
      expect(p.minPrice, 159000);
      expect(p.maxPrice, 169000);
      expect(p.platforms, [Platform.shopee, Platform.tiktokShop]);
      expect(p.inStock, isTrue);
    });

    test('hết hàng / không có URL / URL không phải http(s) / ảnh null', () {
      final p = StorefrontProduct.fromJson(
        _dto(
          imageUrl: null,
          variants: [
            {
              'id': 10,
              'variantName': null,
              'offers': [
                {
                  'platform': 'shopee',
                  'price': 1000,
                  'available': false,
                  'url': 'https://shopee.vn/x',
                },
                {
                  'platform': 'tiktok_shop',
                  'price': null,
                  'available': true,
                  'url': 'javascript:alert(1)',
                },
              ],
            },
          ],
        ),
      );
      expect(p.imageUrl, isNull);
      final v = p.variants.single;
      expect(v.name, 'Standard');
      final shopee = v.offerOn(Platform.shopee)!;
      expect(shopee.canBuy, isFalse); // hết hàng
      final tiktok = v.offerOn(Platform.tiktokShop)!;
      expect(tiktok.url, isNull);
      expect(tiktok.canBuy, isFalse); // không có URL hợp lệ
      expect(tiktok.price, isNull);
      expect(p.minPrice, 1000);
      // Chỉ cần một offer còn hàng là sản phẩm còn hàng.
      expect(p.inStock, isTrue);
      expect(
        StorefrontProduct.fromJson(
          _dto(
            variants: [
              {
                'id': 1,
                'offers': [
                  {'platform': 'shopee', 'available': false},
                ],
              },
            ],
          ),
        ).inStock,
        isFalse,
      );
    });

    test('biến thể mặc định: biến thể đầu còn hàng', () {
      const p = StorefrontProduct(
        id: 1,
        name: 'Son',
        variants: [
          StorefrontVariant(
            id: 1,
            name: 'Đỏ',
            offers: [
              StorefrontOffer(platform: Platform.shopee, available: false),
            ],
          ),
          StorefrontVariant(
            id: 2,
            name: 'Hồng',
            offers: [
              StorefrontOffer(platform: Platform.shopee, available: true),
            ],
          ),
        ],
      );
      expect(p.defaultVariant!.id, 2);
    });
  });

  group('StorefrontRemoteRepository', () {
    test('danh sách: GET …/by-subdomain/{subdomain}?page&size, đọc Page '
        '(cả dạng `page` lồng)', () async {
      final backend = FakeBackend(
        (o) async => (
          200,
          ok({
            'content': [_dto(id: 1), _dto(id: 2)],
            'page': {
              'size': 20,
              'number': 0,
              'totalElements': 23,
              'totalPages': 2,
            },
          }),
        ),
      );
      final page = await StorefrontRemoteRepository(
        fakeDio(backend),
      ).listProducts('shop-demo');
      final req = backend.requests.single;
      expect(req.path, '/api/v1/products/public/by-subdomain/shop-demo');
      expect(req.queryParameters, {'page': 0, 'size': 20});
      expect(page.items.map((p) => p.id), [1, 2]);
      expect(page.totalElements, 23);
      expect(page.hasMore, isTrue);
    });

    test('chi tiết: GET …/{subdomain}/{productId}', () async {
      final backend = FakeBackend((o) async => (200, ok(_dto(id: 9))));
      final p = await StorefrontRemoteRepository(
        fakeDio(backend),
      ).getProduct('shop-demo', 9);
      expect(
        backend.requests.single.path,
        ApiPaths.storefrontProduct('shop-demo', 9),
      );
      expect(p.id, 9);
    });

    test('404 -> câu tiếng Việt', () async {
      final repo = StorefrontRemoteRepository(
        fakeDio(FakeBackend((o) async => (404, apiError('Store not found')))),
      );
      await expectLater(
        repo.listProducts('khong-co'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.type, 'type', ApiErrorType.notFound)
              .having((e) => e.message, 'message', contains('cửa hàng')),
        ),
      );
      await expectLater(
        repo.getProduct('shop-demo', 1),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Sản phẩm này không còn bán ở cửa hàng.',
          ),
        ),
      );
    });

    test('đường dẫn storefront là API công khai (không gắn token)', () {
      expect(ApiPaths.isPublic(ApiPaths.storefrontProducts('a-b-c')), isTrue);
      expect(ApiPaths.isPublic(ApiPaths.storefrontProduct('abc', 1)), isTrue);
      expect(ApiPaths.isPublic(ApiPaths.login), isTrue);
      expect(ApiPaths.isPublic(ApiPaths.products), isFalse);
      expect(ApiPaths.isPublic(ApiPaths.loyaltyMe), isFalse);
    });
  });

  group('Session.subdomain (cửa hàng của khách)', () {
    final token = JwtDecoder.buildUnsigned({
      'sub': '7',
      'role': 'CUSTOMER',
      'tenantId': 3,
      'subdomain': 'Shop-Demo',
      'exp':
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
          1000,
    });

    test('đọc từ user_info, thiếu thì lấy claim JWT', () {
      final withInfo = sessionFromAuthResponse({
        'access_token': token,
        'user_info': {'id': 7, 'role': 'CUSTOMER', 'subdomain': 'hoa-moc'},
      });
      expect(withInfo.subdomain, 'hoa-moc');
      final fromJwt = sessionFromAuthResponse({
        'access_token': token,
        'user_info': {'id': 7, 'role': 'CUSTOMER'},
      });
      expect(fromJwt.subdomain, 'shop-demo');
      expect(Session.fromToken(token)!.subdomain, 'shop-demo');
    });
  });

  testWidgets('C-10 (mock): viên cửa hàng, Hỏi AI, tiêu đề lớn, lưới thẻ có '
      'giá, kênh, hết hàng', (tester) async {
    await loginAs(
      tester,
      'customer@demo.vn',
      tallView: true,
      overrides: [
        storefrontPageProvider.overrideWith(
          (ref, page) async => _page(_products),
        ),
      ],
    );

    expect(find.byType(StorefrontScreen), findsOneWidget);
    expect(
      tester
          .widget<SoShopSwitcher>(find.byKey(const Key('shop_switcher')))
          .name,
      'Shop Demo',
    );
    expect(
      find.descendant(
        of: find.byType(SoAppBar),
        matching: find.text('Sản phẩm'),
      ),
      findsOneWidget,
    );
    expect(find.byType(SoMockBanner), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);

    // Ba thẻ, hai hàng: thẻ cùng hàng cao bằng nhau.
    final a = tester.getRect(find.byKey(const Key('storefront_product_1')));
    final b = tester.getRect(find.byKey(const Key('storefront_product_2')));
    expect(a.top, b.top);
    expect(a.height, b.height);
    expect(find.byKey(const Key('storefront_product_3')), findsOneWidget);

    expect(_inCard(1, find.text('Từ 149.000 ₫')), findsOneWidget);
    expect(_inCard(1, find.byType(SoChannelTag)), findsNWidgets(2));
    expect(find.byKey(const Key('storefront_out_2')), findsOneWidget);
    expect(find.byKey(const Key('storefront_out_1')), findsNothing);
    // Không có ảnh: ô placeholder.
    expect(_inCard(1, find.byType(Image)), findsNothing);
    // Một trang: không có "Xem thêm".
    expect(find.byKey(const Key('storefront_more')), findsNothing);

    // "Hỏi AI" mở C-12 (test chi tiết ở chatbot_test.dart).
    await tester.tap(find.byKey(const Key('ask_ai')));
    await tester.pumpAndSettle();
    expect(find.byType(ChatbotScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('so_app_bar_leading')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('storefront_product_1')));
    await tester.pumpAndSettle();
    expect(find.byType(StorefrontProductScreen), findsOneWidget);
  });

  testWidgets('C-10: BE còn trang thì "Xem thêm" tải trang sau', (
    tester,
  ) async {
    final asked = <int>[];
    await loginAs(
      tester,
      'customer@demo.vn',
      tallView: true,
      overrides: [
        storefrontPageProvider.overrideWith((ref, page) async {
          asked.add(page);
          return page == 0
              ? _page(_products.take(2).toList(), totalPages: 2)
              : _page([_products[2]], page: 1, totalPages: 2);
        }),
      ],
    );
    expect(find.byKey(const Key('storefront_product_3')), findsNothing);
    await tapVisible(tester, find.byKey(const Key('storefront_more')));
    expect(find.byKey(const Key('storefront_product_3')), findsOneWidget);
    expect(find.byKey(const Key('storefront_more')), findsNothing);
    expect(asked, [0, 1]);
  });

  testWidgets('C-10 BE thật: không banner, dùng subdomain của khách', (
    tester,
  ) async {
    final backend = FakeBackend(
      (o) async => (
        200,
        ok({
          'content': [_dto()],
          'totalElements': 1,
          'totalPages': 1,
          'number': 0,
          'size': 20,
        }),
      ),
    );
    await loginAs(
      tester,
      'customer@demo.vn',
      tallView: true,
      overrides: [
        storefrontUseRemoteProvider.overrideWithValue(true),
        storefrontSubdomainProvider.overrideWith((ref) async => 'shop-that'),
        storefrontRepositoryProvider.overrideWithValue(
          StorefrontRemoteRepository(fakeDio(backend)),
        ),
      ],
    );
    expect(find.byType(SoMockBanner), findsNothing);
    expect(
      backend.requests.single.path,
      ApiPaths.storefrontProducts('shop-that'),
    );
    expect(find.text('Áo thun'), findsOneWidget);
    // Có ảnh: dùng Image.network (lỗi tải thì về placeholder).
    expect(_inCard(1, find.byType(Image)), findsOneWidget);
  });

  testWidgets('C-10: cửa hàng chưa có sản phẩm', (tester) async {
    await loginAs(
      tester,
      'customer@demo.vn',
      overrides: [
        storefrontPageProvider.overrideWith((ref, page) async => _page([])),
      ],
    );
    expect(find.byKey(const Key('storefront_empty')), findsOneWidget);
    expect(find.text('Cửa hàng chưa có sản phẩm'), findsOneWidget);
  });

  testWidgets('C-10: chưa tham gia cửa hàng nào thì mời thêm cửa hàng', (
    tester,
  ) async {
    await loginAs(
      tester,
      'customer@demo.vn',
      overrides: [myShopsProvider.overrideWith((ref) async => const [])],
    );
    expect(find.byKey(const Key('no_shop')), findsOneWidget);
    expect(find.byKey(const Key('shop_switcher')), findsNothing);
    expect(find.text('Thêm cửa hàng'), findsOneWidget);
  });

  testWidgets('C-10: lỗi tải thì có Thử lại', (tester) async {
    await loginAs(
      tester,
      'customer@demo.vn',
      overrides: [
        storefrontPageProvider.overrideWith(
          (ref, page) async => throw const ApiException(
            type: ApiErrorType.server,
            message: 'Máy chủ đang bận.',
          ),
        ),
      ],
    );
    expect(find.text('Không tải được sản phẩm'), findsOneWidget);
    expect(find.text('Máy chủ đang bận.'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
  });

  testWidgets('C-10 vừa bề rộng 360dp, chữ phóng 1.3', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await loginAs(
      tester,
      'customer@demo.vn',
      overrides: [
        storefrontPageProvider.overrideWith(
          (ref, page) async => _page(_products),
        ),
      ],
    );
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('C-11', () {
    const both = StorefrontProduct(
      id: 1,
      name: 'Áo thun cổ tròn',
      description: 'Cotton 100%.',
      variants: [
        StorefrontVariant(
          id: 11,
          name: 'Size M',
          offers: [
            StorefrontOffer(
              platform: Platform.shopee,
              price: 159000,
              available: true,
              url: 'https://shopee.vn/a',
            ),
            StorefrontOffer(
              platform: Platform.tiktokShop,
              price: 165000,
              available: true,
              url: 'https://shop.tiktok.com/a',
            ),
          ],
        ),
        StorefrontVariant(
          id: 12,
          name: 'Size L',
          offers: [
            StorefrontOffer(
              platform: Platform.shopee,
              price: 189000,
              available: false,
              url: 'https://shopee.vn/a',
            ),
            StorefrontOffer(
              platform: Platform.tiktokShop,
              price: 189000,
              available: true,
            ),
          ],
        ),
      ],
    );

    Future<void> openProduct(
      WidgetTester tester,
      Future<StorefrontProduct> Function() load, {
      bool narrow = false,
    }) async {
      if (narrow) {
        useNarrowPhone(tester);
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
      await loginAs(
        tester,
        'customer@demo.vn',
        tallView: !narrow,
        overrides: [
          storefrontPageProvider.overrideWith(
            (ref, page) async => _page([both]),
          ),
          storefrontProductProvider.overrideWith((ref, id) => load()),
        ],
      );
      await tester.tap(find.byKey(const Key('storefront_product_1')));
      await tester.pumpAndSettle();
      expect(find.byType(StorefrontProductScreen), findsOneWidget);
    }

    SoButton button(WidgetTester tester, String key) =>
        tester.widget<SoButton>(find.byKey(Key(key)));

    testWidgets('khoảng giá, biến thể, giá từng sàn, điểm, 2 nút mua', (
      tester,
    ) async {
      await openProduct(tester, () async => both);

      expect(find.text('Áo thun cổ tròn'), findsOneWidget);
      expect(find.text('159.000 – 189.000 ₫'), findsOneWidget);
      expect(find.text('Size M'), findsOneWidget);
      expect(find.text('Size L'), findsOneWidget);
      expect(find.text('Cotton 100%.'), findsOneWidget);
      expect(find.text('Tích khoảng 159 điểm tại Shop Demo'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('offer_tiktokShop')),
          matching: find.text('165.000 ₫'),
        ),
        findsOneWidget,
      );

      expect(button(tester, 'buy_shopee').variant, SoButtonVariant.primary);
      expect(button(tester, 'buy_shopee').onPressed, isNotNull);
      expect(
        button(tester, 'buy_tiktokShop').variant,
        SoButtonVariant.secondary,
      );
      expect(button(tester, 'buy_tiktokShop').onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('product_back')));
      await tester.pumpAndSettle();
      expect(find.byType(StorefrontProductScreen), findsNothing);
    });

    testWidgets('biến thể hết hàng trên Shopee, TikTok không có link: tắt cả '
        'hai nút', (tester) async {
      await openProduct(tester, () async => both);
      await tester.tap(find.byKey(const Key('variant_12')));
      await tester.pumpAndSettle();

      expect(button(tester, 'buy_shopee').onPressed, isNull);
      expect(button(tester, 'buy_tiktokShop').onPressed, isNull);
      expect(
        find.descendant(
          of: find.byKey(const Key('offer_shopee')),
          matching: find.text('Hết hàng'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('offer_tiktokShop')),
          matching: find.text('Chưa có link'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('chỉ một sàn thì chỉ một nút chính; hết hàng cả sản phẩm '
        'thì có nhãn và nút tắt', (tester) async {
      await openProduct(
        tester,
        () async => _product(1, 'Túi tote', [
          _offer(Platform.tiktokShop, available: false),
        ]),
      );
      expect(find.text('159.000 ₫'), findsWidgets);
      expect(button(tester, 'buy_tiktokShop').variant, SoButtonVariant.primary);
      expect(button(tester, 'buy_tiktokShop').onPressed, isNull);
      expect(find.byKey(const Key('buy_shopee')), findsNothing);
      expect(find.byKey(const Key('product_out_of_stock')), findsOneWidget);
      // Biến thể "Standard" (SKU không có tên) không cần chọn.
      expect(find.text('Phân loại'), findsNothing);
    });

    testWidgets('lỗi thì có Thử lại và vẫn có nút back', (tester) async {
      await openProduct(
        tester,
        () async => throw const ApiException(
          type: ApiErrorType.notFound,
          message: 'Sản phẩm này không còn bán ở cửa hàng.',
        ),
      );
      expect(find.text('Không tải được sản phẩm'), findsOneWidget);
      expect(
        find.text('Sản phẩm này không còn bán ở cửa hàng.'),
        findsOneWidget,
      );
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.byKey(const Key('product_back')), findsOneWidget);
    });

    testWidgets('vừa bề rộng 360dp, chữ phóng 1.3', (tester) async {
      await openProduct(tester, () async => both, narrow: true);
      expect(tester.takeException(), isNull);
      await tester.drag(
        find.byType(CustomScrollView).last,
        const Offset(0, -1500),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/app/config/app_config.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/features/ai_insights/presentation/ai_screens.dart';
import 'package:smartomni_mobile/features/marketplace/presentation/marketplace_oauth.dart';
import 'package:smartomni_mobile/features/products/data/catalog_repositories.dart';
import 'package:smartomni_mobile/features/products/domain/catalog.dart';
import 'package:smartomni_mobile/features/products/presentation/catalog_providers.dart';
import 'package:smartomni_mobile/features/products/presentation/product_detail_screen.dart';
import 'package:smartomni_mobile/l10n/l10n.dart';

import '../helpers/test_app.dart';

final _product = UnifiedProduct(
  id: 7,
  name: 'Áo thun cổ tròn',
  description: 'Cotton 100%.',
  category: 'Áo',
  shopeeProductUrl: 'https://shopee.vn/ao-thun',
  skus: [
    UnifiedSku(
      id: 71,
      skuCode: 'AT-001-M',
      variantName: 'Size M',
      basePrice: 159000,
      costPrice: 80000,
      availableQuantity: 0,
      shopeeMapping: MarketplaceMapping(
        platform: Platform.shopee,
        platformPrice: 165000,
        externalStatus: 'NORMAL',
        lastSyncedAt: DateTime(2026, 12, 1, 15, 30),
        productUrl: 'https://shopee.vn/ao-thun?sku=71',
      ),
    ),
    const UnifiedSku(
      id: 72,
      skuCode: 'AT-001-L',
      variantName: 'Size L',
      basePrice: 169000,
      availableQuantity: 3,
    ),
  ],
);

/// Dựng riêng M-31 với sản phẩm cố định; ghi lại link đã mở.
Future<List<Uri>> _pump(
  WidgetTester tester, {
  UnifiedProduct? product,
  Size size = const Size(800, 2400),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final opened = <Uri>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(testConfig),
        catalogProductProvider.overrideWith(
          (ref, id) async => product ?? _product,
        ),
        urlOpenerProvider.overrideWithValue((uri) async {
          opened.add(uri);
          return true;
        }),
      ],
      child: MaterialApp(
        theme: SoTheme.light(),
        locale: const Locale('vi'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const ProductDetailScreen(productId: 7),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return opened;
}

Finder _in(String key, Finder f) =>
    find.descendant(of: find.byKey(Key(key)), matching: f);

/// Repository mock: lưu giá vốn luôn bị BE từ chối.
class _CostFails extends CatalogMockRepository {
  @override
  Future<double?> updateCostPrice(int skuId, double? costPrice) async =>
      throw const ApiException(
        type: ApiErrorType.forbidden,
        message: 'Bạn không có quyền sửa giá vốn',
      );
}

void main() {
  testWidgets('M-31: ảnh, danh mục, giá, liên kết từng sàn, mở link', (
    tester,
  ) async {
    final opened = await _pump(tester);

    expect(find.byKey(const Key('product_detail_image')), findsOneWidget);
    expect(find.text('Áo'), findsOneWidget);
    expect(find.text('Cotton 100%.'), findsOneWidget);
    expect(find.text('159.000 – 169.000 ₫'), findsOneWidget);

    // SKU 71: Shopee đã liên kết, TikTok chưa; hết hàng; có giá vốn.
    expect(_in('sku_71', find.text('Hết hàng')), findsOneWidget);
    expect(_in('sku_cost_value_71', find.text('80.000 ₫')), findsOneWidget);
    expect(
      _in('sku_71', find.textContaining('Giá sàn 165.000 ₫ · NORMAL')),
      findsOneWidget,
    );
    expect(_in('sku_71', find.text('Đã liên kết')), findsOneWidget);
    expect(_in('sku_71', find.text('Chưa liên kết')), findsOneWidget);
    // SKU 72: chưa có giá vốn, chưa liên kết sàn nào, sắp hết.
    expect(_in('sku_cost_value_72', find.text('Chưa nhập')), findsOneWidget);
    expect(_in('sku_72', find.text('Chưa liên kết')), findsNWidgets(2));
    expect(_in('sku_72', find.text('Sắp hết')), findsOneWidget);

    await tester.tap(find.byKey(const Key('product_open_shopee')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product_open_tiktokShop')), findsNothing);
    await tester.tap(
      _in('sku_71', find.byKey(const Key('mapping_open_shopee'))),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('product_bind_on_web')));
    expect(opened.map((u) => u.toString()), [
      'https://shopee.vn/ao-thun',
      'https://shopee.vn/ao-thun?sku=71',
      'https://smartomni.ap.vn/merchant/manager/products',
    ]);
  });

  testWidgets('M-31 vừa 360dp: tên dài, giá lớn, chữ phóng 1.3', (
    tester,
  ) async {
    final long = UnifiedProduct(
      id: 7,
      name: 'Áo khoác gió chống nước hai lớp có mũ tháo rời phiên bản mùa đông',
      description: 'Vải dù hai lớp, khóa kéo YKK, túi trong có khóa.',
      category: 'Áo khoác',
      shopeeProductUrl: 'https://shopee.vn/x',
      tiktokProductUrl: 'https://shop.tiktok.com/x',
      skus: [
        UnifiedSku(
          id: 71,
          skuCode: 'AKG-CHONGNUOC-2LOP-XXL-XANHREU',
          variantName: 'Xanh rêu · XXL · Có mũ tháo rời',
          basePrice: 12990000,
          costPrice: 10990000,
          availableQuantity: 12345,
          tiktokMapping: MarketplaceMapping(
            platform: Platform.tiktokShop,
            platformPrice: 13490000,
            externalStatus: 'ACTIVATE',
            lastSyncedAt: DateTime(2026, 12, 1),
            productUrl: 'https://shop.tiktok.com/x',
          ),
        ),
        const UnifiedSku(
          id: 72,
          skuCode: 'AKG-CHONGNUOC-2LOP-M',
          basePrice: 1290000,
        ),
      ],
    );
    await _pump(
      tester,
      product: long,
      size: const Size(360, 780),
      textScale: 1.3,
    );
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // SKU không có tên biến thể: mã chỉ hiện một lần (trong SoCodeTag).
    expect(find.text('AKG-CHONGNUOC-2LOP-M'), findsOneWidget);
  });

  group('trong app (mock)', () {
    Future<void> openDetail(
      WidgetTester tester, {
      List<Override> overrides = const [],
    }) async {
      await loginAs(
        tester,
        'staff@demo.vn',
        tallView: true,
        overrides: overrides,
      );
      await tester.tap(find.byKey(const Key('nav_products')));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('product_1')));
      expect(find.byType(ProductDetailScreen), findsOneWidget);
    }

    testWidgets('sửa giá vốn: lưu, báo, cập nhật; để trống = xóa', (
      tester,
    ) async {
      await openDetail(tester);
      expect(_in('sku_cost_value_103', find.text('Chưa nhập')), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('sku_103')));
      expect(find.text('Giá vốn SKU'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('cost_price_input')).last,
        '90000',
      );
      await tester.pumpAndSettle();
      expect(find.text('90.000'), findsOneWidget);
      await tester.tap(find.byKey(const Key('cost_price_save')));
      await tester.pumpAndSettle();

      expect(find.text('Giá vốn SKU'), findsNothing);
      expect(find.text('Đã cập nhật giá vốn SKU'), findsOneWidget);
      expect(_in('sku_cost_value_103', find.text('90.000 ₫')), findsOneWidget);

      // Nút "Sửa giá vốn" cũng mở sheet; xóa trắng rồi lưu = xóa giá vốn.
      await tapVisible(tester, find.byKey(const Key('sku_cost_101')));
      expect(find.text('82.000'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('cost_price_input')).last,
        '',
      );
      await tester.tap(find.byKey(const Key('cost_price_save')));
      await tester.pumpAndSettle();
      expect(_in('sku_cost_value_101', find.text('Chưa nhập')), findsOneWidget);
    });

    testWidgets('sửa giá vốn lỗi: giữ sheet, hiện message BE', (tester) async {
      await openDetail(
        tester,
        overrides: [catalogRepositoryProvider.overrideWithValue(_CostFails())],
      );
      await tapVisible(tester, find.byKey(const Key('sku_101')));
      await tester.tap(find.byKey(const Key('cost_price_save')));
      await tester.pumpAndSettle();

      expect(find.text('Giá vốn SKU'), findsOneWidget);
      expect(find.text('Bạn không có quyền sửa giá vốn'), findsOneWidget);
    });

    testWidgets('nút "Dự báo" mở dự báo nhu cầu của SKU', (tester) async {
      await openDetail(tester);
      await tapVisible(tester, find.byKey(const Key('sku_forecast_102')));
      expect(find.byType(SkuForecastScreen), findsOneWidget);
    });
  });
}

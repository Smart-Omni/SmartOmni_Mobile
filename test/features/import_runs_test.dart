import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/features/products/data/catalog_repositories.dart';
import 'package:smartomni_mobile/features/products/domain/catalog.dart';
import 'package:smartomni_mobile/features/products/presentation/catalog_providers.dart';
import 'package:smartomni_mobile/features/products/presentation/import_runs_screen.dart';

import '../helpers/test_app.dart';

class _Runs extends CatalogMockRepository {
  _Runs({this.failOnce = false});
  bool failOnce;

  @override
  Future<List<ImportRun>> importRuns({int limit = 10}) async {
    if (failOnce) {
      failOnce = false;
      throw Exception('mất mạng');
    }
    return const [];
  }
}

Future<void> _openHistory(
  WidgetTester tester, {
  CatalogMockRepository? repo,
}) async {
  await loginAs(
    tester,
    'staff@demo.vn',
    tallView: true,
    overrides: [
      if (repo != null) catalogRepositoryProvider.overrideWithValue(repo),
    ],
  );
  await tester.tap(find.byKey(const Key('nav_products')));
  await tester.pumpAndSettle();
  await _tapHistory(tester);
  expect(find.byType(ImportRunsScreen), findsOneWidget);
}

/// M-30 → sheet Đồng bộ từ sàn → Lịch sử đồng bộ.
Future<void> _tapHistory(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('products_sync')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('sync_open_history')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('gộp 2 sàn, mới nhất trước; chi tiết có mục lỗi và "và N mục '
      'khác"', (tester) async {
    await _openHistory(tester);

    final shopee = find.byKey(const Key('run_shopee_2'));
    final tiktok = find.byKey(const Key('run_tiktokShop_1'));
    expect(shopee, findsOneWidget);
    expect(tiktok, findsOneWidget);
    expect(
      tester.getTopLeft(shopee).dy,
      lessThan(tester.getTopLeft(tiktok).dy),
    );
    expect(
      find.descendant(
        of: shopee,
        matching: find.text('0 mới · 4 cập nhật · 1 lỗi'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: shopee, matching: find.text('Có lỗi')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: tiktok, matching: find.text('Thất bại')),
      findsOneWidget,
    );

    await tester.tap(shopee);
    await tester.pumpAndSettle();
    expect(find.byType(ImportRunDetailScreen), findsOneWidget);
    expect(
      find.text('Seller SKU KB-HOATIET-DO is linked to another product'),
      findsOneWidget,
    );
    expect(find.text('conflict'), findsOneWidget);
    expect(find.text('và 2 mục khác'), findsOneWidget);

    await tester.tap(find.byKey(const Key('so_app_bar_leading')));
    await tester.pumpAndSettle();
    await tester.tap(tiktok);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('run_error')), findsOneWidget);
    expect(
      find.text('TikTok Shop access token expired, reconnect the shop'),
      findsOneWidget,
    );
    expect(find.text('Không có mục lỗi.'), findsOneWidget);
    expect(find.byKey(const Key('run_items_omitted')), findsNothing);
  });

  testWidgets('đồng bộ xong thì lịch sử có lần mới', (tester) async {
    await loginAs(tester, 'admin@demo.vn', tallView: true);
    await tester.tap(find.byKey(const Key('nav_products')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('products_sync')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sync_shopee')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sync_open_history')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('run_shopee_3')), findsOneWidget);
  });

  testWidgets('rỗng: nút "Đồng bộ ngay" mở sheet đồng bộ', (tester) async {
    await _openHistory(tester, repo: _Runs());
    expect(find.text('Chưa có lần đồng bộ nào'), findsOneWidget);
    await tester.tap(find.text('Đồng bộ ngay'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sync_shopee')), findsOneWidget);
  });

  testWidgets('lỗi → Thử lại', (tester) async {
    await _openHistory(tester, repo: _Runs(failOnce: true));
    expect(find.text('Không tải được lịch sử đồng bộ'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có lần đồng bộ nào'), findsOneWidget);
  });

  testWidgets('vừa 360dp', (tester) async {
    useNarrowPhone(tester);
    await loginAs(tester, 'staff@demo.vn');
    await tester.tap(find.byKey(const Key('nav_products')));
    await tester.pumpAndSettle();
    await _tapHistory(tester);
    await tester.tap(find.byKey(const Key('run_shopee_2')));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('M-30: header có nút Đồng bộ + Lịch sử đồng bộ (icon + nhãn)', (
    tester,
  ) async {
    await loginAs(tester, 'staff@demo.vn', tallView: true);
    await tester.tap(find.byKey(const Key('nav_products')));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const Key('products_sync')),
        matching: find.text('Đồng bộ'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('products_history')),
        matching: find.text('Lịch sử đồng bộ'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('products_history')));
    await tester.pumpAndSettle();
    expect(find.byType(ImportRunsScreen), findsOneWidget);
  });

  testWidgets('M-30 header vừa 360dp chữ 1.3; tiêu đề thu gọn vẫn căn giữa', (
    tester,
  ) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await loginAs(tester, 'admin@demo.vn');
    await tester.tap(find.byKey(const Key('nav_products')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Tiêu đề nhỏ trên thanh (bỏ nhãn "Sản phẩm" của thanh tab dưới).
    final titles = find
        .text('Sản phẩm')
        .hitTestable()
        .evaluate()
        .map((e) => tester.getCenter(find.byElementPredicate((x) => x == e)))
        .where((p) => p.dy < 100)
        .toList();
    expect(titles, hasLength(1));
    expect(titles.single.dx, closeTo(180, 1));
    // Hai nút dính lại dưới thanh khi cuộn.
    expect(
      find.byKey(const Key('products_history')).hitTestable(),
      findsOneWidget,
    );
  });
}

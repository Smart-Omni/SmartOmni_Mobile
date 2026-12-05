import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/features/products/data/catalog_repositories.dart';
import 'package:smartomni_mobile/features/products/presentation/catalog_providers.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';
import 'catalog_test.dart' show pageJson, unifiedJson;

/// BE giả của `/products/unified`: [total] sản phẩm, trang 20, lọc theo tên.
class _Unified {
  _Unified({this.total = 25, this.failFirst = false}) {
    backend = FakeBackend(_handle);
  }

  final int total;

  /// Lần gọi đầu trả 500.
  bool failFirst;
  late final FakeBackend backend;

  List<RequestOptions> get listCalls => [
    for (final r in backend.requests)
      if (r.path == ApiPaths.productsUnified) r,
  ];

  Future<(int, Object?)> _handle(RequestOptions o) async {
    if (o.path != ApiPaths.productsUnified) return (404, apiError('?'));
    if (failFirst) {
      failFirst = false;
      return (500, apiError('Máy chủ bận'));
    }
    final page = o.queryParameters['page'] as int;
    final size = o.queryParameters['size'] as int;
    final search = (o.queryParameters['search'] as String?)?.toLowerCase();
    final all = [
      for (var i = 1; i <= total; i++)
        if (search == null || 'sản phẩm $i'.contains(search))
          unifiedJson(i, 'Sản phẩm $i'),
    ];
    final start = page * size;
    final content = start >= all.length
        ? const <Object?>[]
        : all.sublist(start, (start + size).clamp(0, all.length));
    return (
      200,
      pageJson(content, number: page, totalPages: (all.length / size).ceil()),
    );
  }
}

Future<_Unified> _open(WidgetTester tester, _Unified be) async {
  await loginAs(
    tester,
    'admin@demo.vn',
    overrides: [
      catalogUseRemoteProvider.overrideWithValue(true),
      catalogRepositoryProvider.overrideWithValue(
        CatalogRemoteRepository(fakeDio(be.backend)),
      ),
    ],
  );
  await tester.tap(find.byKey(const Key('nav_products')));
  await tester.pumpAndSettle();
  return be;
}

void main() {
  testWidgets('M-30 BE thật: không banner mẫu, cuộn tới cuối tải trang sau', (
    tester,
  ) async {
    final be = await _open(tester, _Unified());

    expect(find.byType(SoMockBanner), findsNothing);
    expect(find.byKey(const Key('product_1')), findsOneWidget);
    expect(be.listCalls.single.queryParameters, {'page': 0, 'size': 20});

    await tester.scrollUntilVisible(
      find.byKey(const Key('product_25')),
      300,
      scrollable: find.byType(Scrollable).hitTestable().last,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product_25')), findsOneWidget);
    expect(be.listCalls.map((r) => r.queryParameters['page']), [0, 1]);

    // Hết trang: cuộn tiếp không gọi thêm.
    await tester.drag(
      find.byType(Scrollable).hitTestable().last,
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(be.listCalls, hasLength(2));
  });

  testWidgets('M-30: tìm gửi search lên BE sau khi ngừng gõ', (tester) async {
    final be = await _open(tester, _Unified());

    await tester.tap(find.byKey(const Key('products_search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('products_search_field')),
      'phẩm 1',
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(
      find.byKey(const Key('products_search_field')),
      'phẩm 12',
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(be.listCalls, hasLength(1));

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(be.listCalls, hasLength(2));
    expect(be.listCalls.last.queryParameters['search'], 'phẩm 12');
    expect(find.byKey(const Key('product_12')), findsOneWidget);
    expect(find.byKey(const Key('product_1')), findsNothing);
  });

  testWidgets('M-30: lỗi trang đầu → Thử lại', (tester) async {
    await _open(tester, _Unified(failFirst: true));

    expect(find.text('Không tải được sản phẩm'), findsOneWidget);
    expect(find.text('Máy chủ bận'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product_1')), findsOneWidget);
  });

  testWidgets('M-30: danh sách rỗng', (tester) async {
    await _open(tester, _Unified(total: 0));
    expect(find.text('Chưa có sản phẩm'), findsOneWidget);
  });

  testWidgets('M-30 vừa 360dp', (tester) async {
    useNarrowPhone(tester);
    await _open(tester, _Unified(total: 3));
    await tester.drag(
      find.byType(Scrollable).hitTestable().last,
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

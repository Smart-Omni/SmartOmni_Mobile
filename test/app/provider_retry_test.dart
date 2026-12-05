import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smartomni_mobile/app/router/routes.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/network/api_response.dart';
import 'package:smartomni_mobile/features/products/data/catalog_repositories.dart';
import 'package:smartomni_mobile/features/products/domain/catalog.dart';
import 'package:smartomni_mobile/features/products/presentation/catalog_providers.dart';

import '../helpers/test_app.dart';

/// Chi tiết sản phẩm (không có trong danh sách) luôn lỗi.
class _DetailFails extends CatalogMockRepository {
  var detailCalls = 0;

  @override
  Future<PageResult<UnifiedProduct>> listUnified({
    int page = 0,
    int size = 20,
    String? search,
  }) async => const PageResult(
    items: [],
    page: 0,
    size: 20,
    totalElements: 0,
    totalPages: 0,
  );

  @override
  Future<UnifiedProduct> getUnified(int id) async {
    detailCalls++;
    throw Exception('mất mạng');
  }
}

void main() {
  // Mặc định Riverpod 3 tự thử lại provider lỗi ~38 giây (màn vẫn skeleton).
  // App tắt việc này ở ProviderScope: lỗi hiện ngay, gọi đúng một lần.
  testWidgets('M-31 hiện lỗi ngay, không tự thử lại', (tester) async {
    final repo = _DetailFails();
    await loginAs(
      tester,
      'staff@demo.vn',
      tallView: true,
      overrides: [catalogRepositoryProvider.overrideWithValue(repo)],
    );
    unawaited(
      GoRouter.of(
        tester.element(find.byType(SoBottomNav)),
      ).push(Routes.merchantProductDetail(1)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Không tải được sản phẩm'), findsOneWidget);
    expect(find.byType(SoSkeleton), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    expect(repo.detailCalls, 1);
  });
}

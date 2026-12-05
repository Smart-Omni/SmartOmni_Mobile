import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/inventory/domain/inventory_item.dart';
import 'package:smartomni_mobile/features/products/data/catalog_repositories.dart';
import 'package:smartomni_mobile/features/products/domain/catalog.dart';

import '../helpers/fake_backend.dart';

/// `UnifiedProductDto` như BE trả.
Map<String, Object?> unifiedJson(
  int id,
  String name, {
  List<Map<String, Object?>>? skus,
  String? imageUrl,
}) => {
  'id': id,
  'name': name,
  'description': 'Mô tả $name',
  'status': 'ACTIVE',
  'category': 'Áo',
  'imageUrl': imageUrl,
  'shopeeProductUrl': 'https://shopee.vn/p-$id',
  'tiktokProductUrl': null,
  'skus':
      skus ??
      [
        {
          'id': id * 10 + 1,
          'skuCode': 'SKU-$id-A',
          'variantName': 'Đỏ',
          'basePrice': 159000,
          'costPrice': null,
          'availableQuantity': 12,
          'shopeeMapping': {
            'id': 9,
            'platform': 'SHOPEE',
            'platformItemId': 22900,
            'externalSkuId': '501',
            'sellerSku': 'SKU-$id-A',
            'platformPrice': '165000.00',
            'currency': 'VND',
            'externalStatus': 'NORMAL',
            'lastSyncedAt': '2026-12-01T08:00:00Z',
            'productUrl': 'https://shopee.vn/p-$id',
          },
          'tiktokMapping': null,
          'suggestedMapping': null,
        },
      ],
};

Map<String, Object?> pageJson(
  List<Object?> content, {
  int number = 0,
  int totalPages = 1,
}) => ok({
  'content': content,
  'number': number,
  'size': 20,
  'totalElements': content.length,
  'totalPages': totalPages,
});

Map<String, Object?> importReportJson({
  int runId = 7,
  String status = 'completed',
  String startedAt = '2026-12-01T08:00:00Z',
}) => {
  'runId': runId,
  'status': status,
  'startedAt': startedAt,
  'finishedAt': null,
  'counters': {
    'pages': 1,
    'productsSeen': 10,
    'productsCreated': 3,
    'productsUpdated': 6,
    'productsSkipped': 0,
    'productsFailed': 1,
    'skusCreated': 4,
    'skusLinked': 8,
    'skusConflicted': 0,
    'skusUnmatched': 0,
  },
  'skuLimit': 100,
  'skuLimitReached': false,
  'errorMessage': null,
  'items': [
    {
      'externalProductId': '1',
      'externalSkuId': null,
      'outcome': 'failed',
      'message': 'boom',
    },
  ],
  'itemsOmitted': 3,
};

void main() {
  group('parse', () {
    test('UnifiedProduct: số dạng chuỗi, field null, mapping theo sàn', () {
      final p = UnifiedProduct.fromJson(
        unifiedJson(
          1,
          'Áo',
          skus: [
            {
              'id': '11',
              'skuCode': 'A',
              'basePrice': '159000',
              'costPrice': '80000.5',
              'availableQuantity': '3',
              'shopeeMapping': null,
              'tiktokMapping': {'platformPrice': 150000},
            },
            {'id': 12, 'skuCode': 'B', 'basePrice': 199000},
          ],
        ),
      );
      expect(p.skus.first.id, 11);
      expect(p.skus.first.costPrice, 80000.5);
      expect(p.skus.first.availableQuantity, 3);
      expect(p.skus.first.shopeeMapping, isNull);
      // Không có `platform` trong JSON: lấy theo trường chứa nó.
      expect(p.skus.first.tiktokMapping?.platform, Platform.tiktokShop);
      expect(p.skus.last.costPrice, isNull);
      expect(p.skus.last.availableQuantity, 0);
      expect(p.minPrice, 159000);
      expect(p.maxPrice, 199000);
      expect(p.totalAvailable, 3);
      expect(p.stockLevel, StockLevel.low);
      expect(p.linkedPlatforms, [Platform.shopee, Platform.tiktokShop]);
      expect(p.imageUrl, isNull);
    });

    test('UnifiedProduct: thiếu hết field vẫn không lỗi', () {
      final p = UnifiedProduct.fromJson(const {});
      expect(p.id, 0);
      expect(p.name, '');
      expect(p.skus, isEmpty);
      expect(p.minPrice, isNull);
      expect(p.stockLevel, isNull);
      expect(p.linkedPlatforms, isEmpty);
    });

    test('MarketplaceMapping đọc đủ trường', () {
      final m = UnifiedProduct.fromJson(
        unifiedJson(1, 'Áo'),
      ).skus.single.shopeeMapping!;
      expect(m.platformItemId, '22900');
      expect(m.platformPrice, 165000);
      expect(m.externalStatus, 'NORMAL');
      expect(m.lastSyncedAt, DateTime.utc(2026, 12, 1, 8).toLocal());
    });

    test('ImportRun: trạng thái chữ thường, counters, items', () {
      final run = ImportRun.fromJson(importReportJson(), Platform.shopee);
      expect(run.status, ImportRunStatus.completed);
      expect(run.counters.productsCreated, 3);
      expect(run.counters.productsFailed, 1);
      expect(run.items.single.message, 'boom');
      expect(run.itemsOmitted, 3);
      expect(run.hitSkuLimit, isFalse);
      expect(
        ImportRun.fromJson(
          importReportJson(status: 'stopped_sku_limit'),
          Platform.shopee,
        ).hitSkuLimit,
        isTrue,
      );
      expect(
        ImportRunStatus.fromBackend('COMPLETED_WITH_ERRORS'),
        ImportRunStatus.completedWithErrors,
      );
      expect(ImportRunStatus.fromBackend('???'), ImportRunStatus.unknown);
    });

    test('TiktokAutoImportReport: STOPPED_SKU_LIMIT', () {
      final r = TiktokAutoImportReport.fromJson(const {
        'importedCount': '2',
        'linkedExistingCount': 1,
        'skippedCount': 4,
        'status': 'STOPPED_SKU_LIMIT',
      });
      expect(r.importedCount, 2);
      expect(r.hitSkuLimit, isTrue);
    });

    test('mergeImportRuns: mới nhất trước, không có giờ thì cuối', () {
      final runs = mergeImportRuns([
        ImportRun.fromJson(
          importReportJson(runId: 1, startedAt: '2026-12-01T08:00:00Z'),
          Platform.shopee,
        ),
        const ImportRun(
          runId: 9,
          platform: Platform.tiktokShop,
          status: ImportRunStatus.failed,
        ),
        ImportRun.fromJson(
          importReportJson(runId: 2, startedAt: '2026-12-03T08:00:00Z'),
          Platform.tiktokShop,
        ),
      ]);
      expect([for (final r in runs) r.runId], [2, 1, 9]);
    });
  });

  group('CatalogRemoteRepository', () {
    test('listUnified gửi page, size, search (bỏ search rỗng)', () async {
      final backend = FakeBackend(
        (o) async => (200, pageJson([unifiedJson(1, 'Áo')], totalPages: 3)),
      );
      final repo = CatalogRemoteRepository(fakeDio(backend));

      final page = await repo.listUnified(page: 1, search: '  áo ');
      expect(page.items.single.name, 'Áo');
      expect(page.hasMore, isTrue);
      final req = backend.requests.single;
      expect(req.path, ApiPaths.productsUnified);
      expect(req.queryParameters, {'page': 1, 'size': 20, 'search': 'áo'});

      await repo.listUnified(search: '   ');
      expect(backend.requests.last.queryParameters, {'page': 0, 'size': 20});
    });

    test('listUnified lỗi BE → ApiException mang message của BE', () async {
      final backend = FakeBackend(
        (o) async => (403, apiError('Không có quyền')),
      );
      await expectLater(
        CatalogRemoteRepository(fakeDio(backend)).listUnified(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Không có quyền',
          ),
        ),
      );
    });

    test('getUnified đi qua các trang tới khi thấy', () async {
      final backend = FakeBackend((o) async {
        final page = o.queryParameters['page'] as int;
        return (
          200,
          pageJson(
            [unifiedJson(page == 0 ? 1 : 2, 'P')],
            number: page,
            totalPages: 2,
          ),
        );
      });
      final p = await CatalogRemoteRepository(fakeDio(backend)).getUnified(2);
      expect(p.id, 2);
      expect(backend.requests.length, 2);
      await expectLater(
        CatalogRemoteRepository(fakeDio(backend)).getUnified(99),
        throwsA(isA<ApiException>()),
      );
    });

    test('updateCostPrice: PATCH { costPrice }, null để xóa', () async {
      final backend = FakeBackend((o) async {
        final body = o.data as Map<String, Object?>;
        return (200, ok({'id': 5, 'costPrice': body['costPrice']}));
      });
      final repo = CatalogRemoteRepository(fakeDio(backend));

      expect(await repo.updateCostPrice(5, 82000), 82000);
      final req = backend.requests.single;
      expect(req.method, 'PATCH');
      expect(req.path, ApiPaths.skuCostPrice(5));
      expect(req.data, {'costPrice': 82000.0});

      expect(await repo.updateCostPrice(5, null), isNull);
      expect(backend.requests.last.data, {'costPrice': null});
    });

    test('syncShopee / syncTiktok gọi đúng endpoint', () async {
      final backend = FakeBackend(
        (o) async => switch (o.path) {
          ApiPaths.shopeeProductImport => (200, ok(importReportJson())),
          ApiPaths.tiktokAutoImport => (
            200,
            ok({
              'shopId': '1',
              'importedCount': 2,
              'linkedExistingCount': 3,
              'skippedCount': 1,
              'status': 'COMPLETED',
            }),
          ),
          _ => (404, apiError('?')),
        },
      );
      final repo = CatalogRemoteRepository(fakeDio(backend));

      final run = await repo.syncShopee();
      expect(run.platform, Platform.shopee);
      expect(run.counters.productsCreated, 3);
      expect(backend.requests.last.method, 'POST');

      final report = await repo.syncTiktok();
      expect(report.linkedExistingCount, 3);
      expect(backend.requests.last.path, ApiPaths.tiktokAutoImport);
      expect(backend.requests.last.method, 'POST');
    });

    test('đồng bộ: 504/502/hết giờ chờ → SyncStillRunning, lỗi khác vẫn '
        'là ApiException; chờ tối đa 70s', () async {
      Object? reply;
      final backend = FakeBackend((o) async {
        expect(o.receiveTimeout, const Duration(seconds: 70));
        if (reply == 'timeout') {
          throw DioException(
            requestOptions: o,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return reply! as (int, Object?);
      });
      final repo = CatalogRemoteRepository(fakeDio(backend));

      reply = (504, '<html>504 Gateway Time-out</html>');
      await expectLater(
        repo.syncShopee(),
        throwsA(
          isA<SyncStillRunning>().having(
            (e) => e.platform,
            'platform',
            Platform.shopee,
          ),
        ),
      );
      reply = (502, '<html>502 Bad Gateway</html>');
      await expectLater(
        repo.syncTiktok(),
        throwsA(
          isA<SyncStillRunning>().having(
            (e) => e.platform,
            'platform',
            Platform.tiktokShop,
          ),
        ),
      );
      reply = 'timeout';
      await expectLater(repo.syncShopee(), throwsA(isA<SyncStillRunning>()));
      reply = (500, apiError('Lỗi máy chủ'));
      await expectLater(repo.syncShopee(), throwsA(isA<ApiException>()));
    });

    test('importRuns gộp 2 sàn, một sàn lỗi vẫn trả sàn kia', () async {
      var tiktokFails = false;
      final backend = FakeBackend((o) async {
        expect(o.queryParameters['limit'], 10);
        return switch (o.path) {
          ApiPaths.shopeeImportRuns => (
            200,
            ok([importReportJson(runId: 1, startedAt: '2026-12-01T08:00:00Z')]),
          ),
          ApiPaths.tiktokImportRuns =>
            tiktokFails
                ? (400, apiError('Chưa kết nối TikTok'))
                : (
                    200,
                    ok([
                      importReportJson(
                        runId: 2,
                        startedAt: '2026-12-02T08:00:00Z',
                      ),
                    ]),
                  ),
          _ => (404, apiError('?')),
        };
      });
      final repo = CatalogRemoteRepository(fakeDio(backend));

      final runs = await repo.importRuns();
      expect(
        [for (final r in runs) (r.runId, r.platform)],
        [(2, Platform.tiktokShop), (1, Platform.shopee)],
      );

      tiktokFails = true;
      expect((await repo.importRuns()).single.platform, Platform.shopee);
    });

    test('importRuns: cả hai sàn lỗi thì báo lỗi', () async {
      final backend = FakeBackend((o) async => (500, apiError('Lỗi')));
      await expectLater(
        CatalogRemoteRepository(fakeDio(backend)).importRuns(),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('CatalogMockRepository', () {
    setUp(() => MockDelay.enabled = false);

    test('không có sản phẩm ẩn, có ảnh asset, tìm theo tên/mã', () async {
      final repo = CatalogMockRepository();
      final all = await repo.listUnified();
      expect(all.items.map((p) => p.id), isNot(contains(5)));
      expect(all.items.where((p) => p.imageUrl != null), isNotEmpty);
      expect((await repo.listUnified(search: 'qj-slim')).items.single.id, 2);
      expect((await repo.listUnified(search: 'ao thun')).items.single.id, 1);
    });

    test('phân trang', () async {
      final repo = CatalogMockRepository();
      final first = await repo.listUnified(size: 3);
      expect(first.items.length, 3);
      expect(first.hasMore, isTrue);
      final second = await repo.listUnified(page: 1, size: 3);
      expect(second.items.length, 1);
      expect(second.hasMore, isFalse);
    });

    test('sửa giá vốn và đồng bộ ghi vào lịch sử', () async {
      final repo = CatalogMockRepository();
      await repo.updateCostPrice(103, 90000);
      final p = await repo.getUnified(1);
      expect(p.skus.firstWhere((s) => s.id == 103).costPrice, 90000);

      final before = (await repo.importRuns()).length;
      await repo.syncShopee();
      final runs = await repo.importRuns();
      expect(runs.length, before + 1);
      expect(runs.first.platform, Platform.shopee);
    });
  });
}

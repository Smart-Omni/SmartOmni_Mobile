import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/network/api_response.dart';
import 'package:smartomni_mobile/features/marketplace/domain/marketplace_connection.dart';
import 'package:smartomni_mobile/features/marketplace/presentation/marketplace_providers.dart';
import 'package:smartomni_mobile/features/marketplace/presentation/marketplace_screen.dart';
import 'package:smartomni_mobile/features/products/data/catalog_repositories.dart';
import 'package:smartomni_mobile/features/products/domain/catalog.dart';
import 'package:smartomni_mobile/features/products/presentation/catalog_providers.dart';

import '../helpers/test_app.dart';

/// Mock ghi lại lời gọi; [shopeeGate] giữ đồng bộ Shopee chạy tới khi
/// complete để thấy trạng thái "đang đồng bộ".
class _Repo extends CatalogMockRepository {
  _Repo({this.shopee, this.tiktok, this.shopeeError});

  final ImportRun? shopee;
  final TiktokAutoImportReport? tiktok;
  final Object? shopeeError;
  Completer<void>? shopeeGate;
  var shopeeCalls = 0;
  var tiktokCalls = 0;
  var listCalls = 0;

  @override
  Future<PageResult<UnifiedProduct>> listUnified({
    int page = 0,
    int size = 20,
    String? search,
  }) {
    listCalls++;
    return super.listUnified(page: page, size: size, search: search);
  }

  @override
  Future<ImportRun> syncShopee() async {
    shopeeCalls++;
    await shopeeGate?.future;
    if (shopeeError case final e?) throw e;
    return shopee ?? await super.syncShopee();
  }

  @override
  Future<TiktokAutoImportReport> syncTiktok() async {
    tiktokCalls++;
    return tiktok ?? await super.syncTiktok();
  }
}

MarketplaceConnection _conn(Platform p, ConnectionStatus s) =>
    MarketplaceConnection(
      id: p.index,
      platform: p,
      status: s,
      shopName: 'Shop ${p.label}',
    );

Future<_Repo> _openSheet(
  WidgetTester tester, {
  _Repo? repo,
  String email = 'admin@demo.vn',
  List<MarketplaceConnection>? connections,
}) async {
  final r = repo ?? _Repo();
  await loginAs(
    tester,
    email,
    tallView: true,
    overrides: [
      catalogRepositoryProvider.overrideWithValue(r),
      if (connections != null)
        connectionsProvider.overrideWith((ref) async => connections),
    ],
  );
  await tester.tap(find.byKey(const Key('nav_products')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('products_sync')));
  await tester.pumpAndSettle();
  expect(find.text('Đồng bộ từ sàn'), findsWidgets);
  return r;
}

Finder _row(Platform p) => find.byKey(Key('sync_row_${p.name}'));

SoButton _syncButton(WidgetTester tester, Platform p) =>
    tester.widget<SoButton>(find.byKey(Key('sync_${p.name}')));

void main() {
  testWidgets('trạng thái kết nối: Shopee bật, TikTok lỗi thì mờ + link T-10', (
    tester,
  ) async {
    await _openSheet(tester);

    // Mock: Shopee đã kết nối, TikTok lỗi kết nối.
    expect(
      find.descendant(
        of: _row(Platform.shopee),
        matching: find.text('Shop Demo Official'),
      ),
      findsOneWidget,
    );
    expect(_syncButton(tester, Platform.shopee).onPressed, isNotNull);
    expect(
      find.descendant(
        of: _row(Platform.tiktokShop),
        matching: find.text('Cần kết nối lại'),
      ),
      findsOneWidget,
    );
    expect(_syncButton(tester, Platform.tiktokShop).onPressed, isNull);

    await tester.tap(find.byKey(const Key('sync_connect_tiktokShop')));
    await tester.pumpAndSettle();
    expect(find.byType(MarketplaceScreen), findsOneWidget);
  });

  testWidgets('nhân viên không thấy lối sang Kết nối sàn', (tester) async {
    await _openSheet(
      tester,
      email: 'staff@demo.vn',
      connections: [_conn(Platform.shopee, ConnectionStatus.connected)],
    );
    expect(
      find.descendant(
        of: _row(Platform.tiktokShop),
        matching: find.text('Chưa kết nối'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('sync_connect_tiktokShop')), findsNothing);
  });

  testWidgets('Shopee: đang đồng bộ thì khóa nút, xong hiện số liệu và tải '
      'lại danh sách', (tester) async {
    final repo = _Repo()..shopeeGate = Completer<void>();
    await _openSheet(
      tester,
      repo: repo,
      connections: [
        _conn(Platform.shopee, ConnectionStatus.connected),
        _conn(Platform.tiktokShop, ConnectionStatus.connected),
      ],
    );
    final listBefore = repo.listCalls;

    await tester.tap(find.byKey(const Key('sync_shopee')));
    await tester.pump();
    expect(_syncButton(tester, Platform.shopee).loading, isTrue);
    expect(_syncButton(tester, Platform.tiktokShop).onPressed, isNull);
    await tester.tap(find.byKey(const Key('sync_shopee')));
    await tester.pump();
    expect(repo.shopeeCalls, 1);

    repo.shopeeGate!.complete();
    await tester.pumpAndSettle();
    expect(
      find.text('Đã đồng bộ: 0 sản phẩm mới, 4 cập nhật, 0 lỗi'),
      findsOneWidget,
    );
    expect(repo.listCalls, greaterThan(listBefore));
    expect(_syncButton(tester, Platform.tiktokShop).onPressed, isNotNull);
  });

  testWidgets('TikTok: hiện số nhập/liên kết/bỏ qua và chạm giới hạn SKU', (
    tester,
  ) async {
    final repo = _Repo(
      tiktok: const TiktokAutoImportReport(
        importedCount: 3,
        linkedExistingCount: 2,
        skippedCount: 7,
        status: 'STOPPED_SKU_LIMIT',
      ),
    );
    await _openSheet(
      tester,
      repo: repo,
      connections: [_conn(Platform.tiktokShop, ConnectionStatus.connected)],
    );
    expect(_syncButton(tester, Platform.shopee).onPressed, isNull);

    await tester.tap(find.byKey(const Key('sync_tiktokShop')));
    await tester.pumpAndSettle();
    expect(repo.tiktokCalls, 1);
    expect(find.text('Đã nhập 3, liên kết 2, bỏ qua 7'), findsOneWidget);
    expect(find.text('Đã chạm giới hạn SKU của gói'), findsOneWidget);
  });

  testWidgets('Shopee skuLimitReached cũng báo giới hạn SKU', (tester) async {
    await _openSheet(
      tester,
      repo: _Repo(
        shopee: const ImportRun(
          runId: 9,
          platform: Platform.shopee,
          status: ImportRunStatus.completed,
          counters: ImportCounters(productsCreated: 5),
          skuLimitReached: true,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('sync_shopee')));
    await tester.pumpAndSettle();
    expect(
      find.text('Đã đồng bộ: 5 sản phẩm mới, 0 cập nhật, 0 lỗi'),
      findsOneWidget,
    );
    expect(find.text('Đã chạm giới hạn SKU của gói'), findsOneWidget);
  });

  testWidgets('lỗi: hiện message của BE (lỗi gọi API hoặc run failed)', (
    tester,
  ) async {
    await _openSheet(
      tester,
      repo: _Repo(
        shopeeError: const ApiException(
          type: ApiErrorType.unknown,
          message: 'Shopee đang bảo trì',
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('sync_shopee')));
    await tester.pumpAndSettle();
    expect(find.text('Đồng bộ chưa thành công'), findsOneWidget);
    expect(find.text('Shopee đang bảo trì'), findsOneWidget);
  });

  testWidgets('gateway cắt (504/timeout): báo trung tính, tải lại sau 10s, '
      'khóa nút sàn đó 2 phút', (tester) async {
    final repo = _Repo(shopeeError: const SyncStillRunning(Platform.shopee));
    await _openSheet(
      tester,
      repo: repo,
      connections: [
        _conn(Platform.shopee, ConnectionStatus.connected),
        _conn(Platform.tiktokShop, ConnectionStatus.connected),
      ],
    );
    final listBefore = repo.listCalls;

    await tester.tap(find.byKey(const Key('sync_shopee')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('sync_still_running')), findsOneWidget);
    expect(find.text('Máy chủ vẫn đang đồng bộ.'), findsOneWidget);
    expect(find.text('Đồng bộ chưa thành công'), findsNothing);
    expect(_syncButton(tester, Platform.shopee).label, 'Đang đồng bộ…');
    expect(_syncButton(tester, Platform.shopee).onPressed, isNull);
    // Sàn kia vẫn đồng bộ được.
    expect(_syncButton(tester, Platform.tiktokShop).onPressed, isNotNull);
    expect(repo.listCalls, listBefore);

    // Đóng sheet: khóa vẫn giữ (provider sống tới hết 2 phút).
    await tester.tap(find.byKey(const Key('sync_close')));
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(repo.listCalls, greaterThan(listBefore));
    await tester.tap(find.byKey(const Key('products_sync')));
    await tester.pumpAndSettle();
    expect(_syncButton(tester, Platform.shopee).onPressed, isNull);

    await tester.pump(const Duration(minutes: 2));
    await tester.pumpAndSettle();
    expect(_syncButton(tester, Platform.shopee).onPressed, isNotNull);
    expect(_syncButton(tester, Platform.shopee).label, 'Đồng bộ');
    expect(repo.shopeeCalls, 1);
  });

  testWidgets('đồng bộ TikTok xong: Lịch sử có ghi chú và dòng "TikTok Shop '
      '· vừa xong" (auto-import không có trong import-runs)', (tester) async {
    await _openSheet(
      tester,
      repo: _Repo(
        tiktok: const TiktokAutoImportReport(
          importedCount: 2,
          linkedExistingCount: 7,
          skippedCount: 1,
          status: 'COMPLETED',
        ),
      ),
      connections: [
        _conn(Platform.shopee, ConnectionStatus.connected),
        _conn(Platform.tiktokShop, ConnectionStatus.connected),
      ],
    );
    await tester.tap(find.byKey(const Key('sync_open_history')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('runs_tiktok_note')), findsOneWidget);
    expect(find.byKey(const Key('run_tiktok_last')), findsNothing);

    await tester.tap(find.byKey(const Key('so_app_bar_leading')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('products_sync')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sync_tiktokShop')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sync_open_history')));
    await tester.pumpAndSettle();

    final last = find.byKey(const Key('run_tiktok_last'));
    expect(last, findsOneWidget);
    expect(
      find.descendant(of: last, matching: find.text('TikTok Shop · vừa xong')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: last,
        matching: find.text('Đã nhập 2, liên kết 7, bỏ qua 1'),
      ),
      findsOneWidget,
    );
    // Đứng đầu, trên các lần trong import-runs.
    expect(
      tester.getTopLeft(last).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('run_shopee_2'))).dy),
    );
  });

  testWidgets('run trả failed kèm errorMessage', (tester) async {
    await _openSheet(
      tester,
      repo: _Repo(
        shopee: const ImportRun(
          runId: 9,
          platform: Platform.shopee,
          status: ImportRunStatus.failed,
          errorMessage: 'Access token expired',
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('sync_shopee')));
    await tester.pumpAndSettle();
    expect(find.text('Access token expired'), findsOneWidget);
  });

  testWidgets('sheet vừa 360dp', (tester) async {
    useNarrowPhone(tester);
    await loginAs(tester, 'admin@demo.vn');
    await tester.tap(find.byKey(const Key('nav_products')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('products_sync')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sync_shopee')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

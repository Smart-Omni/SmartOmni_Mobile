import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/models/platform.dart';
import '../../../core/network/api_client.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/catalog_repositories.dart';
import '../domain/catalog.dart';
import '../domain/catalog_repository.dart';

/// `false`: M-30/M-31 là dữ liệu mẫu, màn hiện `SoMockBanner`.
final catalogUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.catalog),
);

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return ref.watch(catalogUseRemoteProvider)
      ? CatalogRemoteRepository(ref.watch(dioProvider))
      : CatalogMockRepository();
});

/// Trạng thái danh sách M-30: các trang đã tải theo [search].
class CatalogListState {
  const CatalogListState({
    this.items = const [],
    this.search = '',
    this.loading = true,
    this.loadingMore = false,
    this.hasMore = false,
    this.nextPage = 0,
    this.error,
    this.moreError,
  });

  final List<UnifiedProduct> items;
  final String search;

  /// Đang tải trang đầu (hiện skeleton).
  final bool loading;
  final bool loadingMore;
  final bool hasMore;
  final int nextPage;

  /// Lỗi trang đầu (thay danh sách bằng trạng thái lỗi).
  final Object? error;

  /// Lỗi khi tải thêm (giữ danh sách, hiện "Thử lại" ở cuối).
  final Object? moreError;

  CatalogListState copyWith({
    List<UnifiedProduct>? items,
    bool? loading,
    bool? loadingMore,
    bool? hasMore,
    int? nextPage,
    Object? error,
    Object? moreError,
  }) => CatalogListState(
    items: items ?? this.items,
    search: search,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    hasMore: hasMore ?? this.hasMore,
    nextPage: nextPage ?? this.nextPage,
    error: error,
    moreError: moreError,
  );
}

/// Danh sách sản phẩm M-30: tìm trên BE, cuộn vô hạn, kéo để tải lại.
class CatalogListNotifier extends Notifier<CatalogListState> {
  static const pageSize = 20;

  /// Tăng mỗi lần tải lại / đổi từ khóa: kết quả cũ về muộn thì bỏ.
  int _generation = 0;

  @override
  CatalogListState build() {
    ref.watch(catalogRepositoryProvider);
    Future.microtask(_loadFirst);
    return const CatalogListState();
  }

  CatalogRepository get _repo => ref.read(catalogRepositoryProvider);

  Future<void> _loadFirst() async {
    final gen = ++_generation;
    final search = state.search;
    try {
      final page = await _repo.listUnified(size: pageSize, search: search);
      if (!ref.mounted || gen != _generation) return;
      state = CatalogListState(
        items: page.items,
        search: search,
        loading: false,
        hasMore: page.hasMore,
        nextPage: page.page + 1,
      );
    } catch (e) {
      if (!ref.mounted || gen != _generation) return;
      state = CatalogListState(search: search, loading: false, error: e);
    }
  }

  /// Kéo để tải lại: tải lại trang đầu, giữ từ khóa.
  Future<void> refresh() => _loadFirst();

  /// Đổi từ khóa (đã debounce ở màn): xóa danh sách, tải trang đầu.
  Future<void> setSearch(String search) {
    final q = search.trim();
    if (q == state.search && !state.loading && state.error == null) {
      return Future.value();
    }
    state = CatalogListState(search: q);
    return _loadFirst();
  }

  Future<void> loadMore() async {
    final s = state;
    if (s.loading || s.loadingMore || !s.hasMore || s.error != null) return;
    final gen = _generation;
    state = s.copyWith(loadingMore: true);
    try {
      final page = await _repo.listUnified(
        page: s.nextPage,
        size: pageSize,
        search: s.search,
      );
      if (!ref.mounted || gen != _generation) return;
      // Sản phẩm mới chen vào đầu làm trang lệch: bỏ mục đã có.
      final seen = {for (final p in state.items) p.id};
      state = state.copyWith(
        items: [
          ...state.items,
          for (final p in page.items)
            if (!seen.contains(p.id)) p,
        ],
        loadingMore: false,
        hasMore: page.hasMore,
        nextPage: page.page + 1,
      );
    } catch (e) {
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(loadingMore: false, moreError: e);
    }
  }

  /// Cập nhật giá vốn của SKU [skuId] trong danh sách đã tải.
  void patchSkuCost(int skuId, double? costPrice) {
    state = state.copyWith(
      items: [
        for (final p in state.items)
          p.skus.any((s) => s.id == skuId)
              ? p.withSkuCost(skuId, costPrice)
              : p,
      ],
      moreError: state.moreError,
    );
  }
}

final catalogListProvider =
    NotifierProvider.autoDispose<CatalogListNotifier, CatalogListState>(
      CatalogListNotifier.new,
    );

/// Sản phẩm cho M-31: lấy từ danh sách M-30 đã tải (sửa giá vốn cập nhật
/// ngay), chưa có thì hỏi BE.
final catalogProductProvider = FutureProvider.autoDispose
    .family<UnifiedProduct, int>((ref, id) async {
      final cached = ref.watch(
        catalogListProvider.select(
          (s) => s.items.where((p) => p.id == id).firstOrNull,
        ),
      );
      if (cached != null) return cached;
      return ref.watch(catalogRepositoryProvider).getUnified(id);
    });

/// Trạng thái đồng bộ của một sàn trong sheet "Đồng bộ từ sàn".
class PlatformSyncState {
  const PlatformSyncState({
    this.running = false,
    this.stillRunning = false,
    this.locked = false,
    this.shopeeRun,
    this.tiktokReport,
    this.error,
  });

  /// Đang chờ phản hồi của lần đồng bộ.
  final bool running;

  /// Gateway cắt kết nối (504/timeout) nhưng BE vẫn chạy: báo trung tính.
  final bool stillRunning;

  /// Tạm khóa nút sau [stillRunning] để không chạy trùng.
  final bool locked;

  /// Kết quả gần nhất (Shopee) — kể cả lần BE trả `failed` trong ImportReport.
  final ImportRun? shopeeRun;
  final TiktokAutoImportReport? tiktokReport;

  /// Lỗi gọi API (message của BE).
  final Object? error;

  PlatformSyncState unlocked() =>
      PlatformSyncState(stillRunning: stillRunning, shopeeRun: shopeeRun);
}

/// Đồng bộ sản phẩm từ sàn, mỗi lúc một sàn (không bấm lặp). Xong thì tải
/// lại M-30 và lịch sử đồng bộ. Giữ sống tới khi đồng bộ xong dù sheet đã
/// đóng.
///
/// Nginx production cắt request sau 60s ([SyncStillRunning]) trong khi BE
/// vẫn đồng bộ: báo trung tính, tải lại danh sách sau [reloadDelay], khóa nút
/// của sàn đó trong [lockDuration].
class CatalogSyncNotifier extends Notifier<Map<Platform, PlatformSyncState>> {
  static const reloadDelay = Duration(seconds: 10);
  static const lockDuration = Duration(minutes: 2);

  final _timers = <Timer>[];

  @override
  Map<Platform, PlatformSyncState> build() {
    ref.onDispose(() {
      for (final t in _timers) {
        t.cancel();
      }
    });
    return const {};
  }

  bool get busy => state.values.any((s) => s.running);

  /// Giờ hiện tại (test thay được).
  DateTime Function() clock = DateTime.now;

  void _reload() {
    ref.invalidate(importRunsProvider);
    // Giữ từ khóa đang tìm, danh sách cũ hiện tới khi có dữ liệu mới.
    unawaited(ref.read(catalogListProvider.notifier).refresh());
  }

  Future<void> sync(Platform platform) async {
    if (busy || (state[platform]?.locked ?? false)) return;
    final keep = ref.keepAlive();
    state = {...state, platform: const PlatformSyncState(running: true)};
    final repo = ref.read(catalogRepositoryProvider);
    PlatformSyncState result;
    try {
      result = switch (platform) {
        Platform.shopee => PlatformSyncState(
          shopeeRun: await repo.syncShopee(),
        ),
        Platform.tiktokShop => PlatformSyncState(
          tiktokReport: await repo.syncTiktok(),
        ),
      };
    } on SyncStillRunning {
      result = const PlatformSyncState(stillRunning: true, locked: true);
    } catch (e) {
      result = PlatformSyncState(error: e);
    }
    if (ref.mounted) {
      state = {...state, platform: result};
      if (result.stillRunning) {
        _scheduleAfterTimeout(platform);
      } else if (result.error == null) {
        if (result.tiktokReport case final report?) {
          ref.read(lastTiktokSyncProvider.notifier).record(report, clock());
        }
        _reload();
      }
    }
    keep.close();
  }

  void _scheduleAfterTimeout(Platform platform) {
    final lock = ref.keepAlive();
    _timers
      ..add(
        Timer(reloadDelay, () {
          if (ref.mounted) _reload();
        }),
      )
      ..add(
        Timer(lockDuration, () {
          if (ref.mounted) {
            final s = state[platform];
            if (s != null) state = {...state, platform: s.unlocked()};
            _reload();
          }
          lock.close();
        }),
      );
  }
}

final catalogSyncProvider =
    NotifierProvider.autoDispose<
      CatalogSyncNotifier,
      Map<Platform, PlatformSyncState>
    >(CatalogSyncNotifier.new);

/// Lần đồng bộ TikTok gần nhất (nút Đồng bộ, `auto-import`) trong phiên
/// đăng nhập. BE không ghi `auto-import` vào `import-runs`, nên Lịch sử đồng
/// bộ hiện nó riêng ở đầu danh sách. Đổi phiên (đăng xuất, đăng nhập lại) thì
/// mất.
typedef LastTiktokSync = ({TiktokAutoImportReport report, DateTime at});

class LastTiktokSyncNotifier extends Notifier<LastTiktokSync?> {
  @override
  LastTiktokSync? build() {
    ref
      ..watch(currentSessionProvider)
      ..watch(catalogRepositoryProvider);
    return null;
  }

  void record(TiktokAutoImportReport report, DateTime at) =>
      state = (report: report, at: at);
}

final lastTiktokSyncProvider =
    NotifierProvider<LastTiktokSyncNotifier, LastTiktokSync?>(
      LastTiktokSyncNotifier.new,
    );

/// Lịch sử đồng bộ của cả hai sàn, mới nhất trước.
final importRunsProvider = FutureProvider.autoDispose<List<ImportRun>>(
  (ref) => ref.watch(catalogRepositoryProvider).importRuns(),
);

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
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

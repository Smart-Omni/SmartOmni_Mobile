import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/clock.dart';
import '../data/returns_repositories.dart';
import '../domain/returns_repository.dart';
import '../domain/shopee_return.dart';
import '../domain/warehouse_return.dart';

/// `false`: Trả hàng là dữ liệu mẫu, màn hiện `SoMockBanner`.
final returnsUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.returns),
);

/// Mock giữ trạng thái đã đổi trong cả phiên (tạo một lần).
final returnsRepositoryProvider = Provider<ReturnsRepository>((ref) {
  return ref.watch(returnsUseRemoteProvider)
      ? ReturnsRemoteRepository(ref.watch(dioProvider))
      : ReturnsMockRepository(clock: ref.watch(clockProvider));
});

/// Các trang yêu cầu đã tải với một bộ lọc trạng thái.
class ReturnsListState {
  const ReturnsListState({
    this.returns = const [],
    this.status,
    this.loading = true,
    this.loadingMore = false,
    this.page = 0,
    this.more = false,
    this.total,
    this.error,
    this.moreError,
  });

  final List<ShopeeReturn> returns;

  /// Trạng thái Shopee lọc ở máy chủ; `null` = tất cả.
  final String? status;
  final bool loading;
  final bool loadingMore;

  /// Trang cuối đã tải (từ 1).
  final int page;
  final bool more;
  final int? total;
  final Object? error;
  final Object? moreError;

  ReturnsListState copyWith({
    List<ShopeeReturn>? returns,
    bool? loadingMore,
    int? page,
    bool? more,
    Object? moreError,
  }) => ReturnsListState(
    returns: returns ?? this.returns,
    status: status,
    loading: loading,
    loadingMore: loadingMore ?? this.loadingMore,
    page: page ?? this.page,
    more: more ?? this.more,
    total: total,
    error: error,
    moreError: moreError,
  );
}

/// Danh sách yêu cầu trả hàng Shopee: trang đầu, tải thêm, đổi bộ lọc trạng
/// thái (tải lại từ trang 1), kéo để tải lại.
class ReturnsListNotifier extends Notifier<ReturnsListState> {
  int _generation = 0;

  @override
  ReturnsListState build() {
    ref.watch(returnsRepositoryProvider);
    Future.microtask(() => _loadFirst(null));
    return const ReturnsListState();
  }

  ReturnsRepository get _repo => ref.read(returnsRepositoryProvider);

  Future<void> _loadFirst(String? status) async {
    final gen = ++_generation;
    try {
      final page = await _repo.fetchPage(status: status);
      if (!ref.mounted || gen != _generation) return;
      state = ReturnsListState(
        returns: page.returns,
        status: status,
        loading: false,
        page: 1,
        more: page.more,
        total: page.total,
      );
    } catch (e) {
      if (!ref.mounted || gen != _generation) return;
      state = ReturnsListState(status: status, loading: false, error: e);
    }
  }

  /// Tải lại trang đầu, giữ danh sách cũ tới khi có dữ liệu mới.
  Future<void> refresh() => _loadFirst(state.status);

  /// Đổi trạng thái lọc: xóa danh sách, tải lại từ trang 1.
  Future<void> setStatus(String? status) {
    state = ReturnsListState(status: status);
    return _loadFirst(status);
  }

  Future<void> loadMore() async {
    final s = state;
    if (s.loading || s.loadingMore || !s.more || s.error != null) return;
    final gen = _generation;
    state = s.copyWith(loadingMore: true);
    try {
      final page = await _repo.fetchPage(page: s.page + 1, status: s.status);
      if (!ref.mounted || gen != _generation) return;
      final seen = {for (final r in state.returns) r.returnSn};
      state = state.copyWith(
        returns: [
          ...state.returns,
          for (final r in page.returns)
            if (!seen.contains(r.returnSn)) r,
        ],
        loadingMore: false,
        page: s.page + 1,
        more: page.more,
      );
    } catch (e) {
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(loadingMore: false, moreError: e);
    }
  }
}

final returnsListProvider =
    NotifierProvider.autoDispose<ReturnsListNotifier, ReturnsListState>(
      ReturnsListNotifier.new,
    );

/// Bản mới nhất của một yêu cầu (`GET returns/{returnSn}`).
final returnDetailProvider = FutureProvider.autoDispose
    .family<ShopeeReturn, String>(
      (ref, returnSn) => ref.watch(returnsRepositoryProvider).detail(returnSn),
    );

/// URL ảnh bằng chứng shop đã gửi (`GET returns/{returnSn}/proof`).
final returnProofProvider = FutureProvider.autoDispose
    .family<List<String>, String>(
      (ref, returnSn) => ref.watch(returnsRepositoryProvider).proof(returnSn),
    );

/// Kiện hoàn Shopee của kho (đọc hết các trang).
final warehouseReturnsProvider =
    FutureProvider.autoDispose<List<WarehouseReturn>>(
      (ref) => ref.watch(returnsRepositoryProvider).warehouseReturns(),
    );

/// Bản ghi kho theo mã hoàn (`external_return_id`), `null` khi chưa tải.
final warehouseByReturnProvider =
    Provider.autoDispose<Map<String, WarehouseReturn>?>((ref) {
      final list = ref.watch(warehouseReturnsProvider).value;
      return list == null ? null : WarehouseRules.byReturn(list);
    });

/// Một kiện hoàn (`GET /api/v1/returns/{id}`) cho sheet kiểm hàng.
final warehouseReturnProvider = FutureProvider.autoDispose
    .family<WarehouseReturn, int>(
      (ref, id) => ref.watch(returnsRepositoryProvider).warehouseReturn(id),
    );

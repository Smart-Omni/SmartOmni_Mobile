import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/clock.dart';
import '../data/support_mock_repository.dart';
import '../data/support_remote_repository.dart';
import '../domain/support.dart';

/// `false`: T-50 là dữ liệu mẫu, màn hiện `SoMockBanner`.
final supportUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.support),
);

final supportRepositoryProvider = Provider<SupportRepository>(
  (ref) => ref.watch(supportUseRemoteProvider)
      ? SupportRemoteRepository(ref.watch(dioProvider))
      : SupportMockRepository(clock: ref.watch(clockProvider)),
);

/// Danh sách T-50 theo [filter] (`null` = tất cả), các trang đã tải.
class SupportListState {
  const SupportListState({
    this.filter,
    this.items = const [],
    this.loading = true,
    this.loadingMore = false,
    this.hasMore = false,
    this.nextPage = 0,
    this.error,
    this.moreError,
  });

  final TicketStatus? filter;
  final List<SupportTicket> items;

  /// Đang tải trang đầu (hiện skeleton).
  final bool loading;
  final bool loadingMore;
  final bool hasMore;
  final int nextPage;

  /// Lỗi trang đầu.
  final Object? error;

  /// Lỗi khi tải thêm (giữ danh sách, hiện "Thử lại" ở cuối).
  final Object? moreError;

  SupportListState copyWith({
    List<SupportTicket>? items,
    bool? loadingMore,
    bool? hasMore,
    int? nextPage,
    Object? moreError,
  }) => SupportListState(
    filter: filter,
    items: items ?? this.items,
    loading: loading,
    loadingMore: loadingMore ?? this.loadingMore,
    hasMore: hasMore ?? this.hasMore,
    nextPage: nextPage ?? this.nextPage,
    error: error,
    moreError: moreError,
  );
}

/// T-50: lọc trạng thái trên BE, cuộn vô hạn, kéo để tải lại.
class SupportListNotifier extends Notifier<SupportListState> {
  static const pageSize = 20;

  /// Tăng mỗi lần tải lại / đổi bộ lọc: kết quả cũ về muộn thì bỏ.
  int _generation = 0;

  @override
  SupportListState build() {
    ref.watch(supportRepositoryProvider);
    Future.microtask(_loadFirst);
    return const SupportListState();
  }

  SupportRepository get _repo => ref.read(supportRepositoryProvider);

  Future<void> _loadFirst() async {
    final gen = ++_generation;
    final filter = state.filter;
    try {
      final page = await _repo.list(status: filter, size: pageSize);
      if (!ref.mounted || gen != _generation) return;
      state = SupportListState(
        filter: filter,
        items: page.items,
        loading: false,
        hasMore: page.hasMore,
        nextPage: page.page + 1,
      );
    } catch (e) {
      if (!ref.mounted || gen != _generation) return;
      state = SupportListState(filter: filter, loading: false, error: e);
    }
  }

  /// Kéo để tải lại / sau khi tạo ticket: tải lại trang đầu, giữ bộ lọc.
  Future<void> refresh() => _loadFirst();

  Future<void> setFilter(TicketStatus? filter) {
    if (filter == state.filter && !state.loading && state.error == null) {
      return Future.value();
    }
    state = SupportListState(filter: filter);
    return _loadFirst();
  }

  Future<void> loadMore() async {
    final s = state;
    if (s.loading || s.loadingMore || !s.hasMore || s.error != null) return;
    final gen = _generation;
    state = s.copyWith(loadingMore: true);
    try {
      final page = await _repo.list(
        status: s.filter,
        page: s.nextPage,
        size: pageSize,
      );
      if (!ref.mounted || gen != _generation) return;
      // Ticket mới chen vào đầu làm trang lệch: bỏ mục đã có.
      final seen = {for (final t in state.items) t.id};
      state = state.copyWith(
        items: [
          ...state.items,
          for (final t in page.items)
            if (!seen.contains(t.id)) t,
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
}

final supportListProvider =
    NotifierProvider.autoDispose<SupportListNotifier, SupportListState>(
      SupportListNotifier.new,
    );

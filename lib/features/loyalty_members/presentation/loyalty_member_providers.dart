import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/clock.dart';
import '../data/loyalty_member_repositories.dart';
import '../domain/loyalty_member.dart';

/// `false`: M-82/M-83 là dữ liệu mẫu, màn hiện `SoMockBanner`.
final loyaltyMembersUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.loyaltyMembers),
);

final loyaltyMemberRepositoryProvider = Provider<LoyaltyMemberRepository>(
  (ref) => ref.watch(loyaltyMembersUseRemoteProvider)
      ? LoyaltyMemberRemoteRepository(ref.watch(dioProvider))
      : LoyaltyMemberMockRepository(clock: ref.watch(clockProvider)),
);

/// Danh sách M-82 theo [query], các trang đã tải.
class LoyaltyMemberListState {
  const LoyaltyMemberListState({
    this.query = '',
    this.items = const [],
    this.summary,
    this.loading = true,
    this.loadingMore = false,
    this.hasMore = false,
    this.nextPage = 0,
    this.error,
    this.moreError,
  });

  final String query;
  final List<LoyaltyMember> items;

  /// Số liệu cả cửa hàng (giữ khi đổi ô tìm kiếm).
  final LoyaltyMemberSummary? summary;
  final bool loading;
  final bool loadingMore;
  final bool hasMore;
  final int nextPage;
  final Object? error;
  final Object? moreError;

  LoyaltyMemberListState copyWith({
    List<LoyaltyMember>? items,
    bool? loadingMore,
    bool? hasMore,
    int? nextPage,
    Object? moreError,
  }) => LoyaltyMemberListState(
    query: query,
    items: items ?? this.items,
    summary: summary,
    loading: loading,
    loadingMore: loadingMore ?? this.loadingMore,
    hasMore: hasMore ?? this.hasMore,
    nextPage: nextPage ?? this.nextPage,
    error: error,
    moreError: moreError,
  );
}

/// M-82: tìm trên BE, cuộn vô hạn, kéo để tải lại.
class LoyaltyMemberListNotifier extends Notifier<LoyaltyMemberListState> {
  static const pageSize = 20;

  /// Tăng mỗi lần tải lại / đổi ô tìm: kết quả cũ về muộn thì bỏ.
  int _generation = 0;

  @override
  LoyaltyMemberListState build() {
    ref.watch(loyaltyMemberRepositoryProvider);
    Future.microtask(_loadFirst);
    return const LoyaltyMemberListState();
  }

  LoyaltyMemberRepository get _repo =>
      ref.read(loyaltyMemberRepositoryProvider);

  Future<void> _loadFirst() async {
    final gen = ++_generation;
    final query = state.query;
    final summary = state.summary;
    try {
      final page = await _repo.list(query: query, size: pageSize);
      if (!ref.mounted || gen != _generation) return;
      state = LoyaltyMemberListState(
        query: query,
        items: page.items,
        summary: page.summary,
        loading: false,
        hasMore: page.hasMore,
        nextPage: page.page + 1,
      );
    } catch (e) {
      if (!ref.mounted || gen != _generation) return;
      state = LoyaltyMemberListState(
        query: query,
        summary: summary,
        loading: false,
        error: e,
      );
    }
  }

  Future<void> refresh() => _loadFirst();

  /// Ô tìm kiếm đã debounce ở màn hình.
  Future<void> setQuery(String query) {
    final q = query.trim();
    if (q == state.query && !state.loading && state.error == null) {
      return Future.value();
    }
    state = LoyaltyMemberListState(query: q, summary: state.summary);
    return _loadFirst();
  }

  Future<void> loadMore() async {
    final s = state;
    if (s.loading || s.loadingMore || !s.hasMore || s.error != null) return;
    final gen = _generation;
    state = s.copyWith(loadingMore: true);
    try {
      final page = await _repo.list(
        query: s.query,
        page: s.nextPage,
        size: pageSize,
      );
      if (!ref.mounted || gen != _generation) return;
      final seen = {for (final m in state.items) m.customerId};
      state = state.copyWith(
        items: [
          ...state.items,
          for (final m in page.items)
            if (!seen.contains(m.customerId)) m,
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

final loyaltyMemberListProvider =
    NotifierProvider.autoDispose<
      LoyaltyMemberListNotifier,
      LoyaltyMemberListState
    >(LoyaltyMemberListNotifier.new);

/// M-83 chi tiết một khách.
final loyaltyMemberDetailProvider = FutureProvider.autoDispose
    .family<LoyaltyMemberDetail, int>(
      (ref, id) => ref.watch(loyaltyMemberRepositoryProvider).detail(id),
    );

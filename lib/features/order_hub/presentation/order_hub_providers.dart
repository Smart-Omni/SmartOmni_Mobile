import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/models/platform.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/clock.dart';
import '../../products/domain/catalog.dart' show SyncStillRunning;
import '../data/order_hub_repositories.dart';
import '../domain/hub_order.dart';
import '../domain/order_hub_repository.dart';

/// `false`: Trung tâm đơn hàng là dữ liệu mẫu, màn hiện `SoMockBanner`.
final orderHubUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.orderHub),
);

/// Mock giữ trạng thái đơn đã đổi trong cả phiên (tạo một lần).
final orderHubRepositoryProvider = Provider<OrderHubRepository>((ref) {
  return ref.watch(orderHubUseRemoteProvider)
      ? OrderHubRemoteRepository(ref.watch(dioProvider))
      : OrderHubMockRepository(clock: ref.watch(clockProvider));
});

/// Các trang đơn đã tải của một sàn.
class HubListState {
  const HubListState({
    this.orders = const [],
    this.loading = true,
    this.loadingMore = false,
    this.nextCursor,
    this.totalCount,
    this.statusCounts,
    this.error,
    this.moreError,
  });

  final List<HubOrder> orders;
  final bool loading;
  final bool loadingMore;
  final String? nextCursor;
  final int? totalCount;

  /// Shopee trang đầu: số đơn theo trạng thái của mọi trang.
  final Map<String, int>? statusCounts;
  final Object? error;
  final Object? moreError;

  bool get hasMore => nextCursor != null;

  HubListState copyWith({
    List<HubOrder>? orders,
    bool? loadingMore,
    String? Function()? nextCursor,
    Object? moreError,
  }) => HubListState(
    orders: orders ?? this.orders,
    loading: loading,
    loadingMore: loadingMore ?? this.loadingMore,
    nextCursor: nextCursor != null ? nextCursor() : this.nextCursor,
    totalCount: totalCount,
    statusCounts: statusCounts,
    error: error,
    moreError: moreError,
  );
}

/// Danh sách đơn của một sàn: trang đầu, cuộn tải thêm (cursor), kéo để
/// tải lại.
class HubListNotifier extends Notifier<HubListState> {
  HubListNotifier(this.platform);

  final Platform platform;
  int _generation = 0;

  @override
  HubListState build() {
    ref.watch(orderHubRepositoryProvider);
    Future.microtask(_loadFirst);
    return const HubListState();
  }

  OrderHubRepository get _repo => ref.read(orderHubRepositoryProvider);

  Future<void> _loadFirst() async {
    final gen = ++_generation;
    try {
      final page = await _repo.fetchPage(platform);
      if (!ref.mounted || gen != _generation) return;
      state = HubListState(
        orders: page.orders,
        loading: false,
        nextCursor: page.nextCursor,
        totalCount: page.totalCount,
        statusCounts: page.statusCounts,
      );
    } catch (e) {
      if (!ref.mounted || gen != _generation) return;
      state = HubListState(loading: false, error: e);
    }
  }

  /// Tải lại trang đầu, giữ danh sách cũ tới khi có dữ liệu mới.
  Future<void> refresh() => _loadFirst();

  Future<void> loadMore() async {
    final s = state;
    if (s.loading || s.loadingMore || !s.hasMore || s.error != null) return;
    final gen = _generation;
    state = s.copyWith(loadingMore: true);
    try {
      final page = await _repo.fetchPage(platform, cursor: s.nextCursor);
      if (!ref.mounted || gen != _generation) return;
      final seen = {for (final o in state.orders) o.id};
      state = state.copyWith(
        orders: [
          ...state.orders,
          for (final o in page.orders)
            if (!seen.contains(o.id)) o,
        ],
        loadingMore: false,
        nextCursor: () => page.nextCursor,
      );
    } catch (e) {
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(loadingMore: false, moreError: e);
    }
  }
}

final hubListProvider = NotifierProvider.autoDispose
    .family<HubListNotifier, HubListState, Platform>(HubListNotifier.new);

/// Trạng thái "Đồng bộ đơn" của một sàn.
class HubSyncState {
  const HubSyncState({
    this.running = false,
    this.stillRunning = false,
    this.locked = false,
    this.result,
    this.error,
  });

  final bool running;

  /// Gateway cắt (504/timeout) nhưng BE vẫn chạy: báo trung tính.
  final bool stillRunning;

  /// Tạm khóa nút sau [stillRunning] để không chạy trùng.
  final bool locked;
  final HubSyncResult? result;
  final Object? error;

  HubSyncState unlocked() => HubSyncState(stillRunning: stillRunning);
}

/// "Đồng bộ đơn" (Shopee `batch-sync`, TikTok `orders/sync`), mỗi lúc một
/// sàn. Như đồng bộ sản phẩm (PR 2): Nginx cắt sau 60s mà BE vẫn chạy → báo
/// trung tính, tải lại sau [reloadDelay], khóa nút [lockDuration].
class HubSyncNotifier extends Notifier<Map<Platform, HubSyncState>> {
  static const reloadDelay = Duration(seconds: 10);
  static const lockDuration = Duration(minutes: 2);

  final _timers = <Timer>[];

  @override
  Map<Platform, HubSyncState> build() {
    ref.onDispose(() {
      for (final t in _timers) {
        t.cancel();
      }
    });
    return const {};
  }

  bool get busy => state.values.any((s) => s.running);

  void _reload(Platform platform) =>
      unawaited(ref.read(hubListProvider(platform).notifier).refresh());

  Future<void> sync(Platform platform) async {
    if (busy || (state[platform]?.locked ?? false)) return;
    final keep = ref.keepAlive();
    state = {...state, platform: const HubSyncState(running: true)};
    HubSyncState result;
    try {
      result = HubSyncState(
        result: await ref.read(orderHubRepositoryProvider).sync(platform),
      );
    } on SyncStillRunning {
      result = const HubSyncState(stillRunning: true, locked: true);
    } catch (e) {
      result = HubSyncState(error: e);
    }
    if (ref.mounted) {
      state = {...state, platform: result};
      if (result.stillRunning) {
        _afterTimeout(platform);
      } else if (result.error == null) {
        _reload(platform);
      }
    }
    keep.close();
  }

  /// Ẩn kết quả đã xem.
  void dismiss(Platform platform) {
    final s = state[platform];
    if (s == null || s.running) return;
    state = {...state, platform: HubSyncState(locked: s.locked)};
  }

  void _afterTimeout(Platform platform) {
    final lock = ref.keepAlive();
    _timers
      ..add(
        Timer(reloadDelay, () {
          if (ref.mounted) _reload(platform);
        }),
      )
      ..add(
        Timer(lockDuration, () {
          if (ref.mounted) {
            final s = state[platform];
            if (s != null) state = {...state, platform: s.unlocked()};
            _reload(platform);
          }
          lock.close();
        }),
      );
  }
}

final hubSyncProvider =
    NotifierProvider.autoDispose<HubSyncNotifier, Map<Platform, HubSyncState>>(
      HubSyncNotifier.new,
    );

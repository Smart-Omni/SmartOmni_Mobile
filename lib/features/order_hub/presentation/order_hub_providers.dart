import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/models/platform.dart';
import '../../../core/network/api_client.dart';
import '../../../core/state/nav_intent.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/pdf_tools.dart';
import '../../products/domain/catalog.dart' show SyncStillRunning;
import '../../returns/domain/shopee_return.dart' show ReturnStage;
import '../data/order_hub_repositories.dart';
import '../domain/fulfilment.dart';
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

/// Đơn Shopee đã bấm "Bàn giao" trong phiên: mã đơn → lúc bấm. Áp lên danh
/// sách để hết nút Bàn giao / Hủy ngay cả khi sàn chưa cập nhật.
class HubHandoverNotifier extends Notifier<Map<String, DateTime>> {
  @override
  Map<String, DateTime> build() => const {};

  void mark(String orderSn, DateTime at) => state = {...state, orderSn: at};
}

final hubHandoverProvider =
    NotifierProvider<HubHandoverNotifier, Map<String, DateTime>>(
      HubHandoverNotifier.new,
    );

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

  List<HubOrder> _apply(List<HubOrder> orders) {
    final handed = ref.read(hubHandoverProvider);
    if (handed.isEmpty) return orders;
    return [
      for (final o in orders)
        if (handed[o.id] case final at?) o.withLocalHandover(at) else o,
    ];
  }

  /// Sau khi bấm Bàn giao: cập nhật ngay đơn trong danh sách.
  void applyHandovers() {
    state = state.copyWith(orders: _apply(state.orders));
  }

  Future<void> _loadFirst() async {
    final gen = ++_generation;
    try {
      final page = await _repo.fetchPage(platform);
      if (!ref.mounted || gen != _generation) return;
      state = HubListState(
        orders: _apply(page.orders),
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
          for (final o in _apply(page.orders))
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

  /// Trả kết quả (`null` khi đang có lần đồng bộ khác hoặc nút đang khóa).
  Future<HubSyncState?> sync(Platform platform) async {
    if (busy || (state[platform]?.locked ?? false)) return null;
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
    return result;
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

/// Địa chỉ / khung giờ lấy hàng, bưu cục cho sheet "Chuẩn bị hàng".
final hubShippingParameterProvider = FutureProvider.autoDispose
    .family<ShippingParameter, String>(
      (ref, orderSn) =>
          ref.watch(orderHubRepositoryProvider).shippingParameter(orderSn),
    );

/// Tem vận đơn (M-22): file PDF + ảnh từng trang để xem trước.
class ShippingLabel {
  const ShippingLabel({required this.pdf, required this.pages});

  final Uint8List pdf;
  final List<PdfPageImage> pages;
}

/// Tem vận đơn Shopee (`shipping-document`): PDF + ảnh từng trang.
final hubLabelProvider = FutureProvider.autoDispose
    .family<ShippingLabel, String>((ref, orderSn) async {
      final pdf = await ref
          .watch(orderHubRepositoryProvider)
          .shippingDocument(orderSn);
      final pages = await ref.watch(pdfToolsProvider).rasterize(pdf);
      return ShippingLabel(pdf: pdf, pages: pages);
    });

/// Chi tiết đơn TikTok mới nhất từ sàn (`/tiktok/orders/{id}`).
final hubTiktokOrderProvider = FutureProvider.autoDispose
    .family<HubOrder, String>(
      (ref, orderId) =>
          ref.watch(orderHubRepositoryProvider).tiktokOrder(orderId),
    );

/// "Tiền về" của một đơn Shopee.
final hubEscrowProvider = FutureProvider.autoDispose
    .family<EscrowDetail, String>(
      (ref, orderSn) => ref.watch(orderHubRepositoryProvider).escrow(orderSn),
    );

/// Mở M-20 đã lọc sẵn (từ Tổng quan): tab Đơn hàng ở [platform] + [stage],
/// hoặc tab Trả hàng & hoàn tiền ở [returnStage].
typedef OrderHubIntent = ({
  bool returns,
  Platform platform,
  HubStage stage,
  ReturnStage returnStage,
});

final orderHubIntentProvider =
    NotifierProvider<NavIntentNotifier<OrderHubIntent>, OrderHubIntent?>(
      NavIntentNotifier.new,
    );

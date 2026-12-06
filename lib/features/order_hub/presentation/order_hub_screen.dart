import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/utils/clock.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../returns/domain/shopee_return.dart';
import '../../returns/presentation/returns_providers.dart';
import '../../returns/presentation/returns_tab.dart';
import '../domain/hub_order.dart';
import 'hub_ui.dart';
import 'order_hub_providers.dart';

enum _Tab { orders, returns }

/// M-20 Đơn hàng (như web "Trung tâm đơn hàng"): đầu màn là segmented "Đơn
/// hàng" | "Trả hàng & hoàn tiền". Đơn đọc thẳng từ sàn, mỗi lần một sàn;
/// chip nhóm xử lý có số đếm; tìm trong các đơn đã tải; kéo để tải lại;
/// cuộn tới cuối tải trang tiếp (cursor). Tab Trả hàng: yêu cầu Shopee
/// (`returns_tab.dart`), chip giai đoạn, lọc trạng thái, cuộn tải trang tiếp.
class OrderHubScreen extends ConsumerStatefulWidget {
  const OrderHubScreen({super.key});

  @override
  ConsumerState<OrderHubScreen> createState() => _OrderHubScreenState();
}

class _OrderHubScreenState extends ConsumerState<OrderHubScreen> {
  _Tab _tab = _Tab.orders;
  Platform _channel = Platform.shopee;
  HubStage _stage = HubStage.all;

  /// Web mở tab Trả hàng ở "Cần xử lý".
  ReturnStage _returnStage = ReturnStage.needAction;
  bool _searching = false;
  final _searchCtrl = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    _applyIntent(ref.read(orderHubIntentProvider));
  }

  /// Ý định lọc từ Tổng quan ("Cần xử lý ngay"): chọn tab, sàn, nhóm; tab
  /// Trả hàng bỏ lọc trạng thái máy chủ. Dùng một lần rồi xóa.
  void _applyIntent(OrderHubIntent? intent) {
    if (intent == null) return;
    _tab = intent.returns ? _Tab.returns : _Tab.orders;
    _channel = intent.platform;
    _stage = intent.stage;
    _returnStage = intent.returnStage;
    _searching = false;
    _searchCtrl.clear();
    Future.microtask(() {
      ref.read(orderHubIntentProvider.notifier).clear();
      if (intent.returns && ref.read(returnsListProvider).status != null) {
        ref.read(returnsListProvider.notifier).setStatus(null);
      }
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    if (pos.pixels > pos.maxScrollExtent - 400) {
      if (_tab == _Tab.orders) {
        ref.read(hubListProvider(_channel).notifier).loadMore();
      } else {
        ref.read(returnsListProvider.notifier).loadMore();
      }
    }
  }

  void _toggleSearch() => setState(() {
    _searching = !_searching;
    if (!_searching) _searchCtrl.clear();
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.listen(orderHubIntentProvider, (_, next) {
      if (next != null) setState(() => _applyIntent(next));
    });
    final orders = _tab == _Tab.orders;
    final list = ref.watch(hubListProvider(_channel));
    final returns = orders ? null : ref.watch(returnsListProvider);
    final now = ref.watch(clockProvider)();
    final counts = HubRules.counts(
      list.orders,
      now: now,
      statusCounts: list.statusCounts,
      platform: _channel,
    );

    return SoScaffold(
      controller: _scroll,
      onRefresh: switch (returns) {
        null when !list.loading =>
          () => ref.read(hubListProvider(_channel).notifier).refresh(),
        final r? when !r.loading => () {
          ref.invalidate(warehouseReturnsProvider);
          return ref.read(returnsListProvider.notifier).refresh();
        },
        _ => null,
      },
      appBar: SoAppBar.root(
        title: l10n.ordersTitle,
        actions: [
          IconButton(
            key: const Key('orders_search'),
            tooltip: _searching ? l10n.ordersCloseSearch : l10n.ordersSearch,
            icon: Icon(_searching ? LucideIcons.x : LucideIcons.search),
            onPressed: _toggleSearch,
          ),
        ],
        bottom: _HubBar(
          tab: _tab,
          onTab: (t) => setState(() {
            _tab = t;
            _searching = false;
            _searchCtrl.clear();
          }),
          searching: _searching,
          searchHint: orders ? l10n.hubSearchHint : l10n.retSearchHint,
          searchCtrl: _searchCtrl,
          onSearchChanged: (_) => setState(() {}),
          chips: orders
              ? [
                  for (final s in HubStage.values)
                    SoFilterChip(
                      key: Key('hub_stage_${s.name}'),
                      label: hubStageLabel(l10n, s),
                      count: list.loading ? null : counts[s],
                      selected: _stage == s,
                      onSelected: () => setState(() => _stage = s),
                    ),
                ]
              : returnStageChips(
                  context,
                  returns!,
                  selected: _returnStage,
                  now: now,
                  onSelected: (s) => setState(() => _returnStage = s),
                ),
        ),
      ),
      slivers: orders
          ? _ordersSlivers(context, list, now)
          : returnsSlivers(
              context,
              ref,
              stage: _returnStage,
              query: _searchCtrl.text,
              now: now,
              onResetFilters: () {
                setState(() {
                  _returnStage = ReturnStage.all;
                  _searchCtrl.clear();
                });
                if (returns?.status != null) {
                  ref.read(returnsListProvider.notifier).setStatus(null);
                }
              },
              // Như web: lọc trạng thái thì chip về "Tất cả".
              onStatusChanged: (status) {
                setState(
                  () => _returnStage = status == null
                      ? ReturnStage.needAction
                      : ReturnStage.all,
                );
                ref.read(returnsListProvider.notifier).setStatus(status);
              },
            ),
    );
  }

  List<Widget> _ordersSlivers(
    BuildContext context,
    HubListState list,
    DateTime now,
  ) {
    final l10n = context.l10n;
    final mock = !ref.watch(orderHubUseRemoteProvider);
    final visible = HubRules.visible(
      list.orders,
      stage: _stage,
      query: _searchCtrl.text,
      now: now,
    );
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(
          SoSpace.screen,
          SoSpace.s8,
          SoSpace.screen,
          0,
        ),
        sliver: SliverList.list(
          children: [
            if (mock) ...[
              SoMockBanner(
                key: const Key('hub_mock_banner'),
                message: l10n.ordersMockNote,
              ),
              const SizedBox(height: SoSpace.s12),
            ],
            SoSegmented<Platform>(
              key: const Key('hub_channel'),
              segments: [
                for (final p in Platform.values)
                  SoSegment(value: p, label: p.label),
              ],
              selected: _channel,
              onChanged: (p) => setState(() {
                _channel = p;
                _stage = HubStage.all;
              }),
            ),
            const SizedBox(height: SoSpace.s8),
            _SyncRow(
              platform: _channel,
              total: list.loading ? null : list.totalCount,
            ),
            _SyncFeedback(platform: _channel),
            const SizedBox(height: SoSpace.s8),
          ],
        ),
      ),
      if (list.loading)
        const SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: SoSpace.screen),
          sliver: SliverToBoxAdapter(
            child: SoListGroup(children: [SoSkeletonList(count: 6)]),
          ),
        )
      else if (list.error case final error?)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: SoSpace.screen),
          sliver: SliverToBoxAdapter(
            child: SoEmptyState.error(
              key: const Key('hub_error'),
              title: l10n.ordersLoadFailed,
              message: AsyncValueView.errorMessage(error),
              actionLabel: l10n.retry,
              onAction: () =>
                  ref.read(hubListProvider(_channel).notifier).refresh(),
            ),
          ),
        )
      else if (visible.isEmpty)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: SoSpace.screen),
          sliver: SliverToBoxAdapter(
            child: list.orders.isEmpty
                ? SoEmptyState(
                    key: const Key('hub_empty'),
                    icon: LucideIcons.receiptText,
                    title: l10n.ordersEmpty,
                    message: l10n.hubEmptyHint,
                  )
                : SoEmptyState(
                    key: const Key('hub_no_match'),
                    icon: LucideIcons.searchX,
                    title: l10n.ordersNoMatch,
                    message: l10n.ordersNoMatchHint,
                    actionLabel: l10n.hubResetFilters,
                    onAction: () => setState(() {
                      _stage = HubStage.all;
                      _searchCtrl.clear();
                    }),
                  ),
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: SoSpace.screen),
          sliver: DecoratedSliver(
            decoration: SoShape.card(context.soColors),
            sliver: SliverList.separated(
              key: const Key('hub_list'),
              itemCount: visible.length,
              separatorBuilder: (_, _) => const Divider(indent: SoSpace.s16),
              itemBuilder: (context, i) {
                final o = visible[i];
                return SoOrderRow(
                  key: Key('hub_order_${o.id}'),
                  platform: o.platform,
                  orderCode: o.id,
                  amount: o.totalAmount,
                  productSummary: o.productSummary,
                  statusLabel: hubStatusLabel(l10n, o),
                  status: o.meta.tone.soStatus,
                  meta: hubRowMeta(l10n, o, now),
                  onTap: () => context.push(Routes.merchantHubOrder, extra: o),
                );
              },
            ),
          ),
        ),
      if (!list.loading && list.error == null)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            SoSpace.screen,
            SoSpace.s12,
            SoSpace.screen,
            0,
          ),
          sliver: SliverToBoxAdapter(child: _ListFooter(platform: _channel)),
        ),
    ];
  }
}

/// Dải dính dưới tiêu đề: segmented Đơn hàng / Trả hàng, ô tìm (khi bật),
/// hàng chip nhóm (tab Đơn hàng).
class _HubBar extends StatelessWidget implements PreferredSizeWidget {
  const _HubBar({
    required this.tab,
    required this.onTab,
    required this.searching,
    required this.searchHint,
    required this.searchCtrl,
    required this.onSearchChanged,
    required this.chips,
  });

  final _Tab tab;
  final ValueChanged<_Tab> onTab;
  final bool searching;
  final String searchHint;
  final TextEditingController searchCtrl;
  final ValueChanged<String> onSearchChanged;
  final List<Widget>? chips;

  static const double _segmentHeight = SoSpace.s8 + SoSize.controlSmall;
  static const double _searchHeight = SoSpace.s8 + SoSize.input;

  @override
  Size get preferredSize => Size.fromHeight(
    _segmentHeight +
        (searching ? _searchHeight : 0) +
        (chips != null ? SoChipBar.height : SoSpace.s12),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      children: [
        Container(
          height: _segmentHeight,
          padding: const EdgeInsets.fromLTRB(
            SoSpace.screen,
            SoSpace.s8,
            SoSpace.screen,
            0,
          ),
          child: SoSegmented<_Tab>(
            key: const Key('hub_tab'),
            segments: [
              SoSegment(value: _Tab.orders, label: l10n.hubTabOrders),
              SoSegment(value: _Tab.returns, label: l10n.hubTabReturns),
            ],
            selected: tab,
            onChanged: onTab,
          ),
        ),
        if (searching)
          Container(
            height: _searchHeight,
            padding: const EdgeInsets.fromLTRB(
              SoSpace.screen,
              SoSpace.s8,
              SoSpace.screen,
              0,
            ),
            child: TextField(
              key: const Key('orders_search_field'),
              controller: searchCtrl,
              autofocus: true,
              onChanged: onSearchChanged,
              textInputAction: TextInputAction.search,
              style: context.textTheme.bodyMedium,
              decoration: InputDecoration(
                hintText: searchHint,
                prefixIcon: const Icon(
                  LucideIcons.search,
                  size: SoSize.iconSmall,
                ),
                constraints: const BoxConstraints(minHeight: SoSize.control),
              ),
            ),
          ),
        if (chips case final chips?)
          SoChipBar(chips: chips)
        else
          const SizedBox(height: SoSpace.s12),
      ],
    );
  }
}

/// "N đơn" + nút "Đồng bộ đơn" của sàn đang xem.
class _SyncRow extends ConsumerWidget {
  const _SyncRow({required this.platform, required this.total});

  final Platform platform;
  final int? total;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = ref.watch(hubSyncProvider);
    final s = all[platform];
    final busy = all.values.any((x) => x.running);
    return Row(
      children: [
        Expanded(
          child: Text(
            total == null ? '' : l10n.hubOrderTotal(total!),
            style: context.textTheme.bodySmall?.copyWith(
              color: context.soColors.ink2,
            ),
          ),
        ),
        SoButton.secondary(
          key: const Key('hub_sync'),
          label: l10n.hubSync,
          icon: LucideIcons.refreshCw,
          size: SoButtonSize.small,
          loading: s?.running ?? false,
          onPressed: busy || (s?.locked ?? false)
              ? null
              : () => ref.read(hubSyncProvider.notifier).sync(platform),
        ),
      ],
    );
  }
}

/// Kết quả đồng bộ: thành công (toast-like banner), máy chủ vẫn chạy, lỗi.
class _SyncFeedback extends ConsumerWidget {
  const _SyncFeedback({required this.platform});

  final Platform platform;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = ref.watch(hubSyncProvider.select((m) => m[platform]));
    if (s == null || s.running) return const SizedBox.shrink();
    void dismiss() => ref.read(hubSyncProvider.notifier).dismiss(platform);
    final Widget banner;
    if (s.stillRunning) {
      banner = SoBanner(
        key: const Key('hub_sync_still_running'),
        tone: SoBannerTone.info,
        title: l10n.syncStillRunningTitle,
        message: l10n.hubSyncStillRunning,
      );
    } else if (s.error case final e?) {
      banner = SoBanner(
        key: const Key('hub_sync_error'),
        tone: SoBannerTone.danger,
        title: l10n.syncFailed,
        message: AsyncValueView.errorMessage(e),
        actionLabel: l10n.close,
        onAction: dismiss,
      );
    } else if (s.result case final r?) {
      banner = SoBanner(
        key: const Key('hub_sync_done'),
        tone: SoBannerTone.info,
        title: switch (r) {
          ShopeeOrdersSynced(:final count) => l10n.hubSyncShopeeDone(count),
          TiktokOrdersSynced(:final enqueued, :final totalFetched) =>
            l10n.hubSyncTiktokDone(enqueued, totalFetched),
        },
        message: switch (r) {
          TiktokOrdersSynced(:final failed) when failed > 0 =>
            l10n.hubSyncFailedPart(failed),
          _ => null,
        },
        actionLabel: l10n.close,
        onAction: dismiss,
      );
    } else {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: SoSpace.s8),
      child: banner,
    );
  }
}

/// Cuối danh sách: đang tải thêm / lỗi tải thêm (Thử lại) / "Đã tải N đơn".
class _ListFooter extends ConsumerWidget {
  const _ListFooter({required this.platform});

  final Platform platform;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = ref.watch(hubListProvider(platform));
    if (s.loadingMore) {
      return const SoListGroup(children: [SoSkeletonList(count: 1)]);
    }
    if (s.moreError != null) {
      return Center(
        child: SoButton.ghost(
          key: const Key('hub_more_retry'),
          label: l10n.retry,
          onPressed: () =>
              ref.read(hubListProvider(platform).notifier).loadMore(),
        ),
      );
    }
    if (s.hasMore) {
      return Center(
        child: SoButton.ghost(
          key: const Key('hub_load_more'),
          label: l10n.hubLoadMore,
          onPressed: () =>
              ref.read(hubListProvider(platform).notifier).loadMore(),
        ),
      );
    }
    return Text(
      l10n.hubLoaded(s.orders.length),
      textAlign: TextAlign.center,
      style: context.textTheme.bodySmall,
    );
  }
}

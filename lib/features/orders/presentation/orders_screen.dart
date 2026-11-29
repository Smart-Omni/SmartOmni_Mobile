import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/utils/clock.dart';
import '../../../core/design/design.dart';
import '../../../core/widgets/state_views.dart';
import '../domain/order.dart';
import '../domain/order_rules.dart';
import 'order_ui.dart';
import 'orders_providers.dart';
import '../../../l10n/l10n.dart';

/// M-20 Danh sách đơn đa kênh (Shopee + TikTok Shop).
///
/// Lọc theo trạng thái (chip có số đếm), tìm theo mã đơn / tên khách,
/// nhóm theo ngày. Số đếm và tìm kiếm chạy trên trang đầu đã tải về.
class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  OrderStatus? _filter;
  bool _searching = false;
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) _searchCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final pageAsync = ref.watch(ordersPageProvider);
    final orders = pageAsync.value?.items ?? const <Order>[];
    final counts = countByStatus(orders);

    return SoScaffold(
      onRefresh: pageAsync.hasValue
          ? () async {
              ref.invalidate(ordersPageProvider);
              await ref.read(ordersPageProvider.future);
            }
          : null,
      scrollable: !pageAsync.isLoading || pageAsync.hasValue,
      appBar: SoAppBar.root(
        title: context.l10n.ordersTitle,
        actions: [
          IconButton(
            key: const Key('orders_search'),
            tooltip: _searching
                ? context.l10n.ordersCloseSearch
                : context.l10n.ordersSearch,
            icon: Icon(_searching ? LucideIcons.x : LucideIcons.search),
            onPressed: _toggleSearch,
          ),
        ],
        bottom: _FilterBar(
          searching: _searching,
          searchCtrl: _searchCtrl,
          onSearchChanged: (_) => setState(() {}),
          chips: [
            SoFilterChip(
              key: const Key('filter_all'),
              label: context.l10n.filterAll,
              count: orders.length,
              selected: _filter == null,
              onSelected: () => setState(() => _filter = null),
            ),
            for (final s in OrderStatus.values)
              SoFilterChip(
                key: Key('filter_${s.name}'),
                label: s.label,
                count: counts[s],
                selected: _filter == s,
                onSelected: () => setState(() => _filter = s),
              ),
          ],
        ),
      ),
      slivers: [
        if (!ref.watch(ordersUseRemoteProvider))
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              SoSpace.screen,
              SoSpace.s8,
              SoSpace.screen,
              0,
            ),
            sliver: SliverToBoxAdapter(
              child: SoMockBanner(
                key: const Key('orders_mock_banner'),
                message: context.l10n.ordersMockNote,
              ),
            ),
          ),
        switch (pageAsync) {
          AsyncData(:final value) => _OrderList(
            orders: value.items
                .where((o) => _filter == null || o.status == _filter)
                .where((o) => orderMatches(o, _searchCtrl.text))
                .toList(),
            hasAnyOrder: value.items.isNotEmpty,
            now: ref.watch(clockProvider)(),
          ),
          AsyncError(:final error) => SliverToBoxAdapter(
            child: SoEmptyState.error(
              title: context.l10n.ordersLoadFailed,
              message: AsyncValueView.errorMessage(error),
              onAction: () => ref.invalidate(ordersPageProvider),
            ),
          ),
          _ => const SliverPadding(
            padding: SoSpace.page,
            sliver: SliverToBoxAdapter(
              child: SoListGroup(children: [SoSkeletonList(count: 6)]),
            ),
          ),
        },
      ],
    );
  }
}

/// Dải lọc dính dưới AppBar (nằm chung tấm kính): ô tìm (khi bật) + hàng
/// chip cuộn ngang.
class _FilterBar extends StatelessWidget implements PreferredSizeWidget {
  const _FilterBar({
    required this.searching,
    required this.searchCtrl,
    required this.onSearchChanged,
    required this.chips,
  });

  final bool searching;
  final TextEditingController searchCtrl;
  final ValueChanged<String> onSearchChanged;
  final List<Widget> chips;

  static const double _searchHeight = SoSpace.s8 + SoSize.input;

  @override
  Size get preferredSize =>
      Size.fromHeight(SoChipBar.height + (searching ? _searchHeight : 0));

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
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
                hintText: context.l10n.ordersSearchHint,
                prefixIcon: const Icon(
                  LucideIcons.search,
                  size: SoSize.iconSmall,
                ),
                constraints: const BoxConstraints(minHeight: SoSize.control),
              ),
            ),
          ),
        SoChipBar(chips: chips),
      ],
    );
  }
}

class _OrderList extends StatelessWidget {
  const _OrderList({
    required this.orders,
    required this.hasAnyOrder,
    required this.now,
  });

  final List<Order> orders;
  final bool hasAnyOrder;

  /// Mốc tính nhãn "Hôm nay"/"Hôm qua" (cùng đồng hồ với dữ liệu mẫu).
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) {
      return SliverList.list(
        children: [
          hasAnyOrder
              ? SoEmptyState(
                  icon: LucideIcons.searchX,
                  title: context.l10n.ordersNoMatch,
                  message: context.l10n.ordersNoMatchHint,
                )
              : SoEmptyState(
                  icon: LucideIcons.receiptText,
                  title: context.l10n.ordersEmpty,
                  message: context.l10n.ordersEmptyHint,
                ),
        ],
      );
    }

    final groups = groupOrdersByDay(orders);
    return SliverList.list(
      key: const Key('orders_list'),
      children: [
        for (final (g, (day, items)) in groups.indexed) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(
              SoSpace.screen,
              g == 0 ? SoSpace.s8 : SoSpace.group,
              SoSpace.screen,
              SoSpace.sectionTitle,
            ),
            child: Text(
              '${dayGroupLabel(day, now: now)} · ${items.length}',
              style: context.soText.title3,
            ),
          ),
          // Mỗi nhóm ngày là một thẻ trắng bo lg; đường chia thụt vào 16.
          Container(
            margin: const EdgeInsets.symmetric(horizontal: SoSpace.screen),
            clipBehavior: Clip.antiAlias,
            decoration: SoShape.card(context.soColors),
            child: Column(
              children: [
                for (final (i, order) in items.indexed) ...[
                  if (i > 0) const Divider(indent: SoSpace.s16),
                  OrderRow(
                    key: Key('order_${order.id}'),
                    order: order,
                    onTap: () =>
                        context.push(Routes.merchantOrderDetail, extra: order),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

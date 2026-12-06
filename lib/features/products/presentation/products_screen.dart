import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../inventory/presentation/stock_ui.dart';
import '../domain/catalog.dart';
import 'catalog_providers.dart';
import 'sync_sheet.dart';
import '../../../l10n/l10n.dart';

/// M-30 Sản phẩm (giống trang Sản phẩm trên web): catalog hợp nhất có ảnh,
/// khoảng giá, tồn khả dụng, sàn đã liên kết. Tìm trên BE (debounce), cuộn
/// vô hạn, kéo để tải lại. Sản phẩm vào từ sàn qua "Đồng bộ từ sàn" (không
/// tạo tay).
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  static const _debounce = Duration(milliseconds: 400);

  /// Còn cách đáy chừng này thì tải trang sau.
  static const _loadMoreExtent = 600.0;

  bool _searching = false;
  final _searchCtrl = TextEditingController();
  final _scroll = ScrollController();
  Timer? _searchTimer;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  CatalogListNotifier get _list => ref.read(catalogListProvider.notifier);

  void _maybeLoadMore() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter < _loadMoreExtent) _list.loadMore();
  }

  void _onSearchChanged(String value) {
    _searchTimer?.cancel();
    _searchTimer = Timer(_debounce, () => _list.setSearch(value));
  }

  void _toggleSearch() {
    setState(() => _searching = !_searching);
    if (!_searching && _searchCtrl.text.isNotEmpty) {
      _searchCtrl.clear();
      _searchTimer?.cancel();
      _list.setSearch('');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(catalogListProvider);
    // Trang đầu không đủ dài để cuộn: tự tải tiếp.
    ref.listen(catalogListProvider, (_, next) {
      if (next.hasMore && !next.loadingMore) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _maybeLoadMore();
        });
      }
    });
    final mock = !ref.watch(catalogUseRemoteProvider);

    return SoScaffold(
      controller: _scroll,
      onRefresh: state.loading ? null : _list.refresh,
      scrollable: !state.loading || state.items.isNotEmpty,
      appBar: SoAppBar.root(
        title: context.l10n.productsTitle,
        actions: [
          IconButton(
            key: const Key('products_search'),
            tooltip: _searching
                ? context.l10n.ordersCloseSearch
                : context.l10n.productsSearch,
            icon: Icon(_searching ? LucideIcons.x : LucideIcons.search),
            onPressed: _toggleSearch,
          ),
        ],
        bottom: _searching
            ? _SearchBar(
                child: SizedBox(
                  height: SoSize.input,
                  child: TextField(
                    key: const Key('products_search_field'),
                    controller: _searchCtrl,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onChanged: _onSearchChanged,
                    onSubmitted: (v) {
                      _searchTimer?.cancel();
                      _list.setSearch(v);
                    },
                    style: context.textTheme.bodyMedium,
                    decoration: InputDecoration(
                      hintText: context.l10n.productsSearchHint,
                      prefixIcon: const Icon(
                        LucideIcons.search,
                        size: SoSize.iconSmall,
                      ),
                      constraints: const BoxConstraints(
                        minHeight: SoSize.control,
                      ),
                    ),
                  ),
                ),
              )
            : const _HeaderActions(),
      ),
      slivers: [
        if (mock)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                SoSpace.screen,
                SoSpace.s8,
                SoSpace.screen,
                0,
              ),
              child: SoMockBanner(message: context.l10n.productsMockNote),
            ),
          ),
        if (state.error != null)
          SliverToBoxAdapter(
            child: SoEmptyState.error(
              title: context.l10n.productLoadFailed,
              message: AsyncValueView.errorMessage(state.error!),
              onAction: _list.refresh,
            ),
          )
        else if (state.loading)
          const SliverPadding(
            padding: SoSpace.page,
            sliver: SliverToBoxAdapter(
              child: SoListGroup(children: [SoSkeletonList(count: 5)]),
            ),
          )
        else if (state.items.isEmpty)
          SliverToBoxAdapter(
            child: state.search.isNotEmpty
                ? SoEmptyState(
                    icon: LucideIcons.searchX,
                    title: context.l10n.productsNoMatch,
                    message: context.l10n.productsNoMatchHint,
                  )
                : SoEmptyState(
                    icon: LucideIcons.box,
                    title: context.l10n.productsEmpty,
                    message: context.l10n.productsEmptyHint,
                    actionLabel: context.l10n.productsSync,
                    onAction: () => showSyncSheet(context),
                  ),
          )
        else ...[
          const SliverToBoxAdapter(child: SizedBox(height: SoSpace.s12)),
          _ProductList(products: state.items),
          SliverToBoxAdapter(child: _ListFooter(state: state)),
        ],
      ],
    );
  }
}

/// Ô tìm dính dưới AppBar (chung tấm kính).
/// Hai nút rõ ràng dưới tiêu đề (dính lại khi cuộn): "Đồng bộ" mở sheet
/// đồng bộ, "Lịch sử đồng bộ" mở danh sách các lần đồng bộ. Đặt ở đây thay
/// vì cạnh tiêu đề để tiêu đề thu gọn vẫn căn giữa.
class _HeaderActions extends StatelessWidget implements PreferredSizeWidget {
  const _HeaderActions();

  @override
  Size get preferredSize =>
      const Size.fromHeight(SoSpace.s8 + SoSize.controlSmall + SoSpace.s12);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SoSpace.screen,
        SoSpace.s8,
        SoSpace.screen,
        SoSpace.s12,
      ),
      child: Row(
        children: [
          Flexible(
            child: SoButton.secondary(
              key: const Key('products_sync'),
              label: l10n.syncAction,
              icon: LucideIcons.refreshCw,
              size: SoButtonSize.small,
              onPressed: () => showSyncSheet(context),
            ),
          ),
          const SizedBox(width: SoSpace.s8),
          Flexible(
            child: SoButton.secondary(
              key: const Key('products_history'),
              label: l10n.productsHistory,
              icon: LucideIcons.history,
              size: SoButtonSize.small,
              onPressed: () => context.push(Routes.merchantSyncHistory),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchBar extends StatelessWidget implements PreferredSizeWidget {
  const _SearchBar({required this.child});

  final Widget child;

  @override
  Size get preferredSize =>
      const Size.fromHeight(SoSpace.s8 + SoSize.input + SoSpace.s12);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      SoSpace.screen,
      SoSpace.s8,
      SoSpace.screen,
      SoSpace.s12,
    ),
    child: child,
  );
}

/// Một thẻ trắng cách lề 16, các hàng chia bằng đường thụt 16 (như M-20).
/// Dựng lười từng hàng để danh sách dài không tốn bộ nhớ.
class _ProductList extends StatelessWidget {
  const _ProductList({required this.products});

  final List<UnifiedProduct> products;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final last = products.length - 1;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: SoSpace.screen),
      sliver: DecoratedSliver(
        decoration: SoShape.card(c),
        sliver: SliverList.separated(
          itemCount: products.length,
          separatorBuilder: (_, _) => const Divider(indent: SoSpace.s16),
          itemBuilder: (_, i) =>
              _ProductRow(product: products[i], first: i == 0, last: i == last),
        ),
      ),
    );
  }
}

/// Hàng sản phẩm: ảnh vuông 64 | tên, khoảng giá, "Khả dụng n · m SKU",
/// nhãn sàn đã liên kết + nhãn hết / sắp hết.
class _ProductRow extends StatelessWidget {
  const _ProductRow({
    required this.product,
    required this.first,
    required this.last,
  });

  final UnifiedProduct product;
  final bool first;
  final bool last;

  static const _imageSize = 64.0;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final p = product;
    final level = p.stockLevel;
    final tags = [
      for (final platform in p.linkedPlatforms)
        SoChannelTag(platform: platform),
      if (level?.label != null) StockLevelTag(level: level),
    ];
    return Material(
      type: MaterialType.transparency,
      // Hàng đầu/cuối bo theo góc thẻ để hiệu ứng chạm không tràn ra ngoài.
      shape: SoShape.squircle(
        BorderRadius.vertical(
          top: first ? const Radius.circular(SoRadius.lg) : Radius.zero,
          bottom: last ? const Radius.circular(SoRadius.lg) : Radius.zero,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('product_${p.id}'),
        onTap: () => context.push(Routes.merchantProductDetail(p.id)),
        child: Padding(
          padding: SoSpace.card,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SoProductImage(
                key: Key('product_image_${p.id}'),
                url: p.imageUrl,
                size: _imageSize,
                semanticLabel: p.name,
              ),
              const SizedBox(width: SoSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.titleMedium,
                    ),
                    const SizedBox(height: SoSpace.s4),
                    Text(
                      Formatters.vndRange(p.minPrice, p.maxPrice),
                      style: context.soText.money,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.productsRowMeta(
                        Formatters.number(p.totalAvailable),
                        p.skus.length,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: c.ink2,
                      ),
                    ),
                    if (tags.isNotEmpty) ...[
                      const SizedBox(height: SoSpace.s8),
                      Wrap(
                        spacing: SoSpace.s12,
                        runSpacing: SoSpace.s4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: tags,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cuối danh sách: đang tải thêm (khung xám) / lỗi + Thử lại.
class _ListFooter extends ConsumerWidget {
  const _ListFooter({required this.state});

  final CatalogListState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.loadingMore) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(
          SoSpace.screen,
          SoSpace.s12,
          SoSpace.screen,
          0,
        ),
        child: SoListGroup(children: [SoSkeletonList(count: 1)]),
      );
    }
    if (state.moreError == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SoSpace.screen,
        SoSpace.s12,
        SoSpace.screen,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.productsLoadMoreFailed,
              style: context.textTheme.bodySmall?.copyWith(
                color: context.soColors.ink2,
              ),
            ),
          ),
          SoButton.secondary(
            key: const Key('products_load_more_retry'),
            label: context.l10n.retry,
            size: SoButtonSize.small,
            onPressed: ref.read(catalogListProvider.notifier).loadMore,
          ),
        ],
      ),
    );
  }
}

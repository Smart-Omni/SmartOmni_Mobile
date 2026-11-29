import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/text_fold.dart';
import '../../../core/widgets/state_views.dart';
import '../../inventory/domain/inventory_item.dart';
import '../../inventory/presentation/inventory_providers.dart';
import '../../inventory/presentation/stock_ui.dart';
import '../domain/product.dart';
import '../domain/product_stock.dart';
import 'products_providers.dart';
import '../../../l10n/l10n.dart';

/// M-30 Sản phẩm: segmented Đang bán / Đã ẩn, tìm theo tên hoặc mã SKU,
/// nút "+" trên AppBar để thêm (không dùng FAB).
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  bool _showHidden = false;
  bool _searching = false;
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _matches(Product p) {
    final q = foldVietnamese(_searchCtrl.text.trim());
    if (q.isEmpty) return true;
    return foldVietnamese(p.name).contains(q) ||
        p.skus.any((s) => foldVietnamese(s.skuCode).contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(productsListProvider);
    // Tồn kho chỉ để gắn nhãn hết/sắp hết; chưa tải xong thì không hiện nhãn.
    final stock = ref.watch(showStockLabelsProvider)
        ? ref.watch(inventoryListProvider).value ?? const <InventoryItem>[]
        : const <InventoryItem>[];
    final products = async.value ?? const <Product>[];
    final activeCount = products.where((p) => p.active).length;

    return SoScaffold(
      onRefresh: async.hasValue
          ? () async {
              ref
                ..invalidate(productsListProvider)
                ..invalidate(inventoryListProvider);
              await ref.read(productsListProvider.future);
            }
          : null,
      scrollable: !async.isLoading || async.hasValue,
      appBar: SoAppBar.root(
        title: context.l10n.productsTitle,
        actions: [
          IconButton(
            key: const Key('products_search'),
            tooltip: _searching
                ? context.l10n.ordersCloseSearch
                : context.l10n.productsSearch,
            icon: Icon(_searching ? LucideIcons.x : LucideIcons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) _searchCtrl.clear();
            }),
          ),
          IconButton(
            key: const Key('products_add'),
            tooltip: context.l10n.productsAdd,
            icon: const Icon(LucideIcons.plus),
            onPressed: () => context.push(Routes.merchantProductCreate),
          ),
        ],
        bottom: _StickyBar(
          searching: _searching,
          child: Column(
            children: [
              if (_searching) ...[
                SizedBox(
                  height: SoSize.input,
                  child: TextField(
                    key: const Key('products_search_field'),
                    controller: _searchCtrl,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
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
                const SizedBox(height: SoSpace.s8),
              ],
              SoSegmented<bool>(
                key: const Key('products_segmented'),
                selected: _showHidden,
                onChanged: (v) => setState(() => _showHidden = v),
                segments: [
                  SoSegment(
                    value: false,
                    label: context.l10n.productsActiveCount(activeCount),
                  ),
                  SoSegment(
                    value: true,
                    label: context.l10n.productsHiddenCount(
                      products.length - activeCount,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      slivers: [
        switch (async) {
          AsyncData(:final value) => _ProductList(
            products: value
                .where((p) => p.active != _showHidden)
                .where(_matches)
                .toList(),
            stock: stock,
            searching: _searchCtrl.text.trim().isNotEmpty,
            showHidden: _showHidden,
            mockBanner: !ref.watch(productsUseRemoteProvider),
          ),
          AsyncError(:final error) => SliverToBoxAdapter(
            child: SoEmptyState.error(
              title: context.l10n.productLoadFailed,
              message: AsyncValueView.errorMessage(error),
              onAction: () => ref.invalidate(productsListProvider),
            ),
          ),
          _ => const SliverPadding(
            padding: SoSpace.page,
            sliver: SliverToBoxAdapter(
              child: SoListGroup(children: [SoSkeletonList(count: 5)]),
            ),
          ),
        },
      ],
    );
  }
}

/// Phần dính dưới AppBar (chung tấm kính): ô tìm (khi bật) + segmented.
class _StickyBar extends StatelessWidget implements PreferredSizeWidget {
  const _StickyBar({required this.searching, required this.child});

  final bool searching;
  final Widget child;

  @override
  Size get preferredSize => Size.fromHeight(
    SoSpace.s8 +
        (searching ? SoSize.input + SoSpace.s8 : 0) +
        // SoSegmented: viên 36 + rãnh 4 mỗi bên.
        SoSize.controlSmall +
        SoSpace.s8 +
        SoSpace.s12,
  );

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

/// Dải "Dữ liệu mẫu" của M-30 (widget để chữ theo ngôn ngữ đang dùng).
class _MockBanner extends StatelessWidget {
  const _MockBanner();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      SoSpace.screen,
      SoSpace.s8,
      SoSpace.screen,
      0,
    ),
    child: SoMockBanner(message: context.l10n.productsMockNote),
  );
}

class _ProductList extends StatelessWidget {
  const _ProductList({
    required this.products,
    required this.stock,
    required this.searching,
    required this.showHidden,
    required this.mockBanner,
  });

  final List<Product> products;
  final List<InventoryItem> stock;
  final bool searching;
  final bool showHidden;

  /// Danh sách là dữ liệu mẫu (chế độ mock).
  final bool mockBanner;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) {
      return SliverList.list(
        children: [
          if (mockBanner) const _MockBanner(),
          if (searching)
            SoEmptyState(
              icon: LucideIcons.searchX,
              title: context.l10n.productsNoMatch,
              message: context.l10n.productsNoMatchHint,
            )
          else if (showHidden)
            SoEmptyState(
              icon: LucideIcons.box,
              title: context.l10n.productsNoHidden,
            )
          else
            SoEmptyState(
              icon: LucideIcons.box,
              title: context.l10n.productsEmpty,
              message: context.l10n.productsEmptyHint,
              actionLabel: context.l10n.productsAdd,
              onAction: () => context.push(Routes.merchantProductCreate),
            ),
        ],
      );
    }
    return SliverList.list(
      children: [
        if (mockBanner) const _MockBanner(),
        const SizedBox(height: SoSpace.s12),
        // Một thẻ trắng bo lg cách lề 16; đường chia thụt vào 16 (như M-20).
        Container(
          margin: const EdgeInsets.symmetric(horizontal: SoSpace.screen),
          clipBehavior: Clip.antiAlias,
          decoration: SoShape.card(context.soColors),
          child: Column(
            children: [
              for (final (i, p) in products.indexed) ...[
                if (i > 0) const Divider(indent: SoSpace.s16),
                _ProductRow(product: p, level: productStockLevel(p, stock)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Hàng sản phẩm: ảnh 56×70, tên, "n SKU · mã-*", kênh | giá "từ", nhãn tồn.
class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.product, required this.level});

  final Product product;
  final StockLevel? level;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final p = product;
    final channels = [
      for (final platform in Platform.values)
        if (p.marketplaceUrls.containsKey(platform)) platform,
    ];
    return Material(
      color: c.surface,
      child: InkWell(
        key: Key('product_${p.id}'),
        onTap: () => context.push(Routes.merchantProductDetail(p.id)),
        child: Padding(
          padding: SoSpace.card,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 56,
                height: 70,
                decoration: BoxDecoration(
                  color: c.fill,
                  borderRadius: SoRadius.mdAll,
                ),
                child: Icon(
                  LucideIcons.image,
                  size: SoSize.iconSmall,
                  color: c.muted,
                ),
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
                    const SizedBox(height: 2),
                    Text(
                      '${p.skus.length} SKU · '
                      '${skuCodePattern([for (final s in p.skus) s.skuCode])}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.soText.code.copyWith(color: c.muted),
                    ),
                    if (channels.isNotEmpty) ...[
                      const SizedBox(height: SoSpace.s8),
                      Wrap(
                        spacing: SoSpace.s12,
                        runSpacing: SoSpace.s4,
                        children: [
                          for (final platform in channels)
                            SoChannelTag(platform: platform),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: SoSpace.s12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (p.minPrice != null) ...[
                    Text(
                      context.l10n.priceFromShort,
                      style: context.textTheme.bodySmall,
                    ),
                    Text(
                      Formatters.vnd(p.minPrice),
                      style: context.soText.money,
                    ),
                  ],
                  const SizedBox(height: SoSpace.s8),
                  StockLevelTag(level: level),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../domain/inventory_item.dart';
import 'inventory_providers.dart';
import 'stock_sheet.dart';
import 'stock_ui.dart';
import '../../../l10n/l10n.dart';

/// M-40 Tồn kho theo SKU. Chạm một SKU để đặt lại số tồn (sheet).
class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  InventoryFilter _filter = InventoryFilter.all;

  @override
  void initState() {
    super.initState();
    _filter = _takeIntent(ref.read(inventoryFilterIntentProvider)) ?? _filter;
  }

  /// Ý định lọc từ Tổng quan: dùng một lần rồi xóa.
  InventoryFilter? _takeIntent(InventoryFilter? intent) {
    if (intent == null) return null;
    Future.microtask(
      () => ref.read(inventoryFilterIntentProvider.notifier).clear(),
    );
    return intent;
  }

  Future<void> _adjust(InventoryItem item) async {
    final saved = await showStockSheet(context, item);
    if (saved == null || !mounted) return;
    ref.invalidate(inventoryListProvider);
    showSoToast(context, context.l10n.stockSaved(item.displayCode, saved));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(inventoryListProvider);
    ref.listen(inventoryFilterIntentProvider, (_, next) {
      if (_takeIntent(next) case final f?) setState(() => _filter = f);
    });
    return SoScaffold(
      appBar: SoAppBar.root(title: context.l10n.inventoryTitle),
      onRefresh: async.hasValue
          ? () async {
              reloadInventory(ref);
              await ref.read(inventoryListProvider.future);
            }
          : null,
      scrollable: !async.isLoading || async.hasValue,
      slivers: [
        switch (async) {
          AsyncData(:final value) => _InventoryBody(
            items: value,
            filter: _filter,
            onFilter: (f) => setState(() => _filter = f),
            onTap: _adjust,
            stockRemote: ref.watch(inventoryUseRemoteProvider),
          ),
          AsyncError(:final error) => SliverToBoxAdapter(
            child: SoEmptyState.error(
              title: context.l10n.inventoryLoadFailed,
              message: AsyncValueView.errorMessage(error),
              onAction: () => reloadInventory(ref),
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

class _InventoryBody extends StatelessWidget {
  const _InventoryBody({
    required this.items,
    required this.filter,
    required this.onFilter,
    required this.onTap,
    required this.stockRemote,
  });

  final List<InventoryItem> items;
  final InventoryFilter filter;
  final ValueChanged<InventoryFilter> onFilter;
  final ValueChanged<InventoryItem> onTap;

  /// Tồn kho gọi API thật: không hiện dải "Dữ liệu mẫu".
  final bool stockRemote;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final totals = inventoryTotals(items);
    final visible = items.where(filter.matches).toList();

    return SliverList.list(
      children: [
        if (!stockRemote)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              SoSpace.screen,
              SoSpace.s8,
              SoSpace.screen,
              0,
            ),
            child: SoMockBanner(message: context.l10n.inventoryMockNote),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            SoSpace.screen,
            SoSpace.s16,
            SoSpace.screen,
            0,
          ),
          child: Container(
            padding: const EdgeInsets.all(SoSpace.s16),
            decoration: SoShape.card(c),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.l10n.inventoryTotal(items.length),
                  style: context.textTheme.bodySmall?.copyWith(
                    color: context.soColors.ink2,
                  ),
                ),
                const SizedBox(height: SoSpace.s12),
                SoStockMeter(
                  key: const Key('inventory_total_meter'),
                  onHand: totals.onHand,
                  reserved: totals.reserved,
                ),
              ],
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(
            SoSpace.screen,
            SoSpace.s16,
            SoSpace.screen,
            SoSpace.s12,
          ),
          child: Row(
            children: [
              for (final (i, f) in InventoryFilter.values.indexed) ...[
                if (i > 0) const SizedBox(width: SoSpace.s8),
                SoFilterChip(
                  key: Key('stock_filter_${f.name}'),
                  label: f.label,
                  count: items.where(f.matches).length,
                  selected: filter == f,
                  onSelected: () => onFilter(f),
                ),
              ],
            ],
          ),
        ),
        if (visible.isEmpty)
          SoEmptyState(
            icon: LucideIcons.packageCheck,
            title: filter == InventoryFilter.all
                ? context.l10n.inventoryEmpty
                : context.l10n.inventoryNoAttention,
            message: filter == InventoryFilter.all
                ? context.l10n.inventoryEmptyHint
                : context.l10n.inventoryAllGood,
          )
        else
          // Một thẻ trắng bo lg cách lề 16; đường chia thụt vào 16 (như M-20).
          Container(
            margin: const EdgeInsets.symmetric(horizontal: SoSpace.screen),
            clipBehavior: Clip.antiAlias,
            decoration: SoShape.card(c),
            child: Column(
              children: [
                for (final (i, item) in visible.indexed) ...[
                  if (i > 0) const Divider(indent: SoSpace.s16),
                  _StockRow(item: item, onTap: () => onTap(item)),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Hàng SKU: tên · biến thể, CodeTag, thanh mini | số có thể bán + nhãn mức.
class _StockRow extends StatelessWidget {
  const _StockRow({required this.item, required this.onTap});

  final InventoryItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final title = [item.productName, ?item.variantName].join(' · ');
    return Material(
      color: c.surface,
      child: InkWell(
        key: Key('stock_${item.skuId}'),
        onTap: onTap,
        child: Padding(
          padding: SoSpace.card,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.titleMedium,
                    ),
                    // SKU không khớp sản phẩm nào: chỉ có "SKU #id", không mã.
                    if (item.skuCode.isNotEmpty) ...[
                      const SizedBox(height: SoSpace.s4),
                      SoCodeTag(item.skuCode),
                    ],
                    const SizedBox(height: SoSpace.s8),
                    SoStockMeter.mini(
                      onHand: item.quantityOnHand,
                      reserved: item.reservedQuantity,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: SoSpace.s16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Formatters.number(item.available),
                    style: context.soText.money.copyWith(
                      color: item.level.numberColor(c),
                    ),
                  ),
                  Text(
                    context.l10n.sellable,
                    style: context.textTheme.bodySmall,
                  ),
                  const SizedBox(height: SoSpace.s4),
                  StockLevelTag(level: item.level),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

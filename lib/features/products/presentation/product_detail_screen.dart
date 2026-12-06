import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../account/presentation/account_widgets.dart';
import '../../inventory/presentation/stock_ui.dart';
import '../../marketplace/presentation/marketplace_oauth.dart';
import '../domain/catalog.dart';
import '../domain/product.dart' show skuCodePattern;
import 'catalog_providers.dart';
import 'cost_price_sheet.dart';
import '../../../l10n/l10n.dart';

/// Trang Sản phẩm trên web, nơi ghép nối SKU với listing của sàn.
final webProductsUrl = Uri.parse(
  'https://smartomni.ap.vn/merchant/manager/products',
);

/// Mở [url] ngoài app; không mở được thì báo toast.
Future<void> _open(BuildContext context, WidgetRef ref, String url) async {
  final uri = Uri.tryParse(url);
  final ok = uri != null && await ref.read(urlOpenerProvider)(uri);
  if (!ok && context.mounted) showSoToast(context, context.l10n.linkOpenFailed);
}

/// M-31 Chi tiết sản phẩm (Merchant): ảnh lớn, tên, mô tả, danh mục, link
/// sàn; mỗi SKU: giá bán, giá vốn (chạm để sửa), tồn khả dụng, liên kết từng
/// sàn, nút "Dự báo". Ghép nối SKU làm trên web.
class ProductDetailScreen extends ConsumerWidget {
  const ProductDetailScreen({super.key, required this.productId});

  final int productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(catalogProductProvider(productId));
    final product = async.value;
    final mock = !ref.watch(catalogUseRemoteProvider);

    return SoScaffold(
      scrollable: product != null || async.hasError,
      appBar: SoAppBar(
        title: context.l10n.productDetailTitle,
        subtitle: product == null || product.skus.isEmpty
            ? null
            : skuCodePattern([for (final s in product.skus) s.skuCode]),
        subtitleIsCode: true,
      ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: switch ((product, async.error)) {
            (final UnifiedProduct p, _) => _Body(product: p, mock: mock),
            (_, final Object error) => SliverToBoxAdapter(
              child: SoEmptyState.error(
                title: context.l10n.productLoadFailed,
                message: AsyncValueView.errorMessage(error),
                onAction: () =>
                    ref.invalidate(catalogProductProvider(productId)),
              ),
            ),
            _ => const _Skeleton(),
          },
        ),
      ],
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.product, required this.mock});

  final UnifiedProduct product;
  final bool mock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = product;
    return SliverList.list(
      children: [
        if (mock) ...[
          SoMockBanner(message: context.l10n.productDetailMockNote),
          const SizedBox(height: SoSpace.s16),
        ],
        _HeaderCard(product: p),
        GroupTitle('SKU · ${p.skus.length}'),
        if (p.skus.isEmpty)
          Container(
            padding: SoSpace.card,
            decoration: SoShape.card(context.soColors),
            child: Text(
              context.l10n.productNoSkus,
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.soColors.ink2,
              ),
            ),
          )
        else ...[
          Text(
            context.l10n.productSkuTapHint,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.soColors.ink2,
            ),
          ),
          const SizedBox(height: SoSpace.sectionTitle),
          for (final (i, sku) in p.skus.indexed) ...[
            if (i > 0) const SizedBox(height: SoSpace.cardGap),
            _SkuCard(productId: p.id, sku: sku),
          ],
        ],
        const SizedBox(height: SoSpace.group),
        SoListGroup(
          children: [
            SoListRow(
              key: const Key('product_bind_on_web'),
              icon: LucideIcons.link,
              title: context.l10n.productBindOnWeb,
              subtitle: context.l10n.productBindOnWebHint,
              trailing: Icon(
                LucideIcons.externalLink,
                size: SoSize.iconSmall,
                color: context.soColors.muted,
              ),
              onTap: () => _open(context, ref, webProductsUrl.toString()),
            ),
          ],
        ),
      ],
    );
  }
}

/// Thẻ đầu: ảnh vuông lớn, tên, danh mục, mô tả, khoảng giá, nút mở trên sàn.
class _HeaderCard extends ConsumerWidget {
  const _HeaderCard({required this.product});

  final UnifiedProduct product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.soColors;
    final p = product;
    final links = [
      for (final platform in Platform.values)
        if (p.productUrlFor(platform) case final url?) (platform, url),
    ];
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: SoShape.card(c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoProductImage(
            key: const Key('product_detail_image'),
            url: p.imageUrl,
            borderRadius: BorderRadius.zero,
            iconSize: 40,
            semanticLabel: p.name,
          ),
          Padding(
            padding: SoSpace.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (p.category != null) ...[
                  Text(
                    p.category!,
                    style: context.textTheme.bodySmall?.copyWith(color: c.ink2),
                  ),
                  const SizedBox(height: SoSpace.s4),
                ],
                Text(p.name, style: context.textTheme.titleLarge),
                if (p.description != null) ...[
                  const SizedBox(height: SoSpace.s8),
                  Text(
                    p.description!,
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: c.ink2,
                    ),
                  ),
                ],
                const SizedBox(height: SoSpace.s12),
                Text(
                  Formatters.vndRange(p.minPrice, p.maxPrice),
                  style: context.soText.metric,
                ),
                const SizedBox(height: SoSpace.s4),
                Text(
                  context.l10n.productsRowMeta(
                    Formatters.number(p.totalAvailable),
                    p.skus.length,
                  ),
                  style: context.textTheme.bodySmall?.copyWith(color: c.ink2),
                ),
                if (links.isNotEmpty) ...[
                  const SizedBox(height: SoSpace.s16),
                  Wrap(
                    spacing: SoSpace.s8,
                    runSpacing: SoSpace.s8,
                    children: [
                      for (final (platform, url) in links)
                        SoButton.outline(
                          key: Key('product_open_${platform.name}'),
                          label: context.l10n.productOpenOn(platform.label),
                          icon: LucideIcons.externalLink,
                          size: SoButtonSize.small,
                          onPressed: () => _open(context, ref, url),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Thẻ một SKU. Chạm thẻ (hoặc nút "Giá vốn") mở sheet sửa giá vốn.
class _SkuCard extends ConsumerWidget {
  const _SkuCard({required this.productId, required this.sku});

  final int productId;
  final UnifiedSku sku;

  Future<void> _editCost(BuildContext context) async {
    final saved = await showCostPriceSheet(
      context,
      productId: productId,
      sku: sku,
    );
    if (saved == true && context.mounted) {
      showSoToast(context, context.l10n.costPriceUpdated);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.soColors;
    return DecoratedBox(
      decoration: SoShape.card(c),
      child: Material(
        type: MaterialType.transparency,
        shape: SoShape.squircle(SoRadius.lgAll),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('sku_${sku.id}'),
          onTap: () => _editCost(context),
          child: Padding(
            padding: SoSpace.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Không có tên biến thể thì chỉ hiện mã ở SoCodeTag.
                if (sku.variantName != null) ...[
                  Text(
                    sku.variantName!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.titleMedium,
                  ),
                  const SizedBox(height: SoSpace.s4),
                ],
                Wrap(
                  spacing: SoSpace.s8,
                  runSpacing: SoSpace.s4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SoCodeTag(sku.skuCode),
                    StockLevelTag(level: sku.level),
                  ],
                ),
                const SizedBox(height: SoSpace.s12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Figure(
                      label: context.l10n.skuSellingPrice,
                      value: Formatters.vnd(sku.basePrice),
                    ),
                    const SizedBox(width: SoSpace.s8),
                    _Figure(
                      key: Key('sku_cost_value_${sku.id}'),
                      label: context.l10n.skuCostPrice,
                      value: sku.costPrice == null
                          ? context.l10n.skuCostPriceEmpty
                          : Formatters.vnd(sku.costPrice),
                      muted: sku.costPrice == null,
                    ),
                    const SizedBox(width: SoSpace.s8),
                    _Figure(
                      label: context.l10n.skuAvailable,
                      value: Formatters.number(sku.availableQuantity),
                      color: sku.level.numberColor(c),
                    ),
                  ],
                ),
                const SizedBox(height: SoSpace.s12),
                const Divider(height: 1),
                for (final platform in Platform.values)
                  _MappingRow(
                    platform: platform,
                    mapping: sku.mappingFor(platform),
                  ),
                const SizedBox(height: SoSpace.s4),
                Wrap(
                  spacing: SoSpace.s8,
                  runSpacing: SoSpace.s8,
                  children: [
                    SoButton.secondary(
                      key: Key('sku_cost_${sku.id}'),
                      label: context.l10n.skuEditCost,
                      icon: LucideIcons.pencil,
                      size: SoButtonSize.small,
                      onPressed: () => _editCost(context),
                    ),
                    SoButton.secondary(
                      key: Key('sku_forecast_${sku.id}'),
                      label: context.l10n.skuForecast,
                      leading: const SoAiLabel(),
                      size: SoButtonSize.small,
                      onPressed: () =>
                          context.push(Routes.merchantAiForecast(sku.id)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ô số: nhãn nhỏ ở trên, giá trị `money` ở dưới. Chia đều bề ngang, chữ dài
/// thì xuống dòng (không tràn ở 360dp).
class _Figure extends StatelessWidget {
  const _Figure({
    super.key,
    required this.label,
    required this.value,
    this.muted = false,
    this.color,
  });

  final String label;
  final String value;
  final bool muted;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: context.textTheme.bodySmall?.copyWith(color: c.ink2),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: muted
                ? context.textTheme.bodyMedium?.copyWith(color: c.muted)
                : context.soText.money.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

/// Một sàn của SKU: "Đã liên kết" + giá sàn, trạng thái, lần đồng bộ cuối và
/// nút mở listing; hoặc "Chưa liên kết".
class _MappingRow extends ConsumerWidget {
  const _MappingRow({required this.platform, required this.mapping});

  final Platform platform;
  final MarketplaceMapping? mapping;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.soColors;
    final m = mapping;
    final details = m == null
        ? null
        : [
            if (m.platformPrice != null)
              context.l10n.mappingPlatformPrice(
                Formatters.vnd(m.platformPrice),
              ),
            ?m.externalStatus,
            if (m.lastSyncedAt != null)
              context.l10n.mappingLastSynced(
                Formatters.dateTime(m.lastSyncedAt),
              ),
          ].join(' · ');
    final url = m?.productUrl;
    return Padding(
      key: Key('mapping_${platform.name}'),
      padding: const EdgeInsets.only(top: SoSpace.s12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: SoSpace.s8,
                  runSpacing: SoSpace.s4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SoChannelTag(platform: platform),
                    SoStatusTag(
                      label: m == null
                          ? context.l10n.mappingNotLinked
                          : context.l10n.mappingLinked,
                      status: m == null ? SoStatus.neutral : SoStatus.success,
                    ),
                  ],
                ),
                if (details != null && details.isNotEmpty) ...[
                  const SizedBox(height: SoSpace.s4),
                  Text(
                    details,
                    style: context.textTheme.bodySmall?.copyWith(color: c.ink2),
                  ),
                ],
              ],
            ),
          ),
          if (url != null)
            IconButton(
              key: Key('mapping_open_${platform.name}'),
              tooltip: context.l10n.productOpenOn(platform.label),
              icon: const Icon(
                LucideIcons.externalLink,
                size: SoSize.iconSmall,
              ),
              onPressed: () => _open(context, ref, url),
            ),
        ],
      ),
    );
  }
}

/// Skeleton cùng hình ảnh lớn + thẻ SKU.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    return SliverList.list(
      children: [
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: SoShape.card(context.soColors),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: SoSkeleton(height: double.infinity, radius: 0),
              ),
              Padding(
                padding: SoSpace.card,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SoSkeleton(width: 200, height: 28),
                    SizedBox(height: SoSpace.s8),
                    SoSkeleton(height: 16),
                    SizedBox(height: SoSpace.s12),
                    SoSkeleton(width: 140, height: 40),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: SoSpace.group + 26 + SoSpace.s8),
        const SoListGroup(children: [SoSkeletonList(count: 3)]),
      ],
    );
  }
}

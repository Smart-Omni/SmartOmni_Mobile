import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../customer_shop/presentation/customer_shop_providers.dart';
import '../../customer_shop/presentation/no_shop_state.dart';
import '../../loyalty/domain/loyalty_rules.dart';
import '../data/storefront_repositories.dart';
import '../domain/storefront_repository.dart';
import '../../../l10n/l10n.dart';

/// `true`: C-10 / C-11 gọi catalog công khai của BE; `false`: dữ liệu mẫu,
/// hiện `SoMockBanner`.
final storefrontUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.storefront),
);

final storefrontRepositoryProvider = Provider<StorefrontRepository>(
  (ref) => ref.watch(storefrontUseRemoteProvider)
      ? StorefrontRemoteRepository(ref.watch(dioProvider))
      : StorefrontMockRepository(),
);

/// Subdomain cửa hàng khách đang xem; `null` = chưa có cửa hàng đang xem
/// (phiên chưa gắn cửa hàng, hoặc cửa hàng không có trong danh sách).
///
/// Lấy từ phiên (`subdomain` trong JWT, đổi khi chuyển cửa hàng ở C-00),
/// thiếu thì dùng mã của cửa hàng đang xem.
final storefrontSubdomainProvider = FutureProvider.autoDispose<String?>((
  ref,
) async {
  final (tenantId, subdomain) = ref.watch(
    currentSessionProvider.select((s) => (s?.tenantId, s?.subdomain)),
  );
  if (tenantId == null) return null;
  final shop = await ref.watch(currentShopProvider.future);
  if (shop == null) return null;
  return subdomain ?? shop.code;
});

/// Trang [page] (từ 0) của C-10.
final storefrontPageProvider = FutureProvider.autoDispose
    .family<PageResult<StorefrontProduct>, int>((ref, page) async {
      final subdomain = await ref.watch(storefrontSubdomainProvider.future);
      if (subdomain == null) {
        return const PageResult(
          items: [],
          page: 0,
          size: storefrontPageSize,
          totalElements: 0,
          totalPages: 0,
        );
      }
      return ref
          .watch(storefrontRepositoryProvider)
          .listProducts(subdomain, page: page);
    });

/// Số trang C-10 đang hiện; "Xem thêm" thì tăng. Đổi cửa hàng thì về 1.
class StorefrontPageCount extends Notifier<int> {
  @override
  int build() {
    ref.watch(storefrontSubdomainProvider);
    return 1;
  }

  void more() => state++;
}

final storefrontPageCountProvider =
    NotifierProvider.autoDispose<StorefrontPageCount, int>(
      StorefrontPageCount.new,
    );

final storefrontProductProvider = FutureProvider.autoDispose
    .family<StorefrontProduct, int>((ref, id) async {
      final subdomain = await ref.watch(storefrontSubdomainProvider.future);
      if (subdomain == null) {
        throw ApiException(
          type: ApiErrorType.notFound,
          message: appL10n.noShopError,
        );
      }
      return ref.watch(storefrontRepositoryProvider).getProduct(subdomain, id);
    });

/// C-10 Sản phẩm (DESIGN.md mục 8b): SoShopSwitcher + "Hỏi AI" trên thanh,
/// tiêu đề lớn "Sản phẩm", lưới 2 cột (ảnh, tên, giá, còn / hết hàng, sàn),
/// "Xem thêm" khi BE còn trang. Khách KHÔNG mua trên SmartOmni mà được chuyển
/// sang Shopee / TikTok Shop (C-11).
class StorefrontScreen extends ConsumerWidget {
  const StorefrontScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref
      ..invalidate(myShopsProvider)
      ..invalidate(storefrontPageProvider)
      ..invalidate(storefrontPageCountProvider);
    await ref.read(storefrontPageProvider(0).future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shopAsync = ref.watch(currentShopProvider);
    final shop = shopAsync.value;
    final subdomainAsync = ref.watch(storefrontSubdomainProvider);
    final remote = ref.watch(storefrontUseRemoteProvider);
    final count = ref.watch(storefrontPageCountProvider);
    final pages = [
      for (var i = 0; i < count; i++) ref.watch(storefrontPageProvider(i)),
    ];
    final first = pages.first;
    final products = first.value == null
        ? null
        : [
            for (final page in pages)
              if (page.value case final p?) ...p.items,
          ];
    final last = pages.last;
    final noShop = subdomainAsync.hasValue && subdomainAsync.value == null;

    return SoScaffold(
      appBar: SoAppBar.root(
        title: context.l10n.productsTitle,
        leading: shop == null
            ? null
            : SoShopSwitcher(
                key: const Key('shop_switcher'),
                name: shop.name,
                onTap: () => context.push(Routes.customerShops),
              ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: SoSpace.s12),
            child: SoButton.secondary(
              key: const Key('ask_ai'),
              label: context.l10n.askAi,
              icon: LucideIcons.messageCircle,
              size: SoButtonSize.small,
              onPressed: () => context.push(Routes.customerChat),
            ),
          ),
        ],
      ),
      onRefresh: products != null ? () => _refresh(ref) : null,
      scrollable: products != null || first.hasError,
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: noShop
              ? const SliverToBoxAdapter(child: NoShopState())
              : products != null
              ? SliverMainAxisGroup(
                  slivers: [
                    if (!remote)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: SoSpace.s16),
                          child: SoMockBanner(
                            message: context.l10n.storefrontMockNote,
                          ),
                        ),
                      ),
                    if (products.isEmpty)
                      SliverToBoxAdapter(
                        child: SoEmptyState(
                          key: const Key('storefront_empty'),
                          icon: LucideIcons.box,
                          title: context.l10n.storefrontEmpty,
                        ),
                      )
                    else ...[
                      _ProductGrid(products: products),
                      SliverToBoxAdapter(
                        child: _MoreButton(
                          hasMore: last.value?.hasMore ?? false,
                          loading: count > 1 && last.isLoading,
                          failed: count > 1 && last.hasError,
                          onMore: () => ref
                              .read(storefrontPageCountProvider.notifier)
                              .more(),
                          onRetry: () =>
                              ref.invalidate(storefrontPageProvider(count - 1)),
                        ),
                      ),
                    ],
                  ],
                )
              : first.hasError || shopAsync.hasError || subdomainAsync.hasError
              ? SliverToBoxAdapter(
                  child: SoEmptyState.error(
                    title: context.l10n.productLoadFailed,
                    message: switch (first.error ??
                        subdomainAsync.error ??
                        shopAsync.error) {
                      final ApiException e => e.message,
                      _ => null,
                    },
                    onAction: () => ref
                      ..invalidate(myShopsProvider)
                      ..invalidate(storefrontPageProvider),
                  ),
                )
              : const _GridSkeleton(),
        ),
      ],
    );
  }
}

/// "Xem thêm" dưới lưới khi BE còn trang; lỗi trang sau thì cho thử lại.
class _MoreButton extends StatelessWidget {
  const _MoreButton({
    required this.hasMore,
    required this.loading,
    required this.failed,
    required this.onMore,
    required this.onRetry,
  });

  final bool hasMore;
  final bool loading;
  final bool failed;
  final VoidCallback onMore;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (failed) {
      return Padding(
        padding: const EdgeInsets.only(top: SoSpace.s16),
        child: SoButton.secondary(
          key: const Key('storefront_more_retry'),
          label: context.l10n.storefrontMoreRetry,
          icon: LucideIcons.refreshCw,
          expand: true,
          onPressed: onRetry,
        ),
      );
    }
    if (!hasMore && !loading) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: SoSpace.s16),
      child: SoButton.secondary(
        key: const Key('storefront_more'),
        label: context.l10n.storefrontMore,
        loading: loading,
        expand: true,
        onPressed: onMore,
      ),
    );
  }
}

/// Lưới 2 cột; hai thẻ cùng hàng cao bằng nhau (tên dài, chữ phóng to,
/// nhãn kênh xuống dòng đều không tràn).
class _ProductGrid extends StatelessWidget {
  const _ProductGrid({required this.products});

  final List<StorefrontProduct> products;

  @override
  Widget build(BuildContext context) {
    final rows = (products.length / 2).ceil();
    return SliverList.separated(
      itemCount: rows,
      separatorBuilder: (_, _) => const SizedBox(height: SoSpace.cardGap),
      itemBuilder: (_, row) {
        final i = row * 2;
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _ProductCard(product: products[i])),
              const SizedBox(width: SoSpace.cardGap),
              Expanded(
                child: i + 1 < products.length
                    ? _ProductCard(product: products[i + 1])
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Ảnh sản phẩm hoặc ô fill + icon khi không có / tải lỗi.
class _ProductImage extends StatelessWidget {
  const _ProductImage({required this.url, this.iconSize = 24});

  final String? url;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final placeholder = ColoredBox(
      color: c.fill,
      child: Center(
        child: Icon(
          LucideIcons.image,
          size: iconSize,
          color: c.muted,
          semanticLabel: context.l10n.productNoImage,
        ),
      ),
    );
    final u = url;
    if (u == null) return placeholder;
    return Image.network(
      u,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => placeholder,
      loadingBuilder: (_, child, progress) =>
          progress == null ? child : ColoredBox(color: c.fill),
    );
  }
}

/// Thẻ sản phẩm: ảnh 4:5, tên, giá "từ", hết hàng, kênh đang bán.
class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product});

  final StorefrontProduct product;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final p = product;
    final price = context.l10n.priceFrom(Formatters.vnd(p.minPrice));
    final stock = p.inStock ? '' : context.l10n.outOfStockSuffix;
    return DecoratedBox(
      decoration: SoShape.card(c),
      child: Material(
        type: MaterialType.transparency,
        shape: SoShape.squircle(SoRadius.lgAll),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('storefront_product_${p.id}'),
          onTap: () => context.push(Routes.customerProduct(p.id)),
          child: Semantics(
            button: true,
            label: '${p.name}, $price$stock',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 4 / 5,
                  child: _ProductImage(url: p.imageUrl),
                ),
                Padding(
                  padding: const EdgeInsets.all(SoSpace.s12),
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
                      Text(price, style: context.soText.money),
                      const SizedBox(height: SoSpace.s8),
                      // Chữ (không phải chip) để thẻ hẹp, chữ phóng to vẫn
                      // xuống dòng được.
                      if (!p.inStock) ...[
                        Text(
                          context.l10n.stockOut,
                          key: Key('storefront_out_${p.id}'),
                          style: context.textTheme.bodySmall?.copyWith(
                            color: c.ink2,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: SoSpace.s4),
                      ],
                      Wrap(
                        spacing: SoSpace.s8,
                        runSpacing: SoSpace.s4,
                        children: [
                          for (final platform in p.platforms)
                            SoChannelTag(platform: platform),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Skeleton cùng hình lưới 2 cột (2 hàng).
class _GridSkeleton extends StatelessWidget {
  const _GridSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget card() => Container(
      clipBehavior: Clip.antiAlias,
      decoration: SoShape.card(context.soColors),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 4 / 5,
            child: SoSkeleton(height: double.infinity, radius: 0),
          ),
          Padding(
            padding: EdgeInsets.all(SoSpace.s12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SoSkeleton(height: 16),
                SizedBox(height: SoSpace.s8),
                SoSkeleton(width: 96, height: 16),
              ],
            ),
          ),
        ],
      ),
    );
    Widget row() => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: card()),
        const SizedBox(width: SoSpace.cardGap),
        Expanded(child: card()),
      ],
    );
    return SliverList.list(
      children: [
        const SoSkeleton(height: 36, radius: SoRadius.capsule),
        const SizedBox(height: SoSpace.s16),
        row(),
        const SizedBox(height: SoSpace.cardGap),
        row(),
      ],
    );
  }
}

/// C-11 Chi tiết sản phẩm cho khách (DESIGN.md mục 8b): ảnh lớn tràn trên +
/// nút back kính; thẻ trắng bo trên 28 (tên, giá, chọn biến thể, giá từng
/// sàn, mô tả, banner điểm dự kiến); thanh dưới có nút "Mua trên …" của mỗi
/// sàn bán biến thể đang chọn (Shopee chính, TikTok Shop phụ), tắt khi hết
/// hàng hoặc không có link.
class StorefrontProductScreen extends ConsumerStatefulWidget {
  const StorefrontProductScreen({super.key, required this.productId});

  final int productId;

  @override
  ConsumerState<StorefrontProductScreen> createState() =>
      _StorefrontProductScreenState();
}

class _StorefrontProductScreenState
    extends ConsumerState<StorefrontProductScreen> {
  /// Biến thể khách chọn; `null` = biến thể mặc định.
  int? _variantId;

  Future<void> _open(String url) async {
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) showSoToast(context, context.l10n.linkOpenFailed);
  }

  StorefrontVariant? _selected(StorefrontProduct p) =>
      p.variants.where((v) => v.id == _variantId).firstOrNull ??
      p.defaultVariant;

  Widget? _buyBar(StorefrontVariant? variant) {
    final offers = [
      for (final platform in Platform.values) ?variant?.offerOn(platform),
    ];
    if (offers.isEmpty) return null;
    Widget button(StorefrontOffer o, {required bool primary}) {
      final key = Key('buy_${o.platform.name}');
      final label = context.l10n.buyOn(o.platform.label);
      final url = o.url;
      final onPressed = o.canBuy ? () => _open(url!) : null;
      return primary
          ? SoButton(key: key, label: label, onPressed: onPressed)
          : SoButton.secondary(key: key, label: label, onPressed: onPressed);
    }

    return SoActionBar(
      stacked: true,
      primary: button(offers.first, primary: true),
      secondary: offers.length > 1 ? button(offers[1], primary: false) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final productId = widget.productId;
    final async = ref.watch(storefrontProductProvider(productId));
    final product = async.value;
    final shopName = ref.watch(currentShopProvider).value?.name;
    final variant = product == null ? null : _selected(product);

    return SoAmbientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        bottomNavigationBar: product == null ? null : _buyBar(variant),
        body: Stack(
          children: [
            CustomScrollView(
              physics: product != null || async.hasError
                  ? const AlwaysScrollableScrollPhysics()
                  : const NeverScrollableScrollPhysics(),
              slivers: [
                if (product != null)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _ImageAndSheet(
                      imageUrl: product.imageUrl,
                      child: _Details(
                        product: product,
                        variant: variant,
                        shopName: shopName,
                        onVariant: (v) => setState(() => _variantId = v.id),
                        onAskAi: () => context.push(
                          Routes.customerChatAbout(
                            product.id,
                            variantId: variant?.id,
                          ),
                        ),
                      ),
                    ),
                  )
                else if (async.hasError)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _ImageAndSheet(
                      child: SoEmptyState.error(
                        title: context.l10n.productLoadFailed,
                        message: switch (async.error) {
                          final ApiException e => e.message,
                          _ => null,
                        },
                        onAction: () => ref.invalidate(
                          storefrontProductProvider(productId),
                        ),
                      ),
                    ),
                  )
                else
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: _ImageAndSheet(skeleton: true, child: _Skeleton()),
                  ),
              ],
            ),
            const _GlassBackButton(),
          ],
        ),
      ),
    );
  }
}

/// Ảnh 4:5 tràn hết bề ngang phía trên (cả dưới thanh trạng thái) và thẻ
/// trắng bo trên 28 trồi lên đè đáy ảnh 28, kéo dài tới cuối màn.
class _ImageAndSheet extends StatelessWidget {
  const _ImageAndSheet({
    required this.child,
    this.imageUrl,
    this.skeleton = false,
  });

  final Widget child;
  final String? imageUrl;
  final bool skeleton;

  static const _overlap = 28.0;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    // Ảnh tràn hết bề ngang màn. Không dùng LayoutBuilder: SliverFillRemaining
    // cần đo chiều cao tự nhiên, LayoutBuilder không hỗ trợ.
    final imageHeight = MediaQuery.sizeOf(context).width * 5 / 4;
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: imageHeight,
          child: skeleton
              ? ColoredBox(color: c.fill)
              : _ProductImage(url: imageUrl, iconSize: 48),
        ),
        Positioned(
          top: imageHeight - _overlap,
          left: 0,
          right: 0,
          bottom: 0,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: c.surface,
              shape: const RoundedSuperellipseBorder(
                borderRadius: SoRadius.sheetTop,
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            SoSpace.screen,
            imageHeight - _overlap + SoSpace.s24,
            SoSpace.screen,
            SoSpace.s24,
          ),
          child: child,
        ),
      ],
    );
  }
}

/// Nội dung thẻ trắng.
class _Details extends StatelessWidget {
  const _Details({
    required this.product,
    required this.variant,
    required this.shopName,
    required this.onVariant,
    required this.onAskAi,
  });

  final StorefrontProduct product;
  final StorefrontVariant? variant;
  final String? shopName;
  final ValueChanged<StorefrontVariant> onVariant;

  /// Mở C-12 hỏi về sản phẩm (và biến thể) đang xem.
  final VoidCallback onAskAi;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final p = product;
    final v = variant;
    final min = p.minPrice;
    final max = p.maxPrice;
    final points = v?.minPrice == null
        ? null
        : LoyaltyRules.pointsForAmount(v!.minPrice!);
    // "Standard" là tên BE tự đặt khi SKU không có biến thể: không cần chọn.
    final showVariants =
        p.variants.length > 1 ||
        (p.variants.length == 1 && p.variants.single.name != 'Standard');
    final small = context.textTheme.bodySmall;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(p.name, style: context.textTheme.titleLarge),
        const SizedBox(height: SoSpace.s8),
        Text(
          min == null || max == null || min == max
              ? Formatters.vnd(min)
              : '${Formatters.number(min)} – ${Formatters.vnd(max)}',
          key: const Key('product_price'),
          style: context.soText.metricSm,
        ),
        if (!p.inStock) ...[
          const SizedBox(height: SoSpace.s8),
          Align(
            alignment: Alignment.centerLeft,
            child: SoStatusTag(
              key: const Key('product_out_of_stock'),
              label: context.l10n.stockOut,
              status: SoStatus.neutral,
            ),
          ),
        ],
        if (showVariants) ...[
          const SizedBox(height: SoSpace.s20),
          Text(
            context.l10n.productVariant,
            style: context.textTheme.labelLarge?.copyWith(color: c.ink2),
          ),
          const SizedBox(height: SoSpace.s8),
          Wrap(
            spacing: SoSpace.s8,
            runSpacing: SoSpace.s8,
            children: [
              for (final variant in p.variants)
                SoFilterChip(
                  key: Key('variant_${variant.id}'),
                  label: variant.inStock
                      ? variant.name
                      : context.l10n.variantOutOfStock(variant.name),
                  selected: variant.id == v?.id,
                  onSelected: () => onVariant(variant),
                ),
            ],
          ),
        ],
        if (v != null) ...[
          const SizedBox(height: SoSpace.s16),
          Container(
            key: const Key('product_offers'),
            clipBehavior: Clip.antiAlias,
            decoration: ShapeDecoration(
              color: c.fill,
              shape: SoShape.squircle(SoRadius.lgAll),
            ),
            child: Column(
              children: [
                for (final (i, o) in v.offers.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  Padding(
                    key: Key('offer_${o.platform.name}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: SoSpace.s16,
                      vertical: SoSpace.s12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SoChannelTag(platform: o.platform),
                              Text(
                                Formatters.vnd(o.price),
                                style: context.soText.money,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: SoSpace.s8),
                        SoStatusTag(
                          label: !o.available
                              ? context.l10n.stockOut
                              : o.url == null
                              ? context.l10n.offerNoLink
                              : context.l10n.inStock,
                          status: o.canBuy
                              ? SoStatus.success
                              : SoStatus.neutral,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: SoSpace.s4),
          Text(
            context.l10n.offerPriceNote,
            style: small?.copyWith(color: c.ink2),
          ),
        ],
        const SizedBox(height: SoSpace.s16),
        Align(
          alignment: Alignment.centerLeft,
          child: SoButton.secondary(
            key: const Key('product_ask_ai'),
            label: context.l10n.askAiAboutProduct,
            icon: LucideIcons.messageCircle,
            size: SoButtonSize.small,
            onPressed: onAskAi,
          ),
        ),
        if (p.description case final description?) ...[
          const SizedBox(height: SoSpace.s20),
          // Mô tả dạng chữ thường (không hiểu HTML).
          Text(description, style: context.textTheme.bodyLarge),
        ],
        if (points != null && shopName != null) ...[
          const SizedBox(height: SoSpace.s20),
          SoBanner(
            key: const Key('product_points'),
            tone: SoBannerTone.info,
            title: context.l10n.storefrontPointsTitle(points, shopName!),
            message: context.l10n.storefrontPointsMessage,
          ),
        ],
      ],
    );
  }
}

/// Nút back tròn kính mỏng 36 nổi trên ảnh, dưới vùng an toàn, cách mép 16;
/// vùng chạm 48 (IconButton tự đệm 6 mỗi bên).
class _GlassBackButton extends StatelessWidget {
  const _GlassBackButton();

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final insets = MediaQuery.paddingOf(context);
    return Positioned(
      top: insets.top + SoSpace.s8 - 6,
      left: insets.left + SoSpace.s16 - 6,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const SoGlass(
            level: SoGlassLevel.thin,
            borderRadius: SoRadius.capsuleAll,
            child: SizedBox.square(dimension: SoSize.controlSmall),
          ),
          IconButton(
            key: const Key('product_back'),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            style: IconButton.styleFrom(
              foregroundColor: c.ink,
              fixedSize: const Size.square(SoSize.controlSmall),
              minimumSize: const Size.square(SoSize.controlSmall),
            ),
            icon: const Icon(LucideIcons.chevronLeft, size: SoSize.iconSmall),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }
}

/// Skeleton nội dung thẻ trắng.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SoSkeleton(width: 220, height: 24),
        SizedBox(height: SoSpace.s12),
        SoSkeleton(width: 160, height: 24),
        SizedBox(height: SoSpace.s20),
        SoSkeleton(height: 14),
        SizedBox(height: SoSpace.s8),
        SoSkeleton(height: 14),
      ],
    );
  }
}

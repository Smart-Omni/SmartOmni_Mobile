import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/network/api_exception.dart';
import '../domain/customer_shop.dart';
import 'customer_shop_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import 'shop_code_lookup.dart';
import 'shop_tier_badge.dart';
import '../../../l10n/l10n.dart';

/// Mở sheet "Thêm cửa hàng" (C-00, C-40). Tham gia xong: cửa hàng mới thành
/// cửa hàng đang xem, về C-10 kèm toast.
Future<void> showAddShopSheet(BuildContext context) async {
  final joined = await showSoBottomSheet<CustomerShop>(
    context: context,
    builder: (_) => const _AddShopSheet(),
  );
  if (joined == null || !context.mounted) return;
  // Toast đi qua ScaffoldMessenger nên vẫn hiện ở C-10 sau khi chuyển màn.
  showSoToast(context, context.l10n.shopJoined(joined.name));
  context.go(Routes.customerShop);
}

/// Rời C-00 về C-10: C-00 mở bằng push thì pop, là màn gốc (phiên chưa gắn
/// cửa hàng) thì đi tới C-10.
void _leaveShops(BuildContext context) =>
    context.canPop() ? context.pop() : context.go(Routes.customerShop);

/// C-00 Cửa hàng của bạn (DESIGN.md mục 8b): danh sách cửa hàng đã tham
/// gia, chạm để chuyển cửa hàng (đổi token qua `switch-shop`); "Thêm cửa
/// hàng" mở sheet nhập mã.
class CustomerShopsScreen extends ConsumerStatefulWidget {
  const CustomerShopsScreen({super.key});

  @override
  ConsumerState<CustomerShopsScreen> createState() =>
      _CustomerShopsScreenState();
}

class _CustomerShopsScreenState extends ConsumerState<CustomerShopsScreen> {
  /// Cửa hàng đang chuyển sang (chờ BE cấp token mới).
  int? _switching;

  Future<void> _select(CustomerShop shop, {required bool current}) async {
    if (_switching != null) return;
    if (shop.locked) {
      showSoToast(context, context.l10n.shopLockedError);
      return;
    }
    if (current) {
      _leaveShops(context);
      return;
    }
    setState(() => _switching = shop.tenantId);
    try {
      await ref.read(authControllerProvider.notifier).switchShop(shop.code);
      if (mounted) _leaveShops(context);
    } catch (e) {
      // Lỗi (vd. TENANT_LOCKED): giữ cửa hàng cũ, báo lỗi.
      if (mounted) {
        showSoToast(
          context,
          e is ApiException ? e.message : context.l10n.errCheckConnection,
        );
      }
    } finally {
      if (mounted) setState(() => _switching = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shopsAsync = ref.watch(myShopsProvider);
    final current = ref.watch(currentShopProvider).value;
    final shops = shopsAsync.value;
    final remote = ref.watch(customerShopUseRemoteProvider);

    return SoScaffold(
      appBar: SoAppBar(title: context.l10n.shopsTitle),
      scrollable: shops != null || shopsAsync.hasError,
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: shops != null
              ? SliverList.list(
                  children: [
                    if (!remote) ...[
                      SoMockBanner(message: context.l10n.shopsMockNote),
                      const SizedBox(height: SoSpace.s16),
                    ],
                    if (shops.isEmpty) ...[
                      SoEmptyState(
                        icon: LucideIcons.store,
                        title: context.l10n.noShopTitle,
                        message: context.l10n.noShopMessage,
                        actionLabel: context.l10n.shopAdd,
                        onAction: () => showAddShopSheet(context),
                      ),
                      const SizedBox(height: SoSpace.s16),
                      SoButton.secondary(
                        key: const Key('shops_scan'),
                        label: context.l10n.shopScanTitle,
                        icon: LucideIcons.scanLine,
                        expand: true,
                        onPressed: () => context.push(Routes.shopScan),
                      ),
                    ] else ...[
                      for (final (i, shop) in shops.indexed) ...[
                        if (i > 0) const SizedBox(height: SoSpace.cardGap),
                        _ShopCard(
                          shop: shop,
                          current: shop.tenantId == current?.tenantId,
                          switching: _switching == shop.tenantId,
                          onTap: () => _select(
                            shop,
                            current: shop.tenantId == current?.tenantId,
                          ),
                        ),
                      ],
                      const SizedBox(height: SoSpace.s16),
                      Row(
                        children: [
                          Expanded(
                            child: SoButton.secondary(
                              key: const Key('shops_add'),
                              label: context.l10n.shopAdd,
                              icon: LucideIcons.plus,
                              expand: true,
                              onPressed: () => showAddShopSheet(context),
                            ),
                          ),
                          const SizedBox(width: SoSpace.s12),
                          Expanded(
                            child: SoButton.secondary(
                              key: const Key('shops_scan'),
                              label: context.l10n.shopScanButton,
                              icon: LucideIcons.scanLine,
                              expand: true,
                              onPressed: () => context.push(Routes.shopScan),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                )
              : shopsAsync.hasError
              ? SliverToBoxAdapter(
                  child: SoEmptyState.error(
                    title: context.l10n.accountShopsLoadFailed,
                    message: shopsAsync.error is ApiException
                        ? (shopsAsync.error! as ApiException).message
                        : null,
                    onAction: () => ref.invalidate(myShopsProvider),
                  ),
                )
              : const _Skeleton(),
        ),
      ],
    );
  }
}

/// Thẻ một cửa hàng: logo tròn, tên, hạng, điểm. Cửa hàng đang xem: viền
/// brand + nhãn "Đang xem".
class _ShopCard extends StatelessWidget {
  const _ShopCard({
    required this.shop,
    required this.current,
    required this.onTap,
    this.switching = false,
  });

  final CustomerShop shop;
  final bool current;

  /// Đang chờ BE cấp token cho cửa hàng này.
  final bool switching;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final shape = RoundedSuperellipseBorder(
      borderRadius: SoRadius.lgAll,
      side: current ? BorderSide(color: c.brand, width: 2) : BorderSide.none,
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: c.surface,
        shape: shape,
        shadows: SoShadow.card(c.shadowTint),
      ),
      child: Material(
        type: MaterialType.transparency,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('shop_${shop.tenantId}'),
          onTap: onTap,
          child: Semantics(
            selected: current,
            child: Padding(
              padding: SoSpace.card,
              child: Row(
                children: [
                  SoShopLogo(name: shop.name, logoUrl: shop.logoUrl),
                  const SizedBox(width: SoSpace.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          shop.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.titleMedium,
                        ),
                        const SizedBox(height: SoSpace.s4),
                        Wrap(
                          spacing: SoSpace.s8,
                          runSpacing: SoSpace.s4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            ShopTierBadge(shop: shop),
                            Text(
                              context.l10n.pointsCount(shop.points),
                              style: context.textTheme.bodySmall?.copyWith(
                                color: c.ink2,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (switching) ...[
                    const SizedBox(width: SoSpace.s8),
                    SizedBox.square(
                      key: const Key('shop_switching'),
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: c.brand,
                      ),
                    ),
                  ] else if (shop.locked) ...[
                    const SizedBox(width: SoSpace.s8),
                    SoStatusTag(
                      key: const Key('shop_locked'),
                      label: context.l10n.shopLockedTag,
                      status: SoStatus.warning,
                    ),
                  ] else if (current) ...[
                    const SizedBox(width: SoSpace.s8),
                    SoStatusTag(
                      key: const Key('shop_current'),
                      label: context.l10n.aiViewing,
                      status: SoStatus.brand,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sheet "Thêm cửa hàng": nhập mã (tự tra sau khi ngừng gõ 0,5 giây), thẻ
/// kết quả, lỗi dưới ô; Hủy / Tham gia cửa hàng.
class _AddShopSheet extends ConsumerStatefulWidget {
  const _AddShopSheet();

  @override
  ConsumerState<_AddShopSheet> createState() => _AddShopSheetState();
}

class _AddShopSheetState extends ConsumerState<_AddShopSheet> {
  ShopPreview? _preview;
  String? _joinError;
  bool _joining = false;

  Future<void> _join() async {
    final preview = _preview;
    if (preview == null || _joining) return;
    setState(() => _joining = true);
    try {
      // Tham gia = chuyển cửa hàng: BE tạo membership nếu chưa có và cấp
      // token mới mang tenant của cửa hàng đó.
      await ref.read(authControllerProvider.notifier).switchShop(preview.code);
      final shop = await ref.read(currentShopProvider.future);
      if (mounted) Navigator.pop(context, shop);
    } catch (e) {
      if (mounted) {
        setState(
          () => _joinError = e is ApiException
              ? e.message
              : context.l10n.errCheckConnection,
        );
      }
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SoBottomSheet(
      title: context.l10n.shopAdd,
      secondary: SoButton.secondary(
        key: const Key('add_shop_cancel'),
        label: context.l10n.cancel,
        onPressed: _joining ? null : () => Navigator.pop(context),
      ),
      primary: SoButton(
        key: const Key('add_shop_join'),
        label: context.l10n.shopJoin,
        loading: _joining,
        onPressed: _preview == null ? null : _join,
      ),
      child: ShopCodeLookup(
        keyPrefix: 'add_shop',
        errorText: _joinError,
        onChanged: (preview) => setState(() {
          _preview = preview;
          _joinError = null;
        }),
      ),
    );
  }
}

/// Skeleton cùng hình hai thẻ cửa hàng.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    Widget card() => Container(
      padding: SoSpace.card,
      decoration: SoShape.card(context.soColors),
      child: const Row(
        children: [
          SoSkeleton(width: 40, height: 40, radius: 20),
          SizedBox(width: SoSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SoSkeleton(width: 160, height: 18),
                SizedBox(height: SoSpace.s8),
                SoSkeleton(width: 110, height: 20),
              ],
            ),
          ),
        ],
      ),
    );
    return SliverList.list(
      children: [
        const SoSkeleton(height: 36, radius: SoRadius.capsule),
        const SizedBox(height: SoSpace.s16),
        card(),
        const SizedBox(height: SoSpace.cardGap),
        card(),
      ],
    );
  }
}

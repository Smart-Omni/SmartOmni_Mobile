import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../l10n/l10n.dart';
import 'customer_shop_providers.dart';

/// Chưa có cửa hàng đang xem (C-10, C-12, C-20, C-30): mở C-00. Khách đã
/// tham gia cửa hàng nhưng phiên chưa chọn thì mời chọn, chưa tham gia thì
/// mời thêm theo mã.
class NoShopState extends ConsumerWidget {
  const NoShopState({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pick = (ref.watch(myShopsProvider).value ?? const []).isNotEmpty;
    final l10n = context.l10n;
    return SoEmptyState(
      key: const Key('no_shop'),
      icon: LucideIcons.store,
      title: pick ? l10n.noShopPickTitle : l10n.noShopTitle,
      message: pick ? l10n.noShopPickMessage : l10n.noShopMessage,
      actionLabel: pick ? l10n.noShopPickAction : l10n.shopAdd,
      onAction: () => context.push(Routes.customerShops),
    );
  }
}

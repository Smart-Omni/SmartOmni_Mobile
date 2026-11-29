import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../l10n/l10n.dart';

/// Khách chưa tham gia cửa hàng nào (C-10, C-20, C-30): mời mở C-00 để thêm.
class NoShopState extends StatelessWidget {
  const NoShopState({super.key});

  @override
  Widget build(BuildContext context) {
    return SoEmptyState(
      key: const Key('no_shop'),
      icon: LucideIcons.store,
      title: context.l10n.noShopTitle,
      message: context.l10n.noShopMessage,
      actionLabel: context.l10n.shopAdd,
      onAction: () => context.push(Routes.customerShops),
    );
  }
}

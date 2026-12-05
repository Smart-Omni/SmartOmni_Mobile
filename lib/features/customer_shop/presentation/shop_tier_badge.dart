import 'package:flutter/material.dart';

import '../../../core/design/design.dart';
import '../../../l10n/l10n.dart';
import '../../loyalty/domain/loyalty_rules.dart';
import '../domain/customer_shop.dart';

/// Hạng của khách tại một cửa hàng (C-00, C-40): tên hạng BE trả, hoặc
/// "Chưa có hạng" khi BE chưa xếp hạng.
class ShopTierBadge extends StatelessWidget {
  const ShopTierBadge({super.key, required this.shop});

  final CustomerShop shop;

  @override
  Widget build(BuildContext context) {
    final name = shop.tierName;
    return name == null
        ? SoTierBadge(
            tier: LoyaltyTier.standard,
            label: context.l10n.shopNoTier,
          )
        : SoTierBadge(tier: shop.tier, label: name);
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/design/so_glass.dart';
import '../core/design/so_theme.dart';
import '../features/customer_shop/presentation/shop_join.dart';
import '../features/marketplace/presentation/marketplace_oauth.dart';
import '../l10n/l10n.dart';
import 'config/app_config.dart';
import 'locale/locale_controller.dart';
import 'router/app_router.dart';

class SmartOmniApp extends ConsumerWidget {
  const SmartOmniApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appConfigProvider);
    final locale = ref.watch(localeControllerProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => context.l10n.appTitle,
      debugShowCheckedModeBanner: !config.isProd,
      // Đợt 1 chỉ có giao diện sáng (docs/DESIGN.md).
      theme: SoTheme.light(),
      themeMode: ThemeMode.light,
      routerConfig: ref.watch(routerProvider),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => SoGlassScope(
        enabled: ref.watch(glassEnabledProvider),
        // Deep link OAuth của T-10 đến ở bất kỳ màn nào.
        child: MarketplaceOAuthListener(
          // Link cửa hàng (QR) mở app từ camera của máy.
          child: ShopLinkListener(
            child: ShopJoinCoordinator(
              // Đổi ngôn ngữ: dựng lại cả cây màn hình để chữ, số, ngày (kể
              // cả chỗ định dạng không qua context) đổi ngay.
              child: KeyedSubtree(
                key: ValueKey(locale),
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

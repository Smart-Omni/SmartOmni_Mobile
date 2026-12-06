import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/platform.dart';
import '../../features/account/presentation/personal_profile_screen.dart';
import '../../features/loyalty_tiers/presentation/loyalty_tiers_screen.dart';
import '../../features/account/presentation/customer_account_screen.dart';
import '../../features/ai_insights/presentation/ai_screens.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_otp_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/reset_password_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/auth/presentation/welcome_screen.dart';
import '../../features/chatbot/presentation/chatbot_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/dev_gallery/presentation/design_gallery_screen.dart';
import '../../features/inbox/presentation/conversation_screen.dart';
import '../../features/inbox/presentation/inbox_screen.dart';
import '../../features/inventory/presentation/inventory_screen.dart';
import '../../features/loyalty/presentation/claim_order_screen.dart';
import '../../features/loyalty/presentation/claim_result_screen.dart';
import '../../features/loyalty/presentation/loyalty_screen.dart';
import '../../features/marketplace/presentation/marketplace_screen.dart';
import '../../features/merchant_more/presentation/merchant_more_screen.dart';
import '../../features/orders/domain/order.dart';
import '../../features/orders/presentation/order_detail_screen.dart';
import '../../features/order_hub/domain/hub_order.dart';
import '../../features/order_hub/presentation/hub_label_screen.dart';
import '../../features/order_hub/presentation/hub_order_detail_screen.dart';
import '../../features/order_hub/presentation/order_hub_screen.dart';
import '../../features/returns/domain/shopee_return.dart';
import '../../features/returns/presentation/return_detail_screen.dart';
import '../../features/orders/presentation/shipping_label_screen.dart';
import '../../features/products/presentation/import_runs_screen.dart';
import '../../features/products/presentation/product_detail_screen.dart';
import '../../features/products/presentation/products_screen.dart';
import '../../features/store_profile/presentation/store_profile_screen.dart';
import '../../features/staff/presentation/staff_screen.dart';
import '../../features/storefront/presentation/storefront_screens.dart';
import '../../features/subscription/presentation/subscription_screen.dart';
import '../../features/sales_calendar/presentation/sales_calendar_screen.dart';
import '../../features/shop_health/presentation/shop_health_screen.dart';
import '../../features/support/domain/support.dart';
import '../../features/support/presentation/support_screen.dart';
import '../../features/customer_shop/presentation/customer_shops_screen.dart';
import '../../features/marketplace_vouchers/presentation/vouchers_screen.dart';
import '../../features/voucher_requests/presentation/voucher_requests_screen.dart';
import '../../features/tiktok_settlements/presentation/settlements_screen.dart';
import '../../features/staff/presentation/my_invitations_screen.dart';
import '../config/app_config.dart';
import 'routes.dart';
import 'shells.dart';

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Router của app. Tự chuyển trang khi trạng thái đăng nhập thay đổi.
final routerProvider = Provider<GoRouter>((ref) {
  // Cầu nối Riverpod -> go_router: router chạy lại redirect khi phần quyết
  // định điều hướng (loại trạng thái + role) đổi. Đổi phiên cùng role (khách
  // chuyển cửa hàng, gia hạn token) không chạy lại, để không dựng lại ngăn
  // màn đang mở (vd. C-00 vừa pop về C-10).
  var auth = ref.read(authControllerProvider);
  final authListenable = ValueNotifier<Object?>(routeKeyOf(auth));
  ref.listen(authControllerProvider, (_, next) {
    auth = next;
    authListenable.value = routeKeyOf(next);
  });
  ref.onDispose(authListenable.dispose);
  final isDev = ref.read(appConfigProvider).flavor == Flavor.dev;

  final router = GoRouter(
    navigatorKey: _rootKey,
    initialLocation: Routes.splash,
    refreshListenable: authListenable,
    redirect: (context, state) =>
        resolveRedirect(auth, state.matchedLocation, allowDevRoutes: isDev),
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(
        path: Routes.managerInvitations,
        builder: (_, _) => const MyInvitationsScreen(),
      ),
      GoRoute(
        path: Routes.forgotPassword,
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: Routes.resetPassword,
        builder: (_, _) => const ResetPasswordScreen(),
      ),
      GoRoute(path: Routes.register, builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: Routes.registerVerify,
        builder: (_, state) =>
            RegisterOtpScreen(args: state.extra as RegisterOtpArgs?),
      ),

      // ------------------------------------------------ Merchant (Staff + Admin)
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => MerchantShell(navigationShell: shell),
        branches: [
          _branch(Routes.merchantDashboard, const DashboardScreen()),
          _branch(Routes.merchantOrders, const OrderHubScreen()),
          _branch(Routes.merchantProducts, const ProductsScreen()),
          _branch(Routes.merchantInventory, const InventoryScreen()),
          _branch(Routes.merchantMore, const MerchantMoreScreen()),
        ],
      ),
      GoRoute(
        path: Routes.merchantOrderDetail,
        builder: (_, state) => OrderDetailScreen(order: state.extra! as Order),
        // Mở lại app ở route này mà mất `extra` -> quay về danh sách.
        redirect: (_, state) =>
            state.extra is Order ? null : Routes.merchantOrders,
      ),
      GoRoute(
        path: Routes.merchantHubOrder,
        builder: (_, state) =>
            HubOrderDetailScreen(order: state.extra! as HubOrder),
        redirect: (_, state) =>
            state.extra is HubOrder ? null : Routes.merchantOrders,
      ),
      GoRoute(
        path: Routes.merchantHubLabel,
        builder: (_, state) => HubLabelScreen(orderSn: state.extra! as String),
        redirect: (_, state) =>
            state.extra is String ? null : Routes.merchantOrders,
      ),
      GoRoute(
        path: Routes.merchantReturn,
        builder: (_, state) =>
            ReturnDetailScreen(item: state.extra! as ShopeeReturn),
        redirect: (_, state) =>
            state.extra is ShopeeReturn ? null : Routes.merchantOrders,
      ),
      GoRoute(
        path: Routes.merchantShippingLabel,
        builder: (_, state) =>
            ShippingLabelScreen.legacy(order: state.extra! as Order),
        redirect: (_, state) =>
            state.extra is Order ? null : Routes.merchantOrders,
      ),
      GoRoute(
        path: '/m/product/:id',
        builder: (_, state) =>
            ProductDetailScreen(productId: _intParam(state, 'id')),
      ),
      GoRoute(
        path: Routes.merchantSyncHistory,
        builder: (_, _) => const ImportRunsScreen(),
      ),
      GoRoute(
        path: '${Routes.merchantSyncHistory}/:platform/:runId',
        builder: (_, state) => ImportRunDetailScreen(
          platform: Platform.values
              .where((p) => p.name == state.pathParameters['platform'])
              .firstOrNull,
          runId: _intParam(state, 'runId'),
        ),
      ),
      GoRoute(
        path: Routes.merchantAi,
        builder: (_, _) => const SkuForecastScreen(),
      ),
      GoRoute(
        path: '/m/ai/:skuId',
        builder: (_, state) =>
            SkuForecastScreen(skuId: _intParam(state, 'skuId')),
      ),
      GoRoute(
        path: Routes.merchantMarketplace,
        builder: (_, _) => const MarketplaceScreen(),
      ),
      GoRoute(
        path: Routes.merchantStaff,
        builder: (_, _) => const StaffScreen(),
      ),
      GoRoute(
        path: Routes.merchantLoyaltyTiers,
        builder: (_, _) => const LoyaltyTiersScreen(),
      ),
      GoRoute(
        path: Routes.merchantSubscription,
        builder: (_, _) => const SubscriptionScreen(),
      ),
      GoRoute(
        path: Routes.merchantSupport,
        builder: (_, _) => const SupportScreen(),
      ),
      GoRoute(
        path: Routes.merchantShopHealth,
        builder: (_, _) => const ShopHealthScreen(),
      ),
      GoRoute(
        path: Routes.merchantSalesCalendar,
        builder: (_, _) => const SalesCalendarScreen(),
      ),
      GoRoute(
        path: Routes.merchantVouchers,
        builder: (_, _) => const VouchersScreen(),
      ),
      GoRoute(
        path: Routes.merchantVoucherRequests,
        builder: (_, _) => const VoucherRequestsScreen(),
      ),
      GoRoute(
        path: Routes.merchantSettlements,
        builder: (_, _) => const SettlementsScreen(),
      ),
      GoRoute(
        path: '/m/support/:id',
        builder: (_, state) => SupportTicketScreen(
          id: _intParam(state, 'id'),
          ticket: state.extra as SupportTicket?,
        ),
      ),
      GoRoute(
        path: Routes.merchantStoreProfile,
        builder: (_, _) => const StoreProfileScreen(),
      ),
      GoRoute(
        path: Routes.merchantProfile,
        builder: (_, _) => const PersonalProfileScreen(),
      ),
      GoRoute(
        path: Routes.merchantInbox,
        builder: (_, _) => const InboxScreen(),
      ),
      GoRoute(
        path: '/m/inbox/:id',
        builder: (_, state) =>
            ConversationScreen(conversationId: _intParam(state, 'id')),
      ),

      // --------------------------------------------------------------- Customer
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => CustomerShell(navigationShell: shell),
        branches: [
          _branch(Routes.customerShop, const StorefrontScreen()),
          _branch(Routes.customerLoyalty, const LoyaltyScreen()),
          _branch(Routes.customerClaim, const ClaimOrderScreen()),
          _branch(Routes.customerAccount, const CustomerAccountScreen()),
        ],
      ),
      GoRoute(
        path: Routes.customerClaimResult,
        builder: (_, state) =>
            ClaimResultScreen(outcome: state.extra as ClaimOutcome?),
      ),
      GoRoute(
        path: Routes.customerShops,
        builder: (_, _) => const CustomerShopsScreen(),
      ),
      GoRoute(
        path: Routes.customerProfile,
        builder: (_, _) => const PersonalProfileScreen(),
      ),
      GoRoute(
        path: Routes.customerChat,
        builder: (_, state) => ChatbotScreen(
          productId: int.tryParse(state.uri.queryParameters['productId'] ?? ''),
          variantId: int.tryParse(state.uri.queryParameters['variantId'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/c/product/:id',
        builder: (_, state) =>
            StorefrontProductScreen(productId: _intParam(state, 'id')),
      ),

      // ------------------------------------------------------- Chỉ bản dev
      if (isDev)
        GoRoute(
          path: Routes.devGallery,
          builder: (_, _) => const DesignGalleryScreen(),
        ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

StatefulShellBranch _branch(String path, Widget screen) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: (_, _) => screen)],
);

int _intParam(GoRouterState state, String name) =>
    int.tryParse(state.pathParameters[name] ?? '') ?? 0;

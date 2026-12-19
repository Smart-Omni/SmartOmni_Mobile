import '../../core/auth/session.dart';
import '../../core/auth/user_role.dart';
import '../../features/auth/presentation/auth_controller.dart';

/// Toàn bộ đường dẫn (route) của app ở một chỗ để tránh gõ sai.
///
/// - `/m/...` : khu vực Merchant (Staff + Tenant Admin)
/// - `/c/...` : khu vực Customer
class Routes {
  const Routes._();

  // Chung
  static const splash = '/splash';

  /// A-00 Giới thiệu: màn đầu khi chưa đăng nhập.
  static const welcome = '/welcome';
  static const login = '/login';
  static const forgotPassword = '/forgot-password';
  static const resetPassword = '/reset-password';
  static const register = '/register';
  static const registerVerify = '/register/verify';

  /// Quét mã cửa hàng: mở được khi chưa đăng nhập (A-00) và khi là khách
  /// (C-00).
  static const shopScan = '/scan-shop';

  // Merchant - các tab (nằm trong bottom navigation)
  static const merchantDashboard = '/m/dashboard';
  static const merchantOrders = '/m/orders';
  static const merchantProducts = '/m/products';
  static const merchantInventory = '/m/inventory';
  static const merchantMore = '/m/more';

  // Merchant - màn hình con (mở toàn màn hình, che bottom navigation)

  /// Chi tiết đơn của Trung tâm đơn hàng (đơn sàn, `extra: HubOrder`).
  static const merchantHubOrder = '/m/hub-order';

  /// Tem vận đơn Shopee (`extra`: mã đơn).
  static const merchantHubLabel = '/m/hub-order/label';

  /// M-23 Chi tiết yêu cầu trả hàng Shopee (`extra: ShopeeReturn`).
  static const merchantReturn = '/m/return';
  static String merchantProductDetail(int id) => '/m/product/$id';

  /// Lịch sử đồng bộ sản phẩm từ sàn (mở từ M-30).
  static const merchantSyncHistory = '/m/product-sync';

  /// Một lần đồng bộ: [platform] là `Platform.name` (`shopee`, `tiktokShop`).
  static String merchantSyncRun(String platform, int runId) =>
      '$merchantSyncHistory/$platform/$runId';
  static const merchantAi = '/m/ai';
  static String merchantAiForecast(int skuId) => '/m/ai/$skuId';
  static const merchantMarketplace = '/m/marketplace';
  static const merchantStaff = '/m/staff';
  static const merchantLoyaltyTiers = '/m/loyalty-tiers';
  static const merchantSubscription = '/m/subscription';

  /// T-60 Hồ sơ cửa hàng (chỉ Tenant Admin).
  static const merchantStoreProfile = '/m/store-profile';
  static const merchantSupport = '/m/support';

  /// M-70 Sức khỏe gian hàng.
  static const merchantShopHealth = '/m/shop-health';

  /// M-71 Lịch bán hàng & sự kiện.
  static const merchantSalesCalendar = '/m/sales-calendar';
  static const merchantVouchers = '/m/vouchers';
  static const merchantVoucherRequests = '/m/voucher-requests';

  /// M-82 Khách hàng, M-83 chi tiết một khách (Tenant Admin, Manager).
  static const merchantCustomers = '/m/customers';
  static String merchantCustomer(int id) => '/m/customers/$id';
  static const merchantSettlements = '/m/settlements';
  static String merchantSupportTicket(int id) => '/m/support/$id';
  static const merchantInbox = '/m/inbox';

  /// A-40 Hồ sơ cá nhân (mọi role Merchant), mở từ thẻ hồ sơ M-50.
  static const merchantProfile = '/m/profile';
  static String merchantConversation(int id) => '/m/inbox/$id';

  // Customer - các tab
  static const customerShop = '/c/shop';
  static const customerLoyalty = '/c/loyalty';
  static const customerClaim = '/c/claim';
  static const customerAccount = '/c/account';

  // Customer - màn hình con
  static String customerProduct(int id) => '/c/product/$id';
  static const customerShops = '/c/shops';
  static const customerChat = '/c/chat';

  /// A-40 Hồ sơ cá nhân của khách, mở từ C-40.
  static const customerProfile = '/c/profile';

  /// C-12 mở từ C-11: hỏi về sản phẩm (và biến thể) đang xem.
  static String customerChatAbout(int productId, {int? variantId}) => Uri(
    path: customerChat,
    queryParameters: {
      'productId': '$productId',
      'variantId': ?variantId?.toString(),
    },
  ).toString();
  static const customerClaimResult = '/c/claim-result';

  // Chỉ có ở bản dev (flavor dev)
  static const devPrefix = '/dev/';
  static const devGallery = '/dev/gallery';

  /// Route chỉ Tenant Admin được vào.
  static const tenantAdminOnly = [
    merchantMarketplace,
    merchantStaff,
    merchantLoyaltyTiers,
    merchantSubscription,
    merchantStoreProfile,
    merchantSettlements,
  ];

  /// Trang chủ theo role sau khi đăng nhập.
  static String homeFor(UserRole role) =>
      role.isCustomer ? customerShop : merchantDashboard;

  /// A-06 Lời mời của bạn: Manager đã đăng ký nhưng chưa thuộc cửa hàng nào
  /// (như web `/merchant/invitations`).
  static const managerInvitations = '/invitations';
}

/// Manager (nhân viên) chưa thuộc cửa hàng: mọi API của cửa hàng trả 403
/// `MANAGER_NO_TENANT`, nên chỉ được ở A-06 tới khi chấp nhận một lời mời.
bool awaitsInvitation(Session session) =>
    session.role == UserRole.staff && session.tenantId == null;

/// Phần của [auth] mà [resolveRedirect] dựa vào: loại trạng thái + role.
/// Hai trạng thái cùng khóa thì điều hướng như nhau (router không cần chạy
/// lại redirect).
Object? routeKeyOf(AuthState auth) => switch (auth) {
  AuthUnknown() => #unknown,
  // Có lý do thì về A-02, không có thì về A-00: hai khóa khác nhau.
  Unauthenticated(:final reason) =>
    reason == null ? #signedOut : #signedOutWithReason,
  // Chấp nhận lời mời: cùng role nhưng có cửa hàng → khóa đổi, router chạy
  // lại redirect để rời A-06.
  Authenticated(:final session) =>
    awaitsInvitation(session) ? #awaitingInvitation : session.role,
};

/// Quyết định chuyển hướng dựa trên trạng thái đăng nhập + role.
///
/// Trả về `null` nếu được phép ở lại [location]. Tách thành hàm thuần (pure
/// function) để viết unit test dễ dàng (xem test/app/routes_test.dart).
///
/// [allowDevRoutes]: `true` ở bản dev, cho vào `/dev/...` (vd. gallery) mà
/// không cần đăng nhập. Bản khác: coi `/dev/...` như route không tồn tại.
String? resolveRedirect(
  AuthState auth,
  String location, {
  bool allowDevRoutes = false,
}) {
  const publicRoutes = [
    Routes.welcome,
    Routes.login,
    Routes.forgotPassword,
    Routes.resetPassword,
    Routes.register,
    Routes.registerVerify,
  ];

  if (location.startsWith(Routes.devPrefix)) {
    if (allowDevRoutes) return null;
    return switch (auth) {
      Authenticated(:final session) =>
        awaitsInvitation(session)
            ? Routes.managerInvitations
            : Routes.homeFor(session.role),
      AuthUnknown() => Routes.splash,
      Unauthenticated() => Routes.welcome,
    };
  }

  switch (auth) {
    case AuthUnknown():
      return location == Routes.splash ? null : Routes.splash;

    case Unauthenticated(:final reason):
      if (publicRoutes.contains(location) || location == Routes.shopScan) {
        return null;
      }
      // Bị đăng xuất giữa chừng có lý do (phiên hết hạn, đổi mật khẩu…):
      // về thẳng A-02 để thấy lý do. Còn lại (mở app chưa đăng nhập, tự đăng
      // xuất): A-00 Giới thiệu.
      return reason != null ? Routes.login : Routes.welcome;

    case Authenticated(:final session):
      if (awaitsInvitation(session)) {
        return location == Routes.managerInvitations
            ? null
            : Routes.managerInvitations;
      }
      final role = session.role;
      final home = Routes.homeFor(role);
      if (location == Routes.managerInvitations) return home;
      if (location == Routes.shopScan) return role.isCustomer ? null : home;

      if (location == Routes.splash ||
          location == '/' ||
          publicRoutes.contains(location)) {
        return home;
      }
      // Không cho Customer vào khu Merchant và ngược lại.
      if (role.isCustomer && location.startsWith('/m/')) return home;
      if (role.isMerchant && location.startsWith('/c/')) return home;
      // Chức năng chỉ dành cho Tenant Admin.
      if (role != UserRole.tenantAdmin &&
          Routes.tenantAdminOnly.any(location.startsWith)) {
        return Routes.merchantMore;
      }
      return null;
  }
}

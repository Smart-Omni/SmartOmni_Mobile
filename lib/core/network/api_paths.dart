import '../models/platform.dart';

/// Mọi đường dẫn API của app, đi qua Nginx Gateway (:8080), đều ở `/api/v1`.
/// Chức năng nào gọi API thật thì bật trong
/// `lib/app/config/api_availability.dart`.
abstract final class ApiPaths {
  // Xác thực
  static const login = '/api/v1/auth/login';
  static const logout = '/api/v1/auth/logout';
  static const refresh = '/api/v1/auth/refresh';
  static const register = '/api/v1/auth/register';
  static const forgotPassword = '/api/v1/auth/forgot-password';
  static const resetPassword = '/api/v1/auth/reset-password';
  static const changePassword = '/api/v1/auth/change-password';

  /// Khách chuyển / tham gia cửa hàng: `{ subdomain }` -> `AuthResponse` mang
  /// tenant của cửa hàng đó. Cần token (không nằm trong [public]).
  static const switchShop = '/api/v1/auth/switch-shop';

  /// Các endpoint không gắn token (khớp `permitAll` trong `SecurityConfig`
  /// của BE). `logout` vẫn gắn token: BE cần header để thu hồi phiên.
  static const public = [
    login,
    register,
    refresh,
    forgotPassword,
    resetPassword,
  ];

  /// Tiền tố của API công khai (không gắn token): catalog storefront, xem
  /// trước cửa hàng theo mã, chatbot cửa hàng.
  static const publicPrefixes = [
    '/api/v1/products/public/',
    '/api/v1/tenants/public/',
    '/api/v1/ai/public/',
  ];

  /// Không gắn token, không refresh khi 401.
  static bool isPublic(String path) =>
      public.any(path.endsWith) || publicPrefixes.any(path.startsWith);

  // Yêu cầu hỗ trợ (T-50, tenant-service): `?status=&page=&size=` →
  // `Page<SupportTicketResponse>`; POST tạo ticket.
  static const supportTickets = '/api/v1/support-tickets';

  // Tài khoản
  static const usersMe = '/api/v1/users/me';

  /// Gửi mã 6 số xác minh email của khách (body rỗng).
  static const emailVerification = '/api/v1/users/me/email-verification';

  /// `{ code }` (6 chữ số) -> `UserProfileResponse` có `emailVerified: true`.
  static const emailVerificationConfirm = '$emailVerification/confirm';
  static const tenantsMe = '/api/v1/tenants/me';

  /// Sửa gian hàng (Tenant Admin): `StorefrontConfigRequest` ->
  /// `TenantProfileResponse`.
  static const tenantsStorefront = '/api/v1/tenants/storefront';

  /// Xem trước cửa hàng theo mã (C-00, công khai): `{ subdomain, storeName,
  /// logoUrl, status, ... }`.
  static String publicTenant(String subdomain) =>
      '/api/v1/tenants/public/by-subdomain/${Uri.encodeComponent(subdomain)}';

  // Gói dịch vụ (T-40, tenant-service). BE lấy tenant từ JWT.
  static const _subscription = '/api/v1/tenants/subscription';
  static const subscriptionStatus = '$_subscription/status';
  static const subscriptionInvoices = '$_subscription/invoices';
  static const subscriptionCheckout = '$_subscription/checkout';
  static String subscriptionOrderStatus(String orderCode) =>
      '$_subscription/orders/${Uri.encodeComponent(orderCode)}/status';

  /// Chỉ bản dev (lỗi P1: BE mở cho mọi user).
  static String subscriptionSimulatePay(String orderCode) =>
      '$_subscription/orders/${Uri.encodeComponent(orderCode)}/simulate-pay';

  // Nhân viên (T-20). Trả `PageResponse` snake_case.
  static const users = '/api/v1/users';
  static String userStatus(int id) => '/api/v1/users/$id/status';
  static const invitations = '/api/v1/users/invitations';
  static String invitation(int id) => '/api/v1/users/invitations/$id';
  static const myInvitations = '/api/v1/users/me/invitations';
  static String myInvitationAccept(int id) =>
      '/api/v1/users/me/invitations/$id/accept';
  static String myInvitationDecline(int id) =>
      '/api/v1/users/me/invitations/$id/decline';

  // Đơn hàng
  static const orders = '/api/v1/orders';
  static String order(int orderId) => '/api/v1/orders/$orderId';
  static String orderStatus(int orderId) => '/api/v1/orders/$orderId/status';
  static const returns = '/api/v1/returns';
  static String warehouseReturn(int id) => '/api/v1/returns/$id';

  // Sản phẩm
  static const products = '/api/v1/products';
  static String product(int id) => '/api/v1/products/$id';
  static String productSkus(int id) => '/api/v1/products/$id/skus';

  /// SKU của nhiều sản phẩm một lần: `?productIds=1,2,3`.
  static const productSkusBatch = '/api/v1/products/skus';

  /// Catalog hợp nhất (M-30/M-31): `?page=&size=&search=` -> `Page<UnifiedProductDto>`.
  static const productsUnified = '/api/v1/products/unified';

  /// Sửa giá vốn SKU: `{ costPrice }` (TENANT_ADMIN, MANAGER).
  static String skuCostPrice(int skuId) =>
      '/api/v1/products/skus/$skuId/cost-price';

  // Đồng bộ sản phẩm từ sàn (integration-service), giống nút trên web.
  static const shopeeProductImport =
      '/api/v1/marketplace-connections/shopee/products/import';
  static const shopeeImportRuns =
      '/api/v1/marketplace-connections/shopee/products/import-runs';
  static const tiktokAutoImport = '/api/v1/tiktok/catalog/auto-import';
  static const tiktokImportRuns = '/api/v1/tiktok/products/import-runs';

  /// C-12 chatbot cửa hàng (ai-service, công khai): `{ message, productId?,
  /// variantId? }` → `{ reply, inScope, productName }`; 429 khi hỏi quá nhanh.
  static String storefrontChat(String subdomain) =>
      '/api/v1/ai/public/storefront/${Uri.encodeComponent(subdomain)}/chat';

  // Storefront công khai (C-10, C-11; catalog-service, không cần đăng nhập).
  static String storefrontProducts(String subdomain) =>
      '/api/v1/products/public/by-subdomain/${Uri.encodeComponent(subdomain)}';
  static String storefrontProduct(String subdomain, int productId) =>
      '${storefrontProducts(subdomain)}/$productId';

  // Tồn kho
  static const inventoryList = '/api/v1/inventory';
  static String inventoryAdjust(int skuId) => '/api/v1/inventory/$skuId/adjust';

  // AI
  static String forecast(int skuId) => '/api/v1/ai/forecast/$skuId';
  static const forecastSummary = '/api/v1/ai/forecast/summary';
  static const forecastRun = '/api/v1/ai/forecast/run';

  /// M-10 doanh thu theo sàn (ai-service, TENANT_ADMIN và MANAGER):
  /// `?periodDays=7|30|60|90|180|365|730|1095` hoặc `?from=&to=` (Instant).
  static const salesInsights = '/api/v1/ai/insights/sales';

  /// Sức khỏe gian hàng (TENANT_ADMIN, MANAGER).
  static const shopHealth = '/api/v1/ai/insights/health';

  /// Lịch bán hàng & sự kiện (TENANT_ADMIN, MANAGER).
  static const calendarMonth = '/api/v1/ai/calendar/month';
  static const calendarEvents = '/api/v1/ai/calendar/events';
  static String calendarEvent(int id) => '$calendarEvents/$id';
  static String calendarDecision(String templateKey) =>
      '/api/v1/ai/calendar/decisions/${Uri.encodeComponent(templateKey)}';
  static String calendarImpact(String eventKey) =>
      '$calendarEvents/${Uri.encodeComponent(eventKey)}/impact';

  // Điểm & hạng của khách (C-20, chỉ role CUSTOMER). BE lấy tenant và
  // khách từ JWT, không cần header `X-Tenant-Id`.
  static const loyaltyMe = '/api/v1/loyalty/me';
  static const loyaltyClaims = '/api/v1/loyalty/claims';
  static const loyaltyMyClaims = '/api/v1/loyalty/me/claims';

  /// `{ granted }`: khách cho cửa hàng đang xem thấy đủ email/SĐT.
  static const loyaltyConsent = '/api/v1/loyalty/me/consent';

  /// C-00 cửa hàng khách đã tham gia (gọi được khi token chưa gắn cửa hàng).
  static const loyaltyMyShops = '/api/v1/loyalty/me/shops';

  /// "Voucher đã nhận" ở C-20 (`LoyaltyRewardRequestDto`, mới trước cũ).
  static const loyaltyMyVouchers = '/api/v1/loyalty/me/vouchers';

  /// C-20 "Nhận voucher" ở mốc đã đạt: `{ campaignId, idempotencyKey }` ->
  /// 202 `LoyaltyRewardRequestDto` (`pending`, BE phát mã bất đồng bộ).
  static const loyaltyRewardRequests = '/api/v1/loyalty/me/reward-requests';

  /// T-30 mốc hạng theo sàn (TENANT_ADMIN; BE cho cả MANAGER, app chỉ mở cho
  /// chủ cửa hàng). GET -> danh sách theo kết nối; PUT -> lưu một kết nối.
  static const loyaltyTiers = '/api/v1/loyalty/tiers';

  /// Lô mã TikTok trên Seller Center để gắn vào mốc (integration-service).
  static const tiktokVoucherBatches = '/api/v1/tiktok/vouchers/batches';
  static const tiktokVouchers = '/api/v1/tiktok/vouchers';
  static const _tiktokFinance = '/api/v1/tiktok/finance';
  static const tiktokSettlements = '$_tiktokFinance/settlements';
  static const tiktokFinanceSync = '$_tiktokFinance/sync';
  static String tiktokEscrow(String orderId) =>
      '$_tiktokFinance/escrow/${Uri.encodeComponent(orderId)}';
  static const loyaltyRewardRequestsAdmin = '/api/v1/loyalty/reward-requests';

  /// Khách hàng của cửa hàng (Tenant Admin, Manager).
  static const loyaltyCustomers = '/api/v1/loyalty/customers';
  static String loyaltyCustomer(int id) => '$loyaltyCustomers/$id';
  static const tiktokVouchersSync = '/api/v1/tiktok/vouchers/sync';
  static const shopeeVouchers =
      '/api/v1/marketplace-connections/shopee/vouchers';
  static String shopeeVoucher(int id) => '$shopeeVouchers/$id';
  static String shopeeVoucherEnd(int id) => '$shopeeVouchers/$id/end';

  // Kết nối sàn: chỉ OAuth (BE `9558375` bỏ `POST /marketplace-connections`
  // bằng App Key).

  /// Trạng thái kết nối một sàn (`ShopeeConnectionDto` / `TiktokConnectionDto`).
  static String marketplaceConnection(Platform p) =>
      '/api/v1/marketplace-connections/${_slug(p)}';
  static String marketplaceAuthorization(Platform p) =>
      '${marketplaceConnection(p)}/authorization';
  static String marketplaceCallback(Platform p) =>
      '${marketplaceConnection(p)}/callback';
  static String marketplaceDisconnect(Platform p) =>
      '${marketplaceConnection(p)}/disconnect';

  /// Chỉ Shopee có (`UpdateShopeeSettingsRequest`).
  static const shopeeSettings =
      '/api/v1/marketplace-connections/shopee/settings';

  // Trung tâm đơn hàng (integration-service, như web `OrderHubDemo`).
  static const _shopeeOrders = '/api/v1/marketplace-connections/shopee/orders';

  /// `?pageSize=&cursor=` → `{ orders, more, nextCursor, totalCount,
  /// statusCounts }` (2 trường cuối chỉ ở trang đầu).
  static const shopeeOrdersPage = '$_shopeeOrders/page';
  static const shopeeOrdersBatchSync = '$_shopeeOrders/batch-sync';
  static String shopeeOrder(String orderSn) =>
      '$_shopeeOrders/${Uri.encodeComponent(orderSn)}';

  // Trả hàng & hoàn tiền Shopee (như web `ReturnHubDemo`).
  static const _shopeeReturns =
      '/api/v1/marketplace-connections/shopee/returns';

  /// `?pageNo=&pageSize=&status=` → `{ returnList, more, total }`.
  static const shopeeReturnsEnriched = '$_shopeeReturns/enriched';

  /// Multipart `file` (+ `returnSn`) → `{ url, thumbnail }`.
  static const shopeeReturnConvertImage = '$_shopeeReturns/convert-image';
  static String shopeeReturn(String returnSn) =>
      '$_shopeeReturns/${Uri.encodeComponent(returnSn)}';

  /// `?pageSize=&pageToken=` → `{ orders, next_page_token, total_count }`.
  static const tiktokOrders = '/api/v1/tiktok/orders';
  static const tiktokOrdersSync = '$tiktokOrders/sync';
  static String tiktokOrder(String orderId) =>
      '$tiktokOrders/${Uri.encodeComponent(orderId)}';

  static String _slug(Platform p) => switch (p) {
    Platform.shopee => 'shopee',
    Platform.tiktokShop => 'tiktok-shop',
  };
}

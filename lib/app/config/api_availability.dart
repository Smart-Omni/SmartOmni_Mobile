import 'app_config.dart';

/// Các chức năng có Remote repository riêng. Chức năng vốn luôn là mock
/// (tem vận đơn, nhân viên, voucher…) không cần nằm ở đây.
enum ApiFeature {
  auth,
  register,
  account,
  staff,
  products,

  /// M-30/M-31 catalog hợp nhất (`/products/unified`), giá vốn, đồng bộ và
  /// lịch sử đồng bộ từ sàn.
  catalog,
  inventory,
  aiForecast,

  /// M-10 Admin: doanh thu, đơn, hoàn tiền, theo sàn, top sản phẩm
  /// (`GET /api/v1/ai/insights/sales`, BE `ae83b09`).
  salesInsights,
  marketplace,

  /// C-20 cho khách: điểm, mốc theo sàn, nhận voucher, lịch sử; C-30 claim.
  loyalty,

  /// C-10 / C-11 catalog công khai của cửa hàng (BE `ae83b09`).
  storefront,

  /// T-30 mốc hạng theo sàn của chủ cửa hàng (`/loyalty/tiers`, BE `ae83b09`).
  loyaltyTiers,

  /// C-00 cửa hàng của khách (tài khoản khách dùng chung mọi cửa hàng):
  /// `/loyalty/me/shops`, xem trước theo mã, `switch-shop`.
  customerShops,

  /// T-40: trạng thái gói, hóa đơn, thanh toán VietQR. Hạn mức chưa có API (P3): "Sắp có".
  subscription,

  /// T-50 yêu cầu hỗ trợ (`/support-tickets`): xem, lọc, tạo.
  support,

  /// M-20 Trung tâm đơn hàng: đơn đọc thẳng từ sàn (Shopee `orders/page`,
  /// TikTok `/tiktok/orders`), đồng bộ, thao tác giao hàng (như web).
  orderHub,

  /// M-20 phần Trả hàng & hoàn tiền + M-23: yêu cầu trả hàng Shopee
  /// (`…/shopee/returns/…`) và kiểm hàng hoàn kho (`/api/v1/returns`).
  returns,

  /// Hồ sơ cửa hàng của Tenant Admin (`tenants/me`, `tenants/storefront`).
  storeProfile,

  /// C-12 chatbot cửa hàng (ai-service `/ai/public/storefront/{sub}/chat`).
  chatbot,

  /// M-70 Sức khỏe gian hàng (`/ai/insights/health`).
  shopHealth,

  /// M-71 Lịch bán hàng & sự kiện (`/ai/calendar/…`).
  salesCalendar,

  /// M-80 Voucher sàn: Shopee (`…/shopee/vouchers`) và TikTok
  /// (`/tiktok/vouchers`).
  marketplaceVouchers,

  /// M-81 Khách đã nhận voucher mốc hạng (`/loyalty/reward-requests`).
  voucherRequests,

  /// T-70 Đối soát TikTok (`/tiktok/finance/settlements`).
  tiktokSettlements,

  /// M-82 / M-83 Khách hàng của cửa hàng (`/loyalty/customers`).
  loyaltyMembers,
}

/// Chức năng đã nối được với BE `develop` @ `f9495df` (docs/API_CONTRACT.md
/// mục 0). BE sửa xong chức năng nào thì thêm vào đây là app gọi API thật.
const connectedFeatures = {
  ApiFeature.auth,
  ApiFeature.register,
  ApiFeature.account,
  ApiFeature.staff,
  ApiFeature.products,
  ApiFeature.catalog,
  ApiFeature.inventory,
  ApiFeature.aiForecast,
  ApiFeature.salesInsights,
  ApiFeature.marketplace,
  ApiFeature.loyalty,
  ApiFeature.loyaltyTiers,
  ApiFeature.storefront,
  ApiFeature.subscription,
  ApiFeature.customerShops,
  ApiFeature.support,
  ApiFeature.chatbot,
  ApiFeature.storeProfile,
  ApiFeature.orderHub,
  ApiFeature.shopHealth,
  ApiFeature.salesCalendar,
  ApiFeature.returns,
  ApiFeature.marketplaceVouchers,
  ApiFeature.voucherRequests,
  ApiFeature.tiktokSettlements,
  ApiFeature.loyaltyMembers,
};

extension ApiAvailability on AppConfig {
  /// `true`: gọi Remote, màn không hiện `SoMockBanner` (phần nhỏ chưa có API
  /// thì ẩn hoặc gắn "Sắp có" tại chỗ). `false`: dùng Mock, hiện banner.
  /// Chế độ mock (`useMock = true`) luôn trả `false`.
  bool usesRemote(ApiFeature feature) =>
      !useMock && connectedFeatures.contains(feature);
}

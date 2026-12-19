import '../../../core/auth/user_role.dart';

/// Nhóm của tab Thêm (M-50), theo menu web portal.
enum MoreGroup { analytics, customerCare, store, other }

/// Mục của tab Thêm. Mục chưa làm có cờ trong [MoreMenuFlags]; cờ tắt thì
/// mục **không hiện** (không để "Sắp có").
enum MoreItem {
  revenue,
  storeHealth,
  aiForecast,
  salesCalendar,
  inbox,
  customers,
  loyaltyTiers,
  platformVouchers,
  voucherRequests,
  storeProfile,
  marketplace,
  staff,
  subscription,
  tiktokReconciliation,
  support,
  language,
  logout,
}

/// Cờ bật các mục của PR sau.
class MoreMenuFlags {
  const MoreMenuFlags({
    this.storeHealth = true,
    this.salesCalendar = true,
    this.platformVouchers = true,
    this.voucherRequests = true,
    this.tiktokReconciliation = true,
  });

  /// PR 7: Sức khỏe gian hàng.
  final bool storeHealth;

  /// PR 7: Lịch bán hàng & sự kiện.
  final bool salesCalendar;

  /// PR 8: Voucher sàn.
  final bool platformVouchers;

  /// PR 8: Yêu cầu voucher.
  final bool voucherRequests;

  /// PR 8: Đối soát TikTok.
  final bool tiktokReconciliation;

  bool isOn(MoreItem item) => switch (item) {
    MoreItem.storeHealth => storeHealth,
    MoreItem.salesCalendar => salesCalendar,
    MoreItem.platformVouchers => platformVouchers,
    MoreItem.voucherRequests => voucherRequests,
    MoreItem.tiktokReconciliation => tiktokReconciliation,
    _ => true,
  };
}

/// Cờ đang dùng của app. PR 7/8 bật mục tương ứng ở đây.
const moreMenuFlags = MoreMenuFlags();

const _layout = <MoreGroup, List<MoreItem>>{
  MoreGroup.analytics: [
    MoreItem.revenue,
    MoreItem.storeHealth,
    MoreItem.aiForecast,
    MoreItem.salesCalendar,
  ],
  MoreGroup.customerCare: [
    MoreItem.inbox,
    MoreItem.customers,
    MoreItem.loyaltyTiers,
    MoreItem.platformVouchers,
    MoreItem.voucherRequests,
  ],
  MoreGroup.store: [
    MoreItem.storeProfile,
    MoreItem.marketplace,
    MoreItem.staff,
    MoreItem.subscription,
    MoreItem.tiktokReconciliation,
  ],
  MoreGroup.other: [MoreItem.support, MoreItem.language, MoreItem.logout],
};

/// Mục chỉ Tenant Admin thấy: cả nhóm Cửa hàng, Mốc hạng, và Doanh thu
/// (Manager không thấy số tiền).
const _adminOnly = {
  MoreItem.revenue,
  MoreItem.loyaltyTiers,
  MoreItem.storeProfile,
  MoreItem.marketplace,
  MoreItem.staff,
  MoreItem.subscription,
  MoreItem.tiktokReconciliation,
};

/// Các nhóm (theo thứ tự) và mục [role] được thấy. Nhóm rỗng thì bỏ.
List<(MoreGroup, List<MoreItem>)> moreMenuFor(
  UserRole role, {
  MoreMenuFlags flags = moreMenuFlags,
}) {
  final admin = role == UserRole.tenantAdmin;
  return [
    for (final MapEntry(key: group, value: items) in _layout.entries)
      if ([
            for (final item in items)
              if (flags.isOn(item) && (admin || !_adminOnly.contains(item)))
                item,
          ]
          case final visible when visible.isNotEmpty)
        (group, visible),
  ];
}

import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/app/router/routes.dart';
import 'package:smartomni_mobile/core/auth/session.dart';
import 'package:smartomni_mobile/core/auth/user_role.dart';
import 'package:smartomni_mobile/features/auth/presentation/auth_controller.dart';

Authenticated _as(UserRole role) => Authenticated(
  Session(accessToken: 't', userId: 1, role: role, tenantId: 1),
);

void main() {
  group('resolveRedirect', () {
    test('đang khôi phục phiên -> splash', () {
      expect(resolveRedirect(const AuthUnknown(), Routes.login), Routes.splash);
      expect(resolveRedirect(const AuthUnknown(), Routes.splash), isNull);
    });

    test('chưa đăng nhập -> về A-00 Giới thiệu; vẫn vào được login, '
        'đăng ký, quên mật khẩu', () {
      const s = Unauthenticated();
      expect(resolveRedirect(s, Routes.splash), Routes.welcome);
      expect(resolveRedirect(s, '/'), Routes.welcome);
      expect(resolveRedirect(s, Routes.merchantOrders), Routes.welcome);
      expect(resolveRedirect(s, Routes.customerShop), Routes.welcome);
      expect(resolveRedirect(s, Routes.welcome), isNull);
      expect(resolveRedirect(s, Routes.login), isNull);
      expect(resolveRedirect(s, Routes.forgotPassword), isNull);
      expect(resolveRedirect(s, Routes.resetPassword), isNull);
      expect(resolveRedirect(s, Routes.register), isNull);
      expect(resolveRedirect(s, Routes.registerVerify), isNull);
    });

    test('Quét mã cửa hàng: chưa đăng nhập và khách vào được, Merchant thì '
        'về trang chủ', () {
      expect(resolveRedirect(const Unauthenticated(), Routes.shopScan), isNull);
      expect(resolveRedirect(_as(UserRole.customer), Routes.shopScan), isNull);
      expect(
        resolveRedirect(_as(UserRole.tenantAdmin), Routes.shopScan),
        Routes.merchantDashboard,
      );
    });

    test('bị đăng xuất có lý do (phiên hết hạn) -> về thẳng login', () {
      const s = Unauthenticated(reason: 'Phiên đăng nhập đã hết hạn');
      expect(resolveRedirect(s, Routes.merchantOrders), Routes.login);
      expect(resolveRedirect(s, Routes.splash), Routes.login);
      expect(resolveRedirect(s, Routes.welcome), isNull);
      expect(
        routeKeyOf(s),
        isNot(routeKeyOf(const Unauthenticated())),
        reason: 'đổi khóa để router chạy lại redirect',
      );
    });

    test('đã đăng nhập thì không bao giờ thấy /welcome', () {
      for (final role in UserRole.values) {
        if (role == UserRole.superAdmin) continue;
        expect(
          resolveRedirect(_as(role), Routes.welcome),
          Routes.homeFor(role),
          reason: '$role',
        );
      }
    });

    test('đã đăng nhập thì không vào lại trang đăng ký', () {
      expect(
        resolveRedirect(_as(UserRole.customer), Routes.register),
        Routes.customerShop,
      );
      expect(
        resolveRedirect(_as(UserRole.customer), Routes.registerVerify),
        Routes.customerShop,
      );
    });

    test('đăng nhập xong vào trang chủ theo role', () {
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.login),
        Routes.merchantDashboard,
      );
      expect(
        resolveRedirect(_as(UserRole.tenantAdmin), Routes.splash),
        Routes.merchantDashboard,
      );
      expect(
        resolveRedirect(_as(UserRole.customer), Routes.login),
        Routes.customerShop,
      );
    });

    test('không cho đi sai khu vực', () {
      expect(
        resolveRedirect(_as(UserRole.customer), Routes.merchantOrders),
        Routes.customerShop,
      );
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.customerLoyalty),
        Routes.merchantDashboard,
      );
    });

    test('Staff không vào được chức năng của Tenant Admin', () {
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.merchantMarketplace),
        Routes.merchantMore,
      );
      expect(
        resolveRedirect(_as(UserRole.tenantAdmin), Routes.merchantMarketplace),
        isNull,
      );
    });

    test('T-50 Yêu cầu hỗ trợ: Tenant Admin và Manager (BE cho cả hai)', () {
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.merchantSupport),
        isNull,
      );
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.merchantSupportTicket(7)),
        isNull,
      );
      expect(
        resolveRedirect(_as(UserRole.customer), Routes.merchantSupport),
        Routes.customerShop,
      );
      expect(
        resolveRedirect(_as(UserRole.tenantAdmin), Routes.merchantSupport),
        isNull,
      );
    });

    test('T-40 Gói dịch vụ: chỉ Tenant Admin', () {
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.merchantSubscription),
        Routes.merchantMore,
      );
      expect(
        resolveRedirect(_as(UserRole.customer), Routes.merchantSubscription),
        Routes.customerShop,
      );
      expect(
        resolveRedirect(_as(UserRole.tenantAdmin), Routes.merchantSubscription),
        isNull,
      );
    });

    test('T-60 Hồ sơ cửa hàng: chỉ Tenant Admin', () {
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.merchantStoreProfile),
        Routes.merchantMore,
      );
      expect(
        resolveRedirect(_as(UserRole.customer), Routes.merchantStoreProfile),
        Routes.customerShop,
      );
      expect(
        resolveRedirect(_as(UserRole.tenantAdmin), Routes.merchantStoreProfile),
        isNull,
      );
    });

    test('A-40 Hồ sơ cá nhân: mỗi role ở khu của mình', () {
      for (final role in [UserRole.staff, UserRole.tenantAdmin]) {
        expect(resolveRedirect(_as(role), Routes.merchantProfile), isNull);
        expect(
          resolveRedirect(_as(role), Routes.customerProfile),
          Routes.merchantDashboard,
        );
      }
      expect(
        resolveRedirect(_as(UserRole.customer), Routes.customerProfile),
        isNull,
      );
      expect(
        resolveRedirect(_as(UserRole.customer), Routes.merchantProfile),
        Routes.customerShop,
      );
    });

    test('Trung tâm đơn hàng: Staff và Tenant Admin mở chi tiết đơn sàn, '
        'tem vận đơn; khách bị chặn', () {
      for (final role in [UserRole.staff, UserRole.tenantAdmin]) {
        for (final path in [Routes.merchantHubOrder, Routes.merchantHubLabel]) {
          expect(resolveRedirect(_as(role), path), isNull, reason: '$role');
        }
      }
      for (final path in [Routes.merchantHubOrder, Routes.merchantHubLabel]) {
        expect(
          resolveRedirect(_as(UserRole.customer), path),
          Routes.customerShop,
        );
      }
    });

    test('T-30 Mốc hạng theo sàn: chỉ Tenant Admin', () {
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.merchantLoyaltyTiers),
        Routes.merchantMore,
      );
      expect(
        resolveRedirect(_as(UserRole.customer), Routes.merchantLoyaltyTiers),
        Routes.customerShop,
      );
      expect(
        resolveRedirect(_as(UserRole.tenantAdmin), Routes.merchantLoyaltyTiers),
        isNull,
      );
    });

    test('T-70 Đối soát TikTok: chỉ Tenant Admin (như web); M-80, M-81 cả '
        'Manager', () {
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.merchantSettlements),
        Routes.merchantMore,
      );
      expect(
        resolveRedirect(_as(UserRole.tenantAdmin), Routes.merchantSettlements),
        isNull,
      );
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.merchantVouchers),
        isNull,
      );
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.merchantVoucherRequests),
        isNull,
      );
    });

    test('A-06: Manager chưa thuộc cửa hàng chỉ ở màn Lời mời của bạn', () {
      const noShop = Authenticated(
        Session(accessToken: 't', userId: 6, role: UserRole.staff),
      );
      for (final loc in [
        Routes.splash,
        Routes.login,
        Routes.welcome,
        Routes.merchantDashboard,
        Routes.merchantOrders,
        Routes.merchantMore,
        Routes.customerShop,
        Routes.devGallery,
      ]) {
        expect(
          resolveRedirect(noShop, loc),
          Routes.managerInvitations,
          reason: loc,
        );
      }
      expect(resolveRedirect(noShop, Routes.managerInvitations), isNull);
      // Đã có cửa hàng (vừa chấp nhận) hoặc role khác: rời A-06 về trang chủ.
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.managerInvitations),
        Routes.merchantDashboard,
      );
      expect(
        resolveRedirect(_as(UserRole.customer), Routes.managerInvitations),
        Routes.customerShop,
      );
      // Chủ cửa hàng / khách không có tenant không bị đưa vào A-06.
      const adminNoShop = Authenticated(
        Session(accessToken: 't', userId: 1, role: UserRole.tenantAdmin),
      );
      expect(resolveRedirect(adminNoShop, Routes.merchantDashboard), isNull);
      // Chấp nhận lời mời đổi khóa điều hướng để router chạy lại redirect.
      expect(routeKeyOf(noShop), isNot(routeKeyOf(_as(UserRole.staff))));
    });

    test('T-20 Quản lý nhân viên: chỉ Tenant Admin', () {
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.merchantStaff),
        Routes.merchantMore,
      );
      expect(
        resolveRedirect(_as(UserRole.customer), Routes.merchantStaff),
        Routes.customerShop,
      );
      expect(
        resolveRedirect(_as(UserRole.tenantAdmin), Routes.merchantStaff),
        isNull,
      );
    });

    test('Lịch sử đồng bộ sản phẩm: mọi Merchant, không cho Customer', () {
      final run = Routes.merchantSyncRun('shopee', 7);
      expect(run, '/m/product-sync/shopee/7');
      for (final role in [UserRole.staff, UserRole.tenantAdmin]) {
        expect(resolveRedirect(_as(role), Routes.merchantSyncHistory), isNull);
        expect(resolveRedirect(_as(role), run), isNull);
      }
      expect(
        resolveRedirect(_as(UserRole.customer), Routes.merchantSyncHistory),
        Routes.customerShop,
      );
    });

    test('route /dev/ chỉ vào được ở bản dev', () {
      const s = Unauthenticated();
      expect(
        resolveRedirect(s, Routes.devGallery, allowDevRoutes: true),
        isNull,
      );
      expect(resolveRedirect(s, Routes.devGallery), Routes.welcome);
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.devGallery),
        Routes.merchantDashboard,
      );
    });
  });

  test('routeKeyOf: đổi phiên cùng role (chuyển cửa hàng) không đổi khóa '
      'điều hướng; đổi role / đăng xuất thì đổi', () {
    Authenticated customerAt(int? tenantId) => Authenticated(
      Session(
        accessToken: 't$tenantId',
        userId: 1,
        role: UserRole.customer,
        tenantId: tenantId,
      ),
    );
    expect(routeKeyOf(customerAt(1)), routeKeyOf(customerAt(2)));
    expect(routeKeyOf(customerAt(1)), routeKeyOf(customerAt(null)));
    expect(
      routeKeyOf(customerAt(1)),
      isNot(routeKeyOf(_as(UserRole.tenantAdmin))),
    );
    expect(
      routeKeyOf(customerAt(1)),
      isNot(routeKeyOf(const Unauthenticated())),
    );
  });
}

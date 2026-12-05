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

    test('chưa đăng nhập -> chỉ được ở login / quên mật khẩu', () {
      const s = Unauthenticated();
      expect(resolveRedirect(s, Routes.merchantOrders), Routes.login);
      expect(resolveRedirect(s, Routes.customerShop), Routes.login);
      expect(resolveRedirect(s, Routes.login), isNull);
      expect(resolveRedirect(s, Routes.forgotPassword), isNull);
      expect(resolveRedirect(s, Routes.resetPassword), isNull);
      expect(resolveRedirect(s, Routes.register), isNull);
      expect(resolveRedirect(s, Routes.registerVerify), isNull);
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

    test('T-50 Yêu cầu hỗ trợ: chỉ Tenant Admin', () {
      expect(
        resolveRedirect(_as(UserRole.staff), Routes.merchantSupport),
        Routes.merchantMore,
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

    test('route /dev/ chỉ vào được ở bản dev', () {
      const s = Unauthenticated();
      expect(
        resolveRedirect(s, Routes.devGallery, allowDevRoutes: true),
        isNull,
      );
      expect(resolveRedirect(s, Routes.devGallery), Routes.login);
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

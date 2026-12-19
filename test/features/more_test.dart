import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smartomni_mobile/features/marketplace_vouchers/presentation/vouchers_screen.dart';
import 'package:smartomni_mobile/features/tiktok_settlements/presentation/settlements_screen.dart';
import 'package:smartomni_mobile/features/voucher_requests/presentation/voucher_requests_screen.dart';
import 'package:smartomni_mobile/core/auth/user_role.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/features/dashboard/presentation/dashboard_screen.dart';
import 'package:smartomni_mobile/features/merchant_more/domain/more_menu.dart';
import 'package:smartomni_mobile/features/ai_insights/presentation/ai_screens.dart';
import 'package:smartomni_mobile/features/marketplace/domain/marketplace_connection.dart';
import 'package:smartomni_mobile/features/marketplace/presentation/marketplace_screen.dart';
import 'package:smartomni_mobile/features/merchant_more/presentation/merchant_more_screen.dart';

import 'package:smartomni_mobile/features/auth/presentation/welcome_screen.dart';

import '../helpers/test_app.dart';

Future<void> _openMore(WidgetTester tester, String email) async {
  await loginAs(tester, email, tallView: true);
  await tester.tap(find.byKey(const Key('nav_more')));
  await tester.pumpAndSettle();
}

String _tag(WidgetTester tester, String key) =>
    tester.widget<SoStatusTag>(find.byKey(Key(key))).label;

void main() {
  group('moreMenuFor (phân quyền nhóm menu)', () {
    Map<MoreGroup, List<MoreItem>> menu(
      UserRole role, [
      MoreMenuFlags flags = moreMenuFlags,
    ]) => {for (final (g, items) in moreMenuFor(role, flags: flags)) g: items};

    test('Tenant Admin: đủ 4 nhóm, đủ mục PR 7 và PR 8', () {
      final m = menu(UserRole.tenantAdmin);
      expect(m.keys, [
        MoreGroup.analytics,
        MoreGroup.customerCare,
        MoreGroup.store,
        MoreGroup.other,
      ]);
      expect(m[MoreGroup.analytics], [
        MoreItem.revenue,
        MoreItem.storeHealth,
        MoreItem.aiForecast,
        MoreItem.salesCalendar,
      ]);
      expect(m[MoreGroup.customerCare], [
        MoreItem.inbox,
        MoreItem.customers,
        MoreItem.loyaltyTiers,
        MoreItem.platformVouchers,
        MoreItem.voucherRequests,
      ]);
      expect(m[MoreGroup.store], [
        MoreItem.storeProfile,
        MoreItem.marketplace,
        MoreItem.staff,
        MoreItem.subscription,
        MoreItem.tiktokReconciliation,
      ]);
      expect(m[MoreGroup.other], [
        MoreItem.support,
        MoreItem.language,
        MoreItem.logout,
      ]);
    });

    test('Manager: không có nhóm Cửa hàng (gồm Đối soát TikTok), Mốc hạng, '
        'Doanh thu', () {
      final m = menu(UserRole.staff);
      expect(m.keys, [
        MoreGroup.analytics,
        MoreGroup.customerCare,
        MoreGroup.other,
      ]);
      expect(m[MoreGroup.analytics], [
        MoreItem.storeHealth,
        MoreItem.aiForecast,
        MoreItem.salesCalendar,
      ]);
      expect(m[MoreGroup.customerCare], [
        MoreItem.inbox,
        MoreItem.customers,
        MoreItem.platformVouchers,
        MoreItem.voucherRequests,
      ]);
    });

    test('tắt cờ thì mục không hiện (không để "Sắp có")', () {
      const off = MoreMenuFlags(
        platformVouchers: false,
        voucherRequests: false,
        tiktokReconciliation: false,
      );
      final admin = menu(UserRole.tenantAdmin, off);
      expect(admin[MoreGroup.customerCare], [
        MoreItem.inbox,
        MoreItem.customers,
        MoreItem.loyaltyTiers,
      ]);
      expect(
        admin[MoreGroup.store],
        isNot(contains(MoreItem.tiktokReconciliation)),
      );
    });

    test('bật cờ thì mục PR sau hiện đúng chỗ, vẫn theo role', () {
      const all = MoreMenuFlags(
        storeHealth: true,
        salesCalendar: true,
        platformVouchers: true,
        voucherRequests: true,
        tiktokReconciliation: true,
      );
      final admin = menu(UserRole.tenantAdmin, all);
      expect(admin[MoreGroup.analytics], [
        MoreItem.revenue,
        MoreItem.storeHealth,
        MoreItem.aiForecast,
        MoreItem.salesCalendar,
      ]);
      expect(admin[MoreGroup.store], contains(MoreItem.tiktokReconciliation));
      final staff = menu(UserRole.staff, all);
      expect(staff.containsKey(MoreGroup.store), isFalse);
      expect(staff[MoreGroup.customerCare], [
        MoreItem.inbox,
        MoreItem.customers,
        MoreItem.platformVouchers,
        MoreItem.voucherRequests,
      ]);
    });
  });

  test('nhãn trạng thái kết nối sàn', () {
    expect(ConnectionStatus.connected.tag, ('Đã kết nối', SoStatus.success));
    expect(ConnectionStatus.error.tag, ('Lỗi kết nối', SoStatus.danger));
    expect(null.tag, ('Chưa kết nối', SoStatus.neutral));
  });

  testWidgets('Staff: hồ sơ + Phân tích, không có nhóm Cửa hàng', (
    tester,
  ) async {
    await _openMore(tester, 'staff@demo.vn');

    expect(find.text('Lê Nhân Viên'), findsOneWidget);
    expect(find.text('staff@demo.vn'), findsOneWidget);
    expect(find.text('Nhân viên · Shop Demo'), findsOneWidget);
    // Mã cửa hàng (subdomain) thay cho TENANT-id; không còn dòng "Bản dev".
    expect(find.text('TENANT-1'), findsNothing);
    expect(find.textContaining('Bản dev'), findsNothing);
    expect(find.text('Mã cửa hàng:'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('profile_store_code')),
        matching: find.text('shopdemo'),
      ),
      findsOneWidget,
    );
    expect(find.text('Phân tích'), findsOneWidget);
    expect(find.text('Chăm sóc khách'), findsOneWidget);
    expect(find.text('Khác'), findsOneWidget);
    expect(find.byKey(const Key('more_group_store')), findsNothing);
    expect(find.byKey(const Key('menu_marketplace')), findsNothing);
    // Manager không thấy số tiền, Mốc hạng; không còn mục "Sắp có".
    expect(find.byKey(const Key('menu_revenue')), findsNothing);
    expect(find.byKey(const Key('menu_loyalty_tiers')), findsNothing);
    expect(find.text('Danh sách hoàn/trả'), findsNothing);
    expect(find.text('Sắp có'), findsNothing);

    await tapVisible(tester, find.byKey(const Key('menu_ai')));
    expect(find.byType(SkuForecastScreen), findsOneWidget);
    expect(find.text('Chọn SKU'), findsWidgets);
  });

  testWidgets('Admin: Kết nối sàn hiện trạng thái 2 sàn, mở được T-10', (
    tester,
  ) async {
    await _openMore(tester, 'admin@demo.vn');

    expect(find.byKey(const Key('more_group_store')), findsOneWidget);
    expect(_tag(tester, 'connection_shopee'), 'Đã kết nối');
    expect(_tag(tester, 'connection_tiktokShop'), 'Lỗi kết nối');

    await tapVisible(tester, find.byKey(const Key('menu_marketplace')));
    expect(find.byType(MarketplaceScreen), findsOneWidget);
  });

  testWidgets('Đăng xuất: hủy thì ở lại, xác nhận thì về A-00 Giới thiệu', (
    tester,
  ) async {
    await _openMore(tester, 'admin@demo.vn');

    await tapVisible(tester, find.byKey(const Key('logout_tile')));
    expect(find.text('Bạn có chắc muốn đăng xuất?'), findsOneWidget);
    await tapVisible(tester, find.text('Hủy'));
    expect(find.byType(MerchantMoreScreen), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('logout_tile')));
    await tapVisible(tester, find.byKey(const Key('logout_confirm')));
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  testWidgets('M-50 bản Admin vừa bề rộng 360dp', (tester) async {
    useNarrowPhone(tester);
    await loginAs(tester, 'admin@demo.vn');
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('M-50: sao chép mã cửa hàng vào clipboard, báo Đã sao chép', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _openMore(tester, 'admin@demo.vn');

    await tapVisible(tester, find.byKey(const Key('profile_store_code_copy')));
    expect(copied, 'shopdemo');
    expect(find.text('Đã sao chép'), findsOneWidget);
  });

  testWidgets('Admin: Doanh thu mở M-10; Hồ sơ cửa hàng ở nhóm Cửa hàng', (
    tester,
  ) async {
    await _openMore(tester, 'admin@demo.vn');
    expect(
      find.descendant(
        of: find.byKey(const Key('more_group_store')),
        matching: find.byKey(const Key('menu_store_profile')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('more_group_customerCare')),
        matching: find.byKey(const Key('menu_loyalty_tiers')),
      ),
      findsOneWidget,
    );
    await tapVisible(tester, find.byKey(const Key('menu_revenue')));
    expect(find.byType(DashboardScreen), findsOneWidget);
  });

  testWidgets('PR 8: Manager mở Voucher sàn, Yêu cầu voucher; không thấy Đối '
      'soát TikTok', (tester) async {
    await _openMore(tester, 'staff@demo.vn');
    expect(find.byKey(const Key('menu_settlements')), findsNothing);
    await tapVisible(tester, find.byKey(const Key('menu_vouchers')));
    expect(find.byType(VouchersScreen), findsOneWidget);
    final ctx = tester.element(find.byType(VouchersScreen));
    GoRouter.of(ctx).pop();
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('menu_voucher_requests')));
    expect(find.byType(VoucherRequestsScreen), findsOneWidget);
  });

  testWidgets('PR 8: Tenant Admin mở Đối soát TikTok từ nhóm Cửa hàng', (
    tester,
  ) async {
    await _openMore(tester, 'admin@demo.vn');
    expect(
      find.descendant(
        of: find.byKey(const Key('more_group_store')),
        matching: find.byKey(const Key('menu_settlements')),
      ),
      findsOneWidget,
    );
    await tapVisible(tester, find.byKey(const Key('menu_settlements')));
    expect(find.byType(SettlementsScreen), findsOneWidget);
  });
}

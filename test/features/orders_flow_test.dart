import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/features/auth/data/auth_mock_repository.dart';
import 'package:smartomni_mobile/features/orders/data/orders_repositories.dart';
import 'package:smartomni_mobile/features/orders/presentation/order_detail_screen.dart';
import 'package:smartomni_mobile/features/orders/presentation/orders_providers.dart';

import '../helpers/test_app.dart';

/// Giờ cố định cho dữ liệu mẫu và nhãn ngày: 14h, nên đơn "1–5 giờ trước"
/// luôn thuộc "Hôm nay" dù test chạy lúc mấy giờ.
final _now = DateTime(2026, 10, 15, 14);

/// [tallView]: khung test cao 2000px để danh sách dựng đủ mọi hàng.
Future<OrdersMockRepository> _openOrders(
  WidgetTester tester, {
  bool tallView = true,
}) async {
  if (tallView) {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }
  final repo = OrdersMockRepository(clock: () => _now);
  await pumpSmartOmniApp(
    tester,
    overrides: [
      ordersRepositoryProvider.overrideWithValue(repo),
      clockProvider.overrideWithValue(() => _now),
    ],
  );
  await openLogin(tester);
  await tester.enterText(find.byKey(const Key('login_email')), 'staff@demo.vn');
  await tester.enterText(
    find.byKey(const Key('login_password')),
    MockAccounts.password,
  );
  await tester.tap(find.byKey(const Key('login_submit')));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await revealCentered(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('M-21 Tạm giữ: banner info, không có Chuẩn bị hàng, vẫn '
      'ghi nhận hoàn/trả, không có In vận đơn', (tester) async {
    await _openOrders(tester);
    await openLegacyOrder(tester, 1008);

    expect(find.byType(OrderDetailScreen), findsOneWidget);
    expect(
      tester.widget<SoStatusTag>(find.byKey(const Key('order_status'))).label,
      'Tạm giữ',
    );
    final banner = tester.widget<SoBanner>(
      find.byKey(const Key('order_on_hold_banner')),
    );
    expect(banner.tone, SoBannerTone.info);
    expect(find.byKey(const Key('order_pending_banner')), findsNothing);
    expect(find.byKey(const Key('order_prepare')), findsNothing);
    // Hoàn/trả xử lý ở tab Trả hàng của M-20 (PR 6).
    expect(find.byKey(const Key('order_return')), findsNothing);
    expect(find.byKey(const Key('order_label')), findsNothing);
  });

  testWidgets('M-21: Chuẩn bị hàng chuyển PENDING -> Chờ giao', (tester) async {
    await _openOrders(tester);
    await openLegacyOrder(tester, 1001);
    expect(find.byType(OrderDetailScreen), findsOneWidget);
    expect(find.byKey(const Key('order_pending_banner')), findsOneWidget);

    await _tap(tester, find.byKey(const Key('order_prepare')));
    expect(find.text('Đã chuyển sang Chờ giao'), findsOneWidget);
    expect(
      tester.widget<SoStatusTag>(find.byKey(const Key('order_status'))).label,
      'Chờ giao',
    );
    expect(find.byKey(const Key('order_pending_banner')), findsNothing);
    expect(find.byKey(const Key('order_prepare')), findsNothing);
    // Hết nút: không còn "Ghi nhận hoàn/trả" (PR 6).
    expect(find.byType(SoActionBar), findsNothing);
  });

  testWidgets('M-21: đơn đã hủy không có nút nào ở thanh dưới', (tester) async {
    await _openOrders(tester);
    await openLegacyOrder(tester, 1005);
    expect(find.byKey(const Key('order_prepare')), findsNothing);
    expect(find.byKey(const Key('order_return')), findsNothing);
    expect(find.byType(SoActionBar), findsNothing);
  });

  testWidgets('M-21 cũ không còn "Ghi nhận hoàn/trả" (PR 6: hoàn/trả theo '
      'sàn ở tab Trả hàng của M-20)', (tester) async {
    await _openOrders(tester);
    await openLegacyOrder(tester, 1002);
    expect(find.byType(OrderDetailScreen), findsOneWidget);
    expect(find.byKey(const Key('order_return')), findsNothing);
    expect(find.text('Ghi nhận hoàn/trả'), findsNothing);
  });

  testWidgets('M-21 vừa bề rộng 360dp', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _openOrders(tester, tallView: false);
    await openLegacyOrder(tester, 1006);
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

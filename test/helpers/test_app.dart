import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smartomni_mobile/app/router/routes.dart';
import 'package:smartomni_mobile/features/orders/presentation/orders_providers.dart';
import 'package:smartomni_mobile/app/app.dart';
import 'package:smartomni_mobile/app/bootstrap.dart';
import 'package:smartomni_mobile/app/config/app_config.dart';
import 'package:smartomni_mobile/app/locale/locale_controller.dart';
import 'package:smartomni_mobile/core/storage/last_shop_storage.dart';
import 'package:smartomni_mobile/core/storage/token_storage.dart';
import 'package:smartomni_mobile/features/auth/data/auth_mock_repository.dart';
import 'package:smartomni_mobile/features/marketplace/presentation/marketplace_oauth.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';

/// Cấu hình dùng trong test: luôn chạy mock, không gọi mạng.
const testConfig = AppConfig(
  flavor: Flavor.dev,
  apiBaseUrl: 'http://localhost:8080',
  useMock: true,
);

/// Dựng toàn bộ app ở chế độ mock để test luồng người dùng.
Future<InMemoryTokenStorage> pumpSmartOmniApp(
  WidgetTester tester, {
  String? savedToken,
  List<Override> overrides = const [],
  LocaleStorage? localeStorage,
  LastShopStorage? lastShopStorage,
}) async {
  MockDelay.enabled = false;
  final storage = InMemoryTokenStorage(savedToken);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutoRetry,
      overrides: [
        appConfigProvider.overrideWithValue(testConfig),
        tokenStorageProvider.overrideWithValue(storage),
        lastShopStorageProvider.overrideWithValue(
          lastShopStorage ?? InMemoryLastShopStorage(),
        ),
        localeStorageProvider.overrideWithValue(
          localeStorage ?? InMemoryLocaleStorage(),
        ),
        deepLinkSourceProvider.overrideWithValue(FakeDeepLinkSource()),
        oauthPendingStoreProvider.overrideWithValue(
          InMemoryOAuthPendingStore(),
        ),
        ...overrides,
      ],
      child: const SmartOmniApp(),
    ),
  );
  await tester.pumpAndSettle();
  return storage;
}

/// Dựng app, đăng nhập bằng tài khoản demo [email] (mật khẩu mock chung).
///
/// [tallView]: khung test cao 2000px để `ListView` dựng đủ mọi hàng.
Future<InMemoryTokenStorage> loginAs(
  WidgetTester tester,
  String email, {
  List<Override> overrides = const [],
  bool tallView = false,
}) async {
  if (tallView) {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }
  final storage = await pumpSmartOmniApp(tester, overrides: overrides);
  await openLogin(tester);
  await tester.enterText(find.byKey(const Key('login_email')), email);
  await tester.enterText(
    find.byKey(const Key('login_password')),
    MockAccounts.password,
  );
  await tester.tap(find.byKey(const Key('login_submit')));
  await tester.pumpAndSettle();
  return storage;
}

/// Từ A-00 Giới thiệu (màn đầu khi chưa đăng nhập) bấm "Đăng nhập" ở header
/// để sang A-02.
Future<void> openLogin(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('welcome_login')));
  await tester.pumpAndSettle();
}

/// Cuộn [finder] vào giữa vùng cuộn. Nội dung chạy dưới AppBar kính và thanh
/// tab nổi, nên mục nằm sát mép trên/dưới (chỗ `ensureVisible` để nó) có thể
/// bị khung che và chạm trúng khung.
Future<void> revealCentered(WidgetTester tester, Finder finder) async {
  // Danh sách dựng lười: mục ở dưới chưa có trong cây thì cuộn tới trước.
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).hitTestable().last,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
}

/// Cuộn tới [finder] (vào giữa vùng cuộn) rồi chạm.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await revealCentered(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Giả lập điện thoại hẹp 360dp.
void useNarrowPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Deep link giả: [initial] lúc mở app, [send] khi app đang chạy.
class FakeDeepLinkSource implements DeepLinkSource {
  FakeDeepLinkSource([this.initial]);

  final Uri? initial;
  final _links = StreamController<Uri>.broadcast();

  void send(Uri uri) => _links.add(uri);

  @override
  Future<Uri?> initialLink() async => initial;

  @override
  Stream<Uri> get links => _links.stream;
}

/// Mở M-21 (đơn hợp nhất `/api/v1/orders`) của đơn [orderId] như từ Tổng quan
/// / Hộp thư. Tab Đơn hàng giờ là Trung tâm đơn hàng (đơn sàn) nên không còn
/// đi qua danh sách cũ. Đọc đơn bằng `fetchOrders` (cùng lời gọi của Tổng
/// quan), không tính thêm lần gọi `GET /orders/{id}`.
Future<void> openLegacyOrder(WidgetTester tester, int orderId) async {
  final ctx = tester.element(find.byType(Navigator).first);
  final container = ProviderScope.containerOf(ctx);
  final pending = container.read(ordersRepositoryProvider).fetchOrders();
  await tester.pumpAndSettle();
  final page = await pending;
  final order = page.items.firstWhere((o) => o.id == orderId);
  unawaited(GoRouter.of(ctx).push(Routes.merchantOrderDetail, extra: order));
  await tester.pumpAndSettle();
}

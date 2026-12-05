import 'package:dio/dio.dart' show RequestOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/app/config/app_config.dart';
import 'package:smartomni_mobile/app/router/routes.dart';
import 'package:smartomni_mobile/core/auth/jwt_decoder.dart';
import 'package:smartomni_mobile/core/auth/session.dart';
import 'package:smartomni_mobile/core/auth/user_role.dart';
import 'package:smartomni_mobile/core/network/api_client.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/storage/last_shop_storage.dart';
import 'package:smartomni_mobile/core/storage/token_storage.dart';
import 'package:smartomni_mobile/features/auth/data/auth_mock_repository.dart';
import 'package:smartomni_mobile/features/auth/domain/auth_failure.dart';
import 'package:smartomni_mobile/features/auth/presentation/auth_controller.dart';
import 'package:smartomni_mobile/features/customer_shop/domain/customer_shop.dart';
import 'package:smartomni_mobile/features/customer_shop/presentation/customer_shop_providers.dart';
import 'package:smartomni_mobile/features/customer_shop/presentation/customer_shops_screen.dart';
import 'package:smartomni_mobile/features/loyalty/presentation/loyalty_providers.dart';
import 'package:smartomni_mobile/features/storefront/presentation/storefront_screens.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

/// Tài khoản khách dùng chung mọi cửa hàng (spec
/// docs/specs/customer-global-account-mobile.md mục 3.3). Chỉ dùng BE giả
/// ([FakeBackend]) hoặc mock, không gọi BE thật.

String _jwt(String role, {int? tenantId, String? subdomain}) =>
    JwtDecoder.buildUnsigned({
      'sub': '42',
      'role': role,
      'tenantId': ?tenantId,
      'subdomain': ?subdomain,
      'exp':
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
          1000,
    });

Map<String, Object?> _auth(
  String role, {
  int? tenantId,
  String? subdomain,
  String email = 'khach@mail.vn',
}) => {
  'access_token': _jwt(role, tenantId: tenantId, subdomain: subdomain),
  'refresh_token': 'r1',
  'user_info': {
    'id': 42,
    'email': email,
    'role': role,
    'tenant_id': tenantId,
    'subdomain': subdomain,
  },
};

Map<String, Object?> _storeError(int status, String code) => {
  'success': false,
  'message': code,
  'code': code,
};

const _remote = AppConfig(
  flavor: Flavor.dev,
  apiBaseUrl: 'http://test',
  useMock: false,
);

ProviderContainer _remoteContainer(
  FakeBackend backend, {
  TokenStorage? tokens,
  LastShopStorage? lastShop,
}) {
  final storage = tokens ?? InMemoryTokenStorage();
  final c = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(_remote),
      tokenStorageProvider.overrideWithValue(storage),
      lastShopStorageProvider.overrideWithValue(
        lastShop ?? InMemoryLastShopStorage(),
      ),
      dioProvider.overrideWithValue(fakeDio(backend)),
      tokenRefresherProvider.overrideWithValue(
        TokenRefresher(dio: fakeDio(backend), storage: storage),
      ),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

Future<void> _settle(ProviderContainer c) async {
  c.read(authControllerProvider);
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
    if (c.read(authControllerProvider) is! AuthUnknown) break;
  }
}

Object? _loginSubdomain(RequestOptions o) => (o.data as Map)['subdomain'];

void main() {
  group('đăng nhập nhớ cửa hàng gần nhất (last_shop_subdomain)', () {
    test('email trùng email đã lưu -> gửi kèm subdomain', () async {
      final backend = FakeBackend(
        (o) async =>
            (200, ok(_auth('CUSTOMER', tenantId: 3, subdomain: 'hoamoc'))),
      );
      final c = _remoteContainer(
        backend,
        lastShop: InMemoryLastShopStorage(
          const LastShop(email: 'khach@mail.vn', subdomain: 'hoamoc'),
        ),
      );
      await _settle(c);
      await c
          .read(authControllerProvider.notifier)
          .login(email: ' Khach@Mail.vn ', password: '123456');

      expect(_loginSubdomain(backend.requests.single), 'hoamoc');
      expect(c.read(currentSessionProvider)!.tenantId, 3);
    });

    test('email khác (vd. chủ cửa hàng trên cùng máy) -> không gửi '
        'subdomain, không ghi đè cửa hàng của khách', () async {
      final backend = FakeBackend(
        (o) async => (
          200,
          ok(
            _auth(
              'TENANT_ADMIN',
              tenantId: 1,
              subdomain: 'shopcuatoi',
              email: 'owner@shop.vn',
            ),
          ),
        ),
      );
      final lastShop = InMemoryLastShopStorage(
        const LastShop(email: 'khach@mail.vn', subdomain: 'hoamoc'),
      );
      final c = _remoteContainer(backend, lastShop: lastShop);
      await _settle(c);
      await c
          .read(authControllerProvider.notifier)
          .login(email: 'owner@shop.vn', password: '123456');

      final body = backend.requests.single.data as Map;
      expect(body.containsKey('subdomain'), isFalse);
      expect(c.read(currentRoleProvider), UserRole.tenantAdmin);
      // Chỉ ghi khi phiên là khách.
      expect(lastShop.value!.subdomain, 'hoamoc');
    });

    for (final (status, code) in [
      (404, 'STORE_NOT_FOUND'),
      (403, 'TENANT_LOCKED'),
    ]) {
      test('cửa hàng đã lưu lỗi $code -> xóa key, đăng nhập lại không kèm '
          'subdomain', () async {
        final backend = FakeBackend(
          (o) async => _loginSubdomain(o) != null
              ? (status, _storeError(status, code))
              : (200, ok(_auth('CUSTOMER'))),
        );
        final lastShop = InMemoryLastShopStorage(
          const LastShop(email: 'khach@mail.vn', subdomain: 'dadong'),
        );
        final c = _remoteContainer(backend, lastShop: lastShop);
        await _settle(c);
        await c
            .read(authControllerProvider.notifier)
            .login(email: 'khach@mail.vn', password: '123456');

        expect(backend.requests.map(_loginSubdomain), ['dadong', null]);
        expect(lastShop.value, isNull);
        expect(c.read(authControllerProvider), isA<Authenticated>());
      });
    }

    test('lỗi khác (sai mật khẩu) -> không thử lại, giữ key', () async {
      final backend = FakeBackend(
        (o) async => (401, apiError('Email hoặc mật khẩu không chính xác')),
      );
      final lastShop = InMemoryLastShopStorage(
        const LastShop(email: 'khach@mail.vn', subdomain: 'hoamoc'),
      );
      final c = _remoteContainer(backend, lastShop: lastShop);
      await _settle(c);
      await expectLater(
        c
            .read(authControllerProvider.notifier)
            .login(email: 'khach@mail.vn', password: 'sai'),
        throwsA(isA<LoginFailure>()),
      );
      expect(backend.requests, hasLength(1));
      expect(lastShop.value, isNotNull);
    });

    test('đăng nhập / switch-shop của khách ghi key {email, subdomain}; '
        'đăng xuất thì xóa', () async {
      final backend = FakeBackend(
        (o) async => switch (o.path) {
          ApiPaths.switchShop => (
            200,
            ok(_auth('CUSTOMER', tenantId: 9, subdomain: 'bepxinh')),
          ),
          ApiPaths.logout => (200, ok()),
          _ => (200, ok(_auth('CUSTOMER', tenantId: 3, subdomain: 'hoamoc'))),
        },
      );
      final lastShop = InMemoryLastShopStorage();
      final c = _remoteContainer(backend, lastShop: lastShop);
      await _settle(c);
      final auth = c.read(authControllerProvider.notifier);

      await auth.login(email: 'Khach@Mail.vn', password: '123456');
      expect(lastShop.value!.email, 'khach@mail.vn');
      expect(lastShop.value!.subdomain, 'hoamoc');

      await auth.switchShop('bepxinh');
      expect(lastShop.value!.subdomain, 'bepxinh');
      expect(c.read(currentSessionProvider)!.tenantId, 9);

      await auth.logout();
      expect(lastShop.value, isNull);
    });

    test('phiên khách chưa có cửa hàng -> không ghi key', () async {
      final backend = FakeBackend((o) async => (200, ok(_auth('CUSTOMER'))));
      final lastShop = InMemoryLastShopStorage();
      final c = _remoteContainer(backend, lastShop: lastShop);
      await _settle(c);
      await c
          .read(authControllerProvider.notifier)
          .login(email: 'khach@mail.vn', password: '123456');
      expect(lastShop.value, isNull);
    });
  });

  test('phiên khách chưa có cửa hàng: chỉ gọi /loyalty/me/shops, không gọi '
      'API loyalty hay storefront', () async {
    final backend = FakeBackend(
      (o) async => (
        200,
        ok([
          {
            'tenantId': 3,
            'subdomain': 'hoamoc',
            'name': 'Hoa Mộc',
            'tier': null,
            'points': 0,
            'locked': false,
          },
        ]),
      ),
    );
    final c = _remoteContainer(
      backend,
      tokens: InMemoryTokenStorage(_jwt('CUSTOMER'), 'r1'),
    );
    await _settle(c);
    expect(c.read(currentSessionProvider)!.tenantId, isNull);

    expect(await c.read(currentShopProvider.future), isNull);
    expect((await c.read(loyaltySummaryProvider.future)).totalPoints, 0);
    expect(await c.read(vouchersProvider.future), isEmpty);
    expect((await c.read(storefrontPageProvider(0).future)).items, isEmpty);
    expect(await c.read(myShopsProvider.future), hasLength(1));

    expect(backend.requests.map((r) => r.path).toSet(), {
      ApiPaths.loyaltyMyShops,
    });
  });

  test('C-20 sau khi chuyển cửa hàng: điểm là của cửa hàng mới (BE đọc '
      'tenant từ token, provider tải lại)', () async {
    const points = {1: 620, 2: 120};
    int? tenantOf(RequestOptions o) {
      final auth = '${o.headers['Authorization'] ?? ''}';
      final payload = JwtDecoder.decodePayload(
        auth.replaceFirst('Bearer ', ''),
      );
      return (payload?['tenantId'] as num?)?.toInt();
    }

    final backend = FakeBackend(
      (o) async => switch (o.path) {
        ApiPaths.loyaltyMyShops => (
          200,
          ok([
            for (final (id, code, name) in [
              (1, 'shopdemo', 'Shop Demo'),
              (2, 'hoamoc', 'Hoa Mộc'),
            ])
              {
                'tenantId': id,
                'subdomain': code,
                'name': name,
                'tier': null,
                'points': points[id],
                'locked': false,
              },
          ]),
        ),
        ApiPaths.switchShop => (
          200,
          ok(_auth('CUSTOMER', tenantId: 2, subdomain: 'hoamoc')),
        ),
        ApiPaths.loyaltyMe => (
          200,
          ok({'totalPoints': points[tenantOf(o)], 'tier': null}),
        ),
        _ => (200, ok(<Object?>[])),
      },
    );
    final storage = InMemoryTokenStorage(
      _jwt('CUSTOMER', tenantId: 1, subdomain: 'shopdemo'),
      'r1',
    );
    final c = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(_remote),
        tokenStorageProvider.overrideWithValue(storage),
        lastShopStorageProvider.overrideWithValue(InMemoryLastShopStorage()),
        tokenRefresherProvider.overrideWithValue(
          TokenRefresher(dio: fakeDio(backend), storage: storage),
        ),
        // Dio có AuthInterceptor như app thật: gắn token đang lưu.
        dioProvider.overrideWith((ref) {
          final dio = fakeDio(backend);
          dio.interceptors.add(
            AuthInterceptor(
              tokenStorage: storage,
              refresher: ref.watch(tokenRefresherProvider),
              retry: dio.fetch,
              onUnauthorized: (_) {},
            ),
          );
          return dio;
        }),
      ],
    );
    addTearDown(c.dispose);
    await _settle(c);
    final sub = c.listen(loyaltySummaryProvider, (_, _) {});
    addTearDown(sub.close);

    expect((await c.read(loyaltySummaryProvider.future)).totalPoints, 620);
    expect((await c.read(currentShopProvider.future))!.name, 'Shop Demo');

    await c.read(authControllerProvider.notifier).switchShop('hoamoc');

    expect((await c.read(currentShopProvider.future))!.name, 'Hoa Mộc');
    expect((await c.read(loyaltySummaryProvider.future)).totalPoints, 120);
    final lastMe = backend.requests.lastWhere(
      (r) => r.path == ApiPaths.loyaltyMe,
    );
    expect(tenantOf(lastMe), 2);
    expect(lastMe.headers.containsKey('X-Tenant-Id'), isFalse);
  });

  test('router: khách chưa có cửa hàng vào được C-10 và C-00, không bị đá '
      'về đăng nhập', () {
    const noShop = Authenticated(
      Session(accessToken: 't', userId: 42, role: UserRole.customer),
    );
    expect(resolveRedirect(noShop, Routes.customerShop), isNull);
    expect(resolveRedirect(noShop, Routes.customerShops), isNull);
    expect(resolveRedirect(noShop, Routes.customerLoyalty), isNull);
    expect(resolveRedirect(noShop, Routes.login), Routes.customerShop);
    expect(resolveRedirect(noShop, Routes.splash), Routes.customerShop);
  });

  group('mở app với phiên khách chưa có cửa hàng (mock)', () {
    String noShopToken() => mockSession(
      userId: 3,
      role: 'CUSTOMER',
      tenantId: null,
      email: 'customer@demo.vn',
      now: DateTime.now(),
    ).accessToken;

    const demo = CustomerShop(
      tenantId: 1,
      code: 'shopdemo',
      name: 'Shop Demo',
      points: 620,
      tierName: 'Gold',
    );

    testWidgets('một cửa hàng -> tự chuyển sang cửa hàng đó', (tester) async {
      final storage = await pumpSmartOmniApp(
        tester,
        savedToken: noShopToken(),
        overrides: [
          myShopsProvider.overrideWith((ref) async => const [demo]),
        ],
      );
      await tester.pumpAndSettle();

      expect(find.byType(StorefrontScreen), findsOneWidget);
      expect(find.byType(CustomerShopsScreen), findsNothing);
      expect(find.byKey(const Key('shop_switcher')), findsOneWidget);
      final session = Session.fromToken((await storage.readToken())!)!;
      expect(session.tenantId, 1);
    });

    testWidgets('nhiều cửa hàng -> mở C-00 để chọn; chọn xong về C-10', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpSmartOmniApp(tester, savedToken: noShopToken());
      await tester.pumpAndSettle();

      expect(find.byType(CustomerShopsScreen), findsOneWidget);
      expect(find.byKey(const Key('shop_current')), findsNothing);

      await tester.tap(find.byKey(const Key('shop_2')));
      await tester.pumpAndSettle();
      expect(find.byType(CustomerShopsScreen), findsNothing);
      expect(find.text('Son kem lì Hoa Mộc'), findsOneWidget);
    });

    testWidgets('chưa có cửa hàng nào -> C-10 mời thêm cửa hàng theo mã', (
      tester,
    ) async {
      await pumpSmartOmniApp(
        tester,
        savedToken: noShopToken(),
        overrides: [myShopsProvider.overrideWith((ref) async => const [])],
      );
      await tester.pumpAndSettle();

      expect(find.byType(CustomerShopsScreen), findsNothing);
      expect(find.byKey(const Key('no_shop')), findsOneWidget);
      expect(find.text('Thêm cửa hàng'), findsOneWidget);
    });
  });
}

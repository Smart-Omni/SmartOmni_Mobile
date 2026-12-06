import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/auth/jwt_decoder.dart';
import 'package:smartomni_mobile/core/auth/session.dart';
import 'package:smartomni_mobile/core/auth/user_role.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/features/auth/data/auth_remote_repository.dart';
import 'package:smartomni_mobile/features/customer_shop/data/customer_shop_remote_repository.dart';

import '../helpers/fake_backend.dart';

/// Test chỉ dùng BE giả ([FakeBackend]), không gọi BE thật.

String _jwt(int? tenantId, String? subdomain) => JwtDecoder.buildUnsigned({
  'sub': '42',
  'role': 'CUSTOMER',
  'tenantId': ?tenantId,
  'subdomain': ?subdomain,
  'exp':
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
      1000,
});

/// `AuthResponse` của `POST /auth/switch-shop`.
Map<String, Object?> switchShopResponse(int tenantId, String subdomain) => {
  'access_token': _jwt(tenantId, subdomain),
  'refresh_token': 'r-$subdomain',
  'token_type': 'Bearer',
  'expires_in': 3600,
  'user_info': {
    'id': 42,
    'email': 'khach@mail.vn',
    'full_name': 'Trần Khách',
    'role': 'CUSTOMER',
    'tenant_id': tenantId,
    'subdomain': subdomain,
  },
};

final _current = Session(
  accessToken: _jwt(null, null),
  userId: 42,
  role: UserRole.customer,
);

Matcher _apiError(ApiErrorType type, String message) => throwsA(
  isA<ApiException>()
      .having((e) => e.type, 'type', type)
      .having((e) => e.message, 'message', message),
);

void main() {
  group('listMyShops', () {
    test('map CustomerShopDto camelCase; tier null giữ null; bỏ phần tử '
        'thiếu tenantId', () async {
      final backend = FakeBackend(
        (o) async => (
          200,
          ok([
            {
              'tenantId': 7,
              'subdomain': 'Shop-Demo',
              'name': 'Shop Demo',
              'logoUrl': 'https://cdn/logo.png',
              'tier': 'Khách VIP',
              'points': 1234,
              'locked': false,
              'joinedAt': '2026-12-01T03:00:00Z',
            },
            {
              'tenantId': 9,
              'subdomain': 'tiemcu',
              'name': 'Tiệm Cũ',
              'logoUrl': null,
              'tier': null,
              'points': 0,
              'locked': true,
              'joinedAt': '2026-12-02T03:00:00Z',
            },
            {'subdomain': 'hong', 'name': 'Thiếu id'},
          ]),
        ),
      );
      final shops = await CustomerShopRemoteRepository(
        fakeDio(backend),
      ).listMyShops();

      expect(backend.requests.single.path, ApiPaths.loyaltyMyShops);
      expect(backend.requests.single.method, 'GET');
      expect(shops, hasLength(2));
      final demo = shops.first;
      expect(demo.tenantId, 7);
      expect(demo.code, 'shop-demo');
      expect(demo.name, 'Shop Demo');
      expect(demo.logoUrl, 'https://cdn/logo.png');
      expect(demo.tierName, 'Khách VIP');
      expect(demo.points, 1234);
      expect(demo.locked, isFalse);

      final locked = shops.last;
      expect(locked.tierName, isNull);
      expect(locked.logoUrl, isNull);
      expect(locked.locked, isTrue);
    });
  });

  group('previewShop', () {
    test('gọi API công khai by-subdomain (mã chữ thường), đọc storeName '
        'và logoUrl', () async {
      final backend = FakeBackend(
        (o) async => (
          200,
          ok({
            'subdomain': 'bepxinh',
            'storeName': 'Bếp Xinh',
            'logoUrl': 'https://cdn/bep.png',
            'status': 'ACTIVE',
          }),
        ),
      );
      final preview = await CustomerShopRemoteRepository(
        fakeDio(backend),
      ).previewShop(' BepXinh ');

      expect(backend.requests.single.path, ApiPaths.publicTenant('bepxinh'));
      expect(ApiPaths.isPublic(ApiPaths.publicTenant('bepxinh')), isTrue);
      expect(preview.code, 'bepxinh');
      expect(preview.name, 'Bếp Xinh');
      expect(preview.logoUrl, 'https://cdn/bep.png');
      expect(preview.tenantId, isNull);
    });

    test('404 -> notFound, câu "không tìm thấy"', () {
      final backend = FakeBackend(
        (o) async => (404, apiError('Không tìm thấy cửa hàng')),
      );
      expect(
        CustomerShopRemoteRepository(fakeDio(backend)).previewShop('khongco'),
        _apiError(ApiErrorType.notFound, 'Không tìm thấy cửa hàng với mã này.'),
      );
    });

    test('cửa hàng khóa (400 hoặc status khác ACTIVE) -> không khả dụng', () {
      const message = 'Cửa hàng này hiện không hoạt động.';
      final locked400 = FakeBackend(
        (o) async => (400, apiError('Cửa hàng hiện đang tạm ngưng hoạt động')),
      );
      expect(
        CustomerShopRemoteRepository(fakeDio(locked400)).previewShop('x-y-z'),
        _apiError(ApiErrorType.validation, message),
      );
      final lockedStatus = FakeBackend(
        (o) async => (
          200,
          ok({'subdomain': 'xyz', 'storeName': 'X', 'status': 'LOCKED'}),
        ),
      );
      expect(
        CustomerShopRemoteRepository(fakeDio(lockedStatus)).previewShop('xyz'),
        _apiError(ApiErrorType.validation, message),
      );
    });
  });

  group('AuthRemoteRepository.switchShop (tham gia = chuyển cửa hàng)', () {
    test(
      'POST switch-shop { subdomain } -> phiên mới mang tenant đó',
      () async {
        final backend = FakeBackend(
          (o) async => (200, ok(switchShopResponse(9, 'bepxinh'))),
        );
        final session = await AuthRemoteRepository(
          fakeDio(backend),
        ).switchShop('BepXinh', current: _current);

        final req = backend.requests.single;
        expect(req.path, ApiPaths.switchShop);
        expect(req.method, 'POST');
        expect(req.data, {'subdomain': 'bepxinh'});
        expect(req.headers.containsKey('X-Tenant-Id'), isFalse);
        expect(session.tenantId, 9);
        expect(session.subdomain, 'bepxinh');
        expect(session.refreshToken, 'r-bepxinh');
        expect(session.role, UserRole.customer);
      },
    );

    test('STORE_NOT_FOUND -> notFound; TENANT_LOCKED -> câu tạm khóa', () {
      FakeBackend fail(int status, String code) => FakeBackend(
        (o) async => (status, {'success': false, 'message': 'x', 'code': code}),
      );
      expect(
        AuthRemoteRepository(
          fakeDio(fail(404, 'STORE_NOT_FOUND')),
        ).switchShop('khongco', current: _current),
        _apiError(ApiErrorType.notFound, 'Không tìm thấy cửa hàng với mã này.'),
      );
      expect(
        AuthRemoteRepository(
          fakeDio(fail(403, 'TENANT_LOCKED')),
        ).switchShop('tiemcu', current: _current),
        _apiError(
          ApiErrorType.forbidden,
          'Cửa hàng này đang tạm khóa, chưa chuyển sang được.',
        ),
      );
    });
  });
}

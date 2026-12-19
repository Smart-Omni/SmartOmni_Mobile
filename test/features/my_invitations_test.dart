import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/auth/jwt_decoder.dart';
import 'package:smartomni_mobile/core/auth/session.dart';
import 'package:smartomni_mobile/core/auth/user_role.dart';
import 'package:smartomni_mobile/core/network/api_client.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/storage/token_storage.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/auth/data/auth_mock_repository.dart';
import 'package:smartomni_mobile/features/auth/presentation/manager_signup_link.dart';
import 'package:smartomni_mobile/features/auth/presentation/welcome_screen.dart';
import 'package:smartomni_mobile/features/dashboard/presentation/dashboard_screen.dart';
import 'package:smartomni_mobile/features/marketplace/presentation/marketplace_oauth.dart';
import 'package:smartomni_mobile/features/staff/data/my_invitation_repositories.dart';
import 'package:smartomni_mobile/features/staff/domain/invitation.dart';
import 'package:smartomni_mobile/features/staff/presentation/my_invitations_screen.dart';
import 'package:smartomni_mobile/features/staff/presentation/staff_providers.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

const _me = Session(
  accessToken: 't',
  userId: 6,
  role: UserRole.staff,
  email: MockAccounts.newManager,
);

void main() {
  setUp(() => MockDelay.enabled = false);

  test('JSON lời mời nhận được: tên cửa hàng, mã, tenant', () {
    final i = ManagerInvitation.fromJson({
      'id': 21,
      'tenantId': 1,
      'companyName': ' Shop Demo ',
      'subdomain': 'shopdemo',
      'invitedEmail': 'a@b.vn',
      'status': 'PENDING',
      'invitedBy': 1,
      'expiresAt': '2030-01-01T00:00:00Z',
    });
    expect(i.shopLabel, 'Shop Demo');
    expect(i.subdomain, 'shopdemo');
    expect(i.tenantId, 1);
    expect(
      ManagerInvitation.fromJson({'id': 2, 'subdomain': 'abc'}).shopLabel,
      'abc',
    );
    expect(
      ManagerInvitation.fromJson({'id': 2, 'tenantId': 9}).shopLabel,
      '#9',
    );
  });

  test('remote: list, accept (AuthResponse → phiên có cửa hàng), decline, '
      'phiên khác tài khoản bị từ chối', () async {
    var acceptUser = 6;
    final backend = FakeBackend((o) async {
      if (o.path.endsWith('/accept')) {
        return (
          200,
          ok({
            'access_token': JwtDecoder.buildUnsigned({
              'sub': '$acceptUser',
              'role': 'MANAGER',
              'tenantId': 1,
              'exp': 4102444800,
            }),
            'refresh_token': 'r',
            'user_info': {
              'id': acceptUser,
              'email': MockAccounts.newManager,
              'role': 'MANAGER',
              'tenant_id': 1,
              'subdomain': 'shopdemo',
            },
          }),
        );
      }
      if (o.path.endsWith('/decline')) {
        return (200, ok({'id': 21, 'status': 'DECLINED'}));
      }
      return (
        200,
        ok([
          {'id': 21, 'companyName': 'Shop Demo', 'status': 'PENDING'},
        ]),
      );
    });
    final repo = MyInvitationRemoteRepository(fakeDio(backend));
    expect((await repo.list()).single.shopLabel, 'Shop Demo');
    expect(backend.requests.last.path, ApiPaths.myInvitations);

    final s = await repo.accept(21, current: _me);
    expect(backend.requests.last.method, 'POST');
    expect(
      backend.requests.last.path,
      '/api/v1/users/me/invitations/21/accept',
    );
    expect(s.tenantId, 1);
    expect(s.role, UserRole.staff);
    expect(s.subdomain, 'shopdemo');

    await repo.decline(21);
    expect(
      backend.requests.last.path,
      '/api/v1/users/me/invitations/21/decline',
    );

    acceptUser = 7;
    await expectLater(
      repo.accept(21, current: _me),
      throwsA(
        isA<Object>().having(
          (e) => '$e',
          'message',
          contains('Phiên đăng nhập đã thay đổi'),
        ),
      ),
    );
  });

  testWidgets('A-06: Manager mới đăng nhập → Lời mời của bạn; chấp nhận → '
      'vào khu Merchant với cửa hàng mới', (tester) async {
    final storage = await loginAs(
      tester,
      MockAccounts.newManager,
      tallView: true,
    );
    expect(find.byType(MyInvitationsScreen), findsOneWidget);
    expect(find.byKey(const Key('myinv_mock_banner')), findsOneWidget);
    expect(find.text('Shop Demo'), findsOneWidget);
    expect(find.text('Mã cửa hàng: shopdemo'), findsOneWidget);
    // Lời mời đã hết hạn: hiện "Đã hết hạn", không có nút.
    expect(find.byKey(const Key('myinv_accept_17')), findsNothing);
    expect(find.text('Đã hết hạn'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('myinv_accept_21')));
    expect(find.byType(MyInvitationsScreen), findsNothing);
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.text('Đã tham gia Shop Demo'), findsOneWidget);
    final token = await storage.readToken();
    expect(Session.fromToken(token!)!.tenantId, 1);
  });

  testWidgets('A-06: từ chối có hỏi lại; Hủy thì giữ nguyên', (tester) async {
    final repo = MyInvitationMockRepository();
    await loginAs(
      tester,
      MockAccounts.newManager,
      tallView: true,
      overrides: [myInvitationRepositoryProvider.overrideWithValue(repo)],
    );
    await tapVisible(tester, find.byKey(const Key('myinv_decline_21')));
    expect(find.text('Từ chối lời mời?'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('hub_confirm_cancel')));
    expect(repo.items.first.status, InvitationStatus.pending);

    await tapVisible(tester, find.byKey(const Key('myinv_decline_21')));
    await tapVisible(tester, find.byKey(const Key('hub_confirm_ok')));
    expect(repo.items.first.status, InvitationStatus.declined);
    expect(find.text('Đã từ chối lời mời'), findsOneWidget);
    expect(find.byKey(const Key('myinv_accept_21')), findsNothing);
    expect(find.byType(MyInvitationsScreen), findsOneWidget);
  });

  testWidgets('A-06 không có lời mời: email, Tải lại, Đăng xuất', (
    tester,
  ) async {
    final repo = MyInvitationMockRepository(items: []);
    await loginAs(
      tester,
      MockAccounts.newManager,
      tallView: true,
      overrides: [myInvitationRepositoryProvider.overrideWithValue(repo)],
    );
    expect(find.byKey(const Key('myinv_empty')), findsOneWidget);
    expect(find.text('Chưa có lời mời nào'), findsOneWidget);
    expect(
      find.text('Nhờ chủ cửa hàng gửi lời mời tới ${MockAccounts.newManager}.'),
      findsOneWidget,
    );
    await tapVisible(tester, find.text('Tải lại'));
    expect(find.byKey(const Key('myinv_empty')), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('myinv_logout')));
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  testWidgets('A-06 "Tôi đã nhận lời mời trên web": chưa có cửa hàng thì '
      'báo và ở lại', (tester) async {
    await loginAs(tester, MockAccounts.newManager, tallView: true);
    await tapVisible(tester, find.byKey(const Key('myinv_accepted_web')));
    expect(find.byType(MyInvitationsScreen), findsOneWidget);
    expect(
      find.text(
        'Tài khoản chưa thuộc cửa hàng nào. Nhận lời mời trên web rồi thử lại.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('A-06 "Tôi đã nhận lời mời trên web": phiên mới có cửa hàng → '
      'vào thẳng trang chủ Manager', (tester) async {
    final storage = await loginAs(
      tester,
      MockAccounts.newManager,
      tallView: true,
      overrides: [
        myInvitationRepositoryProvider.overrideWithValue(_JoinedOnWeb()),
      ],
    );
    await tapVisible(tester, find.byKey(const Key('myinv_accepted_web')));
    expect(find.byType(MyInvitationsScreen), findsNothing);
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.text('Đã vào cửa hàng.'), findsOneWidget);
    expect(Session.fromToken((await storage.readToken())!)!.tenantId, 1);
  });

  test('Remote refreshSession: gọi /auth/refresh, đọc tenant từ token mới; '
      'BE từ chối thì null', () async {
    final storage = InMemoryTokenStorage();
    await storage.writeTokens(access: 'old', refresh: 'r1');
    final fresh = mockSession(
      userId: 6,
      role: 'MANAGER',
      tenantId: 1,
      subdomain: 'shopdemo',
      email: MockAccounts.newManager,
      now: DateTime.now(),
    );
    var reject = false;
    final backend = FakeBackend((o) async {
      if (reject) return (401, apiError('Refresh token không hợp lệ'));
      return (
        200,
        ok({'access_token': fresh.accessToken, 'refresh_token': 'r2'}),
      );
    });
    final repo = MyInvitationRemoteRepository(
      fakeDio(backend),
      refresher: TokenRefresher(dio: fakeDio(backend), storage: storage),
    );
    final s = await repo.refreshSession(current: _me);
    expect(backend.calls(ApiPaths.refresh), 1);
    expect(s!.tenantId, 1);
    expect(s.refreshToken, 'r2');
    reject = true;
    expect(await repo.refreshSession(current: _me), isNull);
  });

  testWidgets('A-06 BE thật lỗi → Thử lại', (tester) async {
    final backend = FakeBackend((o) async => (500, apiError('Lỗi máy chủ')));
    await loginAs(
      tester,
      MockAccounts.newManager,
      tallView: true,
      overrides: [
        staffUseRemoteProvider.overrideWithValue(true),
        myInvitationRepositoryProvider.overrideWithValue(
          MyInvitationRemoteRepository(fakeDio(backend)),
        ),
      ],
    );
    expect(find.byKey(const Key('myinv_mock_banner')), findsNothing);
    expect(find.byKey(const Key('myinv_error')), findsOneWidget);
  });

  testWidgets('A-06 vừa 360dp, chữ 130%', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await loginAs(tester, MockAccounts.newManager);
    expect(find.byType(MyInvitationsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A-00 và A-02: link "Tạo tài khoản" Quản lý mở web', (
    tester,
  ) async {
    final opened = <Uri>[];
    await pumpSmartOmniApp(
      tester,
      overrides: [
        urlOpenerProvider.overrideWithValue((url) async {
          opened.add(url);
          return true;
        }),
      ],
    );
    await tapVisible(tester, find.byKey(const Key('welcome_manager_signup')));
    await tapVisible(tester, find.byKey(const Key('welcome_login_bottom')));
    await tapVisible(tester, find.byKey(const Key('login_manager_signup')));
    expect(opened, [webManagerRegisterUrl, webManagerRegisterUrl]);
    expect(
      webManagerRegisterUrl.toString(),
      'https://smartomni.ap.vn/auth/register/manager',
    );
  });
}

/// Đã nhận lời mời trên web: refresh trả phiên mang cửa hàng 1.
class _JoinedOnWeb extends MyInvitationMockRepository {
  _JoinedOnWeb() : super(items: []);

  @override
  Future<Session?> refreshSession({required Session current}) async =>
      mockSession(
        userId: current.userId,
        role: 'MANAGER',
        tenantId: 1,
        subdomain: 'shopdemo',
        email: current.email!,
        now: DateTime.now(),
      );
}

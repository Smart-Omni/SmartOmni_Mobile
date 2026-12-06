import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/staff/data/invitation_repositories.dart';
import 'package:smartomni_mobile/features/staff/data/staff_mock_repository.dart';
import 'package:smartomni_mobile/features/staff/domain/invitation.dart';
import 'package:smartomni_mobile/features/staff/presentation/staff_providers.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

final _now = DateTime(2026, 12, 6, 10);

ManagerInvitation _inv(
  int id,
  InvitationStatus s, {
  DateTime? expires,
  DateTime? created,
}) => ManagerInvitation(
  id: id,
  email: 'u$id@x.vn',
  status: s,
  expiresAt: expires,
  createdAt: created,
);

Future<InvitationMockRepository> _open(
  WidgetTester tester, {
  bool tallView = true,
}) async {
  final repo = InvitationMockRepository(clock: () => _now);
  await loginAs(
    tester,
    'admin@demo.vn',
    tallView: tallView,
    overrides: [
      clockProvider.overrideWithValue(() => _now),
      staffRepositoryProvider.overrideWithValue(StaffMockRepository()),
      invitationRepositoryProvider.overrideWithValue(repo),
    ],
  );
  await tester.tap(find.byKey(const Key('nav_more')));
  await tester.pumpAndSettle();
  await tapVisible(tester, find.byKey(const Key('menu_staff')));
  await tester.tap(find.text('Lời mời'));
  await tester.pumpAndSettle();
  return repo;
}

String _tag(WidgetTester tester, int id) => tester
    .widget<SoStatusTag>(
      find.descendant(
        of: find.byKey(Key('invite_$id')),
        matching: find.byType(SoStatusTag),
      ),
    )
    .label;

void main() {
  setUp(() => MockDelay.enabled = false);

  group('InvitationRules', () {
    test('PENDING quá hạn = Đã hết hạn, không thu hồi được', () {
      final live = _inv(
        1,
        InvitationStatus.pending,
        expires: _now.add(const Duration(hours: 1)),
      );
      final old = _inv(
        2,
        InvitationStatus.pending,
        expires: _now.subtract(const Duration(minutes: 1)),
      );
      final noExpiry = _inv(3, InvitationStatus.pending);
      expect(InvitationRules.canRevoke(live, _now), isTrue);
      expect(InvitationRules.canRevoke(noExpiry, _now), isTrue);
      expect(InvitationRules.shown(old, _now), InvitationStatus.expired);
      expect(InvitationRules.canRevoke(old, _now), isFalse);
      expect(
        InvitationRules.canRevoke(_inv(4, InvitationStatus.accepted), _now),
        isFalse,
      );
    });

    test('mã trạng thái: REVOKED = CANCELLED, mã lạ = unknown', () {
      expect(InvitationStatus.fromCode('REVOKED'), InvitationStatus.cancelled);
      expect(InvitationStatus.fromCode('declined'), InvitationStatus.declined);
      expect(InvitationStatus.fromCode('X'), InvitationStatus.unknown);
    });

    test('sorted: còn chờ trước, rồi mới tạo trước', () {
      final list = InvitationRules.sorted([
        _inv(1, InvitationStatus.accepted, created: DateTime(2026, 12, 5)),
        _inv(2, InvitationStatus.pending, created: DateTime(2026, 12, 1)),
        _inv(3, InvitationStatus.cancelled, created: DateTime(2026, 12, 4)),
      ], _now);
      expect(list.map((i) => i.id), [2, 1, 3]);
    });
  });

  test('remote: GET, POST {email chữ thường, role MANAGER}, DELETE', () async {
    final backend = FakeBackend((o) async {
      if (o.method == 'GET') {
        return (
          200,
          ok([
            {
              'id': 5,
              'invitedEmail': 'a@b.vn',
              'status': 'PENDING',
              'expiresAt': '2026-12-13T03:00:00Z',
            },
          ]),
        );
      }
      if (o.method == 'POST') {
        return (
          201,
          ok({'id': 6, 'invitedEmail': 'm@b.vn', 'status': 'PENDING'}),
        );
      }
      return (200, ok(null));
    });
    final repo = InvitationRemoteRepository(fakeDio(backend));
    final list = await repo.list();
    expect(backend.requests.last.path, ApiPaths.invitations);
    expect(list.single.email, 'a@b.vn');
    expect(list.single.expiresAt, DateTime.utc(2026, 12, 13, 3).toLocal());

    await repo.send('  M@B.vn ');
    expect(backend.requests.last.data, {'email': 'm@b.vn', 'role': 'MANAGER'});
    await repo.revoke(5);
    expect(backend.requests.last.method, 'DELETE');
    expect(backend.requests.last.path, '/api/v1/users/invitations/5');
  });

  test('remote: lỗi BE giữ message', () async {
    final backend = FakeBackend(
      (o) async =>
          (409, apiError('Đã tồn tại lời mời đang chờ xử lý cho email này')),
    );
    await expectLater(
      InvitationRemoteRepository(fakeDio(backend)).send('a@b.vn'),
      throwsA(predicate((e) => e.toString().contains('Đã tồn tại lời mời'))),
    );
  });

  testWidgets('T-20 Lời mời: trạng thái, gửi, lỗi BE, thu hồi', (tester) async {
    final repo = await _open(tester);
    expect(find.text('Lời mời đã gửi · 3'), findsOneWidget);
    expect(_tag(tester, 3), 'Chờ phản hồi');
    expect(_tag(tester, 2), 'Đã hết hạn');
    expect(_tag(tester, 1), 'Đã tham gia');

    await tester.enterText(find.byKey(const Key('invite_email')), 'abc');
    await tapVisible(tester, find.byKey(const Key('invite_send')));
    expect(find.text('Email không hợp lệ'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('invite_email')),
      'staff@demo.vn',
    );
    await tapVisible(tester, find.byKey(const Key('invite_send')));
    expect(find.byKey(const Key('invite_error')), findsOneWidget);
    expect(find.text('Người dùng đã thuộc một cửa hàng khác'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('invite_email')),
      ' Moi@Gmail.com ',
    );
    await tapVisible(tester, find.byKey(const Key('invite_send')));
    expect(find.text('Đã gửi lời mời.'), findsOneWidget);
    expect(repo.items.last.email, 'moi@gmail.com');
    expect(find.text('Lời mời đã gửi · 4'), findsOneWidget);

    // Lời mời hết hạn / đã tham gia không bấm được.
    await tapVisible(tester, find.byKey(const Key('invite_2')));
    expect(find.byType(SoBottomSheet), findsNothing);

    await tapVisible(tester, find.byKey(const Key('invite_3')));
    expect(find.text('Thu hồi lời mời?'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('invite_revoke_confirm')));
    expect(
      find.text('Đã thu hồi lời mời của minh.tran@gmail.com'),
      findsOneWidget,
    );
    expect(_tag(tester, 3), 'Đã thu hồi');
  });

  testWidgets('T-20 Lời mời vừa 360dp, chữ 130%', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, tallView: false);
    expect(tester.takeException(), isNull);
  });
}

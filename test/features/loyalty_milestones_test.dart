import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/loyalty/data/loyalty_mock_repository.dart';
import 'package:smartomni_mobile/features/loyalty/data/loyalty_remote_repository.dart';
import 'package:smartomni_mobile/features/loyalty/domain/loyalty_repository.dart';
import 'package:smartomni_mobile/features/loyalty/presentation/loyalty_providers.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

Map<String, Object?> _milestone(
  int id, {
  String name = 'Gold',
  int points = 500,
  Object? percent = 10,
  bool reached = true,
  int available = 5,
  Map<String, Object?>? reward,
}) => {
  'campaignId': id,
  'name': name,
  'requiredPoints': points,
  'discountPercent': percent,
  'reached': reached,
  'availableQuantity': available,
  'reward': reward,
};

Map<String, Object?> _reward(String status, {String? code, String? reason}) => {
  'requestId': 70,
  'status': status,
  'code': code,
  'failureReason': reason,
};

/// `LoyaltyProfileDto` của BE `ae83b09` (chỉ có Shopee có mốc).
Map<String, Object?> _profile({
  int points = 620,
  List<Map<String, Object?>>? milestones,
  bool withPlatforms = true,
}) => {
  'customerId': 42,
  'tenantId': 3,
  'totalPoints': points,
  'tier': 'Gold',
  'nextTier': 'Platinum',
  'nextTierThreshold': 1000,
  'pointsToNextTier': 380,
  if (withPlatforms)
    'platforms': [
      {
        'platform': 'shopee',
        'connectionId': 1,
        'shopName': 'Shop Demo Official',
        'currentTier': 'Gold',
        'nextTier': 'Platinum',
        'nextTierThreshold': 1000,
        'pointsToNextTier': 380,
        'milestones':
            milestones ??
            [
              _milestone(12, name: 'Platinum', points: 1000, reached: false),
              _milestone(11),
            ],
      },
      // Sàn lạ: bỏ.
      {'platform': 'lazada', 'milestones': []},
    ],
};

void main() {
  setUp(() => MockDelay.enabled = false);

  group('LoyaltyJson.summary: platforms[]', () {
    test('đọc mốc theo sàn, sắp theo điểm, bỏ sàn lạ', () {
      final s = LoyaltyJson.summary(_profile());
      expect(s.platforms, hasLength(1));
      final p = s.progressFor(Platform.shopee)!;
      expect(p.connectionId, 1);
      expect(p.shopName, 'Shop Demo Official');
      expect(p.currentTier, 'Gold');
      expect(p.nextTier, 'Platinum');
      expect(p.nextTierThreshold, 1000);
      expect(p.pointsToNextTier, 380);
      expect([for (final m in p.milestones) m.campaignId], [11, 12]);
      expect(p.maxPoints, 1000);
      expect(p.fillFor(620), closeTo(0.62, 1e-9));
      expect(p.fillFor(5000), 1);
      expect(s.progressFor(Platform.tiktokShop), isNull);
    });

    test('mốc: % BigDecimal, reward, thiếu campaignId thì bỏ', () {
      final s = LoyaltyJson.summary(
        _profile(
          milestones: [
            _milestone(
              11,
              percent: '12.50',
              reward: _reward('ISSUED', code: ' SOGOLD10A '),
            ),
            {'name': 'Không id', 'requiredPoints': 1},
          ],
        ),
      );
      final m = s.progressFor(Platform.shopee)!.milestones.single;
      expect(m.discountPercent, 12.5);
      expect(m.reward!.status, VoucherIssueStatus.issued);
      expect(m.reward!.code, 'SOGOLD10A');
      expect(m.action, MilestoneAction.issued);
    });

    test('BE cũ không có platforms -> rỗng, mọi sàn "chưa đặt mốc"', () {
      final s = LoyaltyJson.summary(_profile(withPlatforms: false));
      expect(s.totalPoints, 620);
      expect(s.platforms, isEmpty);
      expect(s.progressFor(Platform.shopee), isNull);
      expect(s.progressFor(Platform.tiktokShop), isNull);
    });

    test('sàn có trong platforms nhưng milestones rỗng: coi như chưa đặt', () {
      final s = LoyaltyJson.summary(_profile(milestones: []));
      expect(s.platforms, hasLength(1));
      expect(s.progressFor(Platform.shopee), isNull);
    });
  });

  test('MilestoneAction theo điểm, số còn lại và reward', () {
    LoyaltyMilestone m({
      bool reached = true,
      int available = 5,
      VoucherIssueStatus? status,
    }) => LoyaltyMilestone(
      campaignId: 1,
      name: 'Gold',
      requiredPoints: 500,
      discountPercent: 10,
      reached: reached,
      availableQuantity: available,
      reward: status == null ? null : MilestoneReward(status: status),
    );
    expect(m(reached: false).action, MilestoneAction.locked);
    expect(m().action, MilestoneAction.claimable);
    expect(m(available: 0).action, MilestoneAction.soldOut);
    expect(
      m(status: VoucherIssueStatus.pending).action,
      MilestoneAction.pending,
    );
    expect(
      m(status: VoucherIssueStatus.unknown).action,
      MilestoneAction.pending,
    );
    expect(m(status: VoucherIssueStatus.issued).action, MilestoneAction.issued);
    // Đã nhận rồi thì vẫn hiện mã dù mốc đã hết voucher.
    expect(
      m(available: 0, status: VoucherIssueStatus.issued).action,
      MilestoneAction.issued,
    );
    expect(m(status: VoucherIssueStatus.failed).action, MilestoneAction.failed);
    expect(
      m(available: 0, status: VoucherIssueStatus.failed).action,
      MilestoneAction.soldOut,
    );
  });

  test('LoyaltyJson.voucher đọc LoyaltyRewardRequestDto', () {
    final v = LoyaltyJson.voucher({
      'id': 9,
      'campaignId': 11,
      'campaignName': ' Tri ân 11/11 ',
      'discountPercent': '15.00',
      'status': 'ISSUED',
      'code': 'SOTRIAN15',
      'failureReason': null,
      'issuedAt': '2026-11-10T02:05:00Z',
    });
    expect(v.id, 9);
    expect(v.campaignId, 11);
    expect(v.campaignName, 'Tri ân 11/11');
    expect(v.discountPercent, 15);
    expect(v.status, VoucherIssueStatus.issued);
    expect(v.code, 'SOTRIAN15');
    expect(v.issuedAt, isNotNull);
    final bare = LoyaltyJson.voucher(const {'code': '  '});
    expect(bare.code, isNull);
    expect(bare.status, VoucherIssueStatus.unknown);
    expect(LoyaltyJson.vouchers([42, null, <String, dynamic>{}]), hasLength(1));
  });

  test('getVouchers gọi GET /loyalty/me/vouchers', () async {
    final backend = FakeBackend((o) async => (200, ok(const [])));
    await LoyaltyRemoteRepository(fakeDio(backend)).getVouchers(9);
    expect(backend.requests.single.path, ApiPaths.loyaltyMyVouchers);
    expect(backend.requests.single.method, 'GET');
  });

  test('idempotencyKey là UUID v4 mới mỗi lần', () {
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    final a = newIdempotencyKey();
    expect(a, matches(uuid));
    expect(newIdempotencyKey(), isNot(a));
  });

  group('requestReward (POST /loyalty/me/reward-requests)', () {
    Future<Object?> request(int status, Object? body) async {
      final backend = FakeBackend((o) async => (status, body));
      try {
        await LoyaltyRemoteRepository(
          fakeDio(backend),
        ).requestReward(tenantId: 9, campaignId: 11);
        final req = backend.requests.single;
        expect(req.method, 'POST');
        expect(req.path, ApiPaths.loyaltyRewardRequests);
        final data = req.data as Map;
        expect(data['campaignId'], 11);
        expect(data['idempotencyKey'], isA<String>());
        expect(data.keys.toSet(), {'campaignId', 'idempotencyKey'});
        return null;
      } on Object catch (e) {
        return e;
      }
    }

    test('202 pending: thành công', () async {
      expect(
        await request(202, ok({'id': 70, 'status': 'pending', 'code': null})),
        isNull,
      );
    });

    test('mã lỗi BE -> RewardFailure', () async {
      for (final (code, kind) in [
        ('CAMPAIGN_QUOTA_EXHAUSTED', RewardFailureKind.soldOut),
        ('REWARD_ALREADY_REQUESTED', RewardFailureKind.alreadyRequested),
        ('REWARD_RESERVATION_CONFLICT', RewardFailureKind.alreadyRequested),
        ('INSUFFICIENT_LOYALTY_POINTS', RewardFailureKind.notEnoughPoints),
        ('CAMPAIGN_INACTIVE', RewardFailureKind.inactive),
        ('CAMPAIGN_NOT_FOUND', RewardFailureKind.inactive),
        ('CONNECTION_NOT_CONNECTED', RewardFailureKind.disconnected),
      ]) {
        final e = await request(409, {
          'success': false,
          'message': 'x',
          'code': code,
        });
        expect(e, isA<RewardFailure>(), reason: code);
        expect((e! as RewardFailure).kind, kind, reason: code);
      }
    });

    test('mã khác -> ApiException', () async {
      final e = await request(500, apiError('boom'));
      expect(e, isA<ApiException>());
    });
  });

  test('Mock: nhận voucher -> lần đọc đầu pending, lần sau có mã; nhận lại '
      'báo đã nhận; mốc hết voucher báo hết', () async {
    final repo = LoyaltyMockRepository();
    await repo.requestReward(tenantId: 1, campaignId: 101);
    Future<LoyaltyMilestone> gold() async => (await repo.getSummary(
      1,
    )).progressFor(Platform.shopee)!.milestones.first;
    expect((await gold()).action, MilestoneAction.pending);
    final issued = await gold();
    expect(issued.action, MilestoneAction.issued);
    expect(issued.reward!.code, 'SO101X7');
    // Nhận voucher không trừ điểm.
    expect((await repo.getSummary(1)).totalPoints, 620);
    expect(
      [for (final v in await repo.getVouchers(1)) v.code],
      ['SO101X7', 'SOTRIAN15'],
    );
    expect(await repo.getVouchers(2), isEmpty);

    await expectLater(
      repo.requestReward(tenantId: 1, campaignId: 101),
      throwsA(
        isA<RewardFailure>().having(
          (e) => e.kind,
          'kind',
          RewardFailureKind.alreadyRequested,
        ),
      ),
    );
    await expectLater(
      repo.requestReward(tenantId: 1, campaignId: 201),
      throwsA(
        isA<RewardFailure>().having(
          (e) => e.kind,
          'kind',
          RewardFailureKind.soldOut,
        ),
      ),
    );
    await expectLater(
      repo.requestReward(tenantId: 1, campaignId: 102),
      throwsA(
        isA<RewardFailure>().having(
          (e) => e.kind,
          'kind',
          RewardFailureKind.notEnoughPoints,
        ),
      ),
    );
  });

  group('C-20 BE thật: nhận voucher', () {
    /// BE giả: [rewardAfterPost] là chuỗi `reward` các lần đọc /me sau khi
    /// POST; [postError] là mã lỗi POST trả (nếu có).
    FakeBackend backend({
      Map<String, Object?>? initialReward,
      List<Map<String, Object?>?> rewardAfterPost = const [],
      String? postError,
      int available = 5,
      List<Object?> Function()? vouchers,
    }) {
      var posted = 0;
      var reads = 0;
      return FakeBackend((o) async {
        switch ((o.method, o.path)) {
          case ('POST', ApiPaths.loyaltyRewardRequests):
            if (postError != null) {
              return (
                409,
                {'success': false, 'message': 'x', 'code': postError},
              );
            }
            posted++;
            reads = 0;
            return (202, ok({'id': 70, 'status': 'pending'}));
          case ('GET', ApiPaths.loyaltyMe):
            Map<String, Object?>? reward = initialReward;
            if (posted > 0 && rewardAfterPost.isNotEmpty) {
              reward =
                  rewardAfterPost[reads.clamp(0, rewardAfterPost.length - 1)];
              reads++;
            }
            return (
              200,
              ok(
                _profile(
                  milestones: [
                    _milestone(11, reward: reward, available: available),
                  ],
                ),
              ),
            );
          case ('GET', ApiPaths.loyaltyMyClaims):
            return (200, ok(const []));
          case ('GET', ApiPaths.loyaltyMyVouchers):
            return (200, ok(vouchers?.call() ?? const []));
        }
        return (404, apiError('Not found'));
      });
    }

    Future<void> open(WidgetTester tester, FakeBackend be) async {
      await loginAs(
        tester,
        'customer@demo.vn',
        tallView: true,
        overrides: [
          loyaltyUseRemoteProvider.overrideWithValue(true),
          loyaltyRepositoryProvider.overrideWithValue(
            LoyaltyRemoteRepository(fakeDio(be)),
          ),
          rewardPollIntervalProvider.overrideWithValue(Duration.zero),
        ],
      );
      await tester.tap(find.text('Điểm & hạng'));
      await tester.pumpAndSettle();
    }

    int posts(FakeBackend be) => be.requests
        .where(
          (r) => r.method == 'POST' && r.path == ApiPaths.loyaltyRewardRequests,
        )
        .length;

    testWidgets('thành công: đang tạo -> hiện mã + Sao chép', (tester) async {
      final be = backend(
        rewardAfterPost: [
          _reward('pending'),
          _reward('pending'),
          _reward('issued', code: 'SOGOLD10A'),
        ],
      );
      await open(tester, be);
      expect(find.byKey(const Key('claim_reward_11')), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('claim_reward_11')));
      expect(posts(be), 1);
      expect(find.byKey(const Key('copy_SOGOLD10A')), findsOneWidget);
      expect(find.byKey(const Key('claim_reward_11')), findsNothing);
      // Đọc lại /me cho tới khi hết "đang tạo".
      expect(
        be.requests.where((r) => r.path == ApiPaths.loyaltyMe).length,
        greaterThanOrEqualTo(4),
      );
    });

    testWidgets('hết 10 lần đọc lại vẫn đang tạo: dừng đọc, mời quay lại sau, '
        '"Tải lại" không báo lỗi', (tester) async {
      Map<String, Object?>? afterReload;
      final reads = <Map<String, Object?>?>[_reward('pending')];
      final be = backend(rewardAfterPost: reads);
      await open(tester, be);
      await tapVisible(tester, find.byKey(const Key('claim_reward_11')));

      expect(find.byKey(const Key('milestone_pending_11')), findsOneWidget);
      expect(
        find.text('Đang tạo mã, vui lòng quay lại sau ít phút.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('reload_reward_11')), findsOneWidget);
      int meReads() =>
          be.requests.where((r) => r.path == ApiPaths.loyaltyMe).length;
      // 1 lần mở màn + đúng 10 lần đọc lại, rồi dừng.
      expect(meReads(), 1 + rewardPollAttempts);
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(meReads(), 1 + rewardPollAttempts);
      // Không có toast lỗi.
      expect(
        find.text('Chưa nhận được voucher. Thử lại sau ít phút.'),
        findsNothing,
      );
      expect(find.byType(SoToast), findsNothing);

      // "Tải lại" lúc vẫn đang tạo: giữ lời nhắn, chỉ đọc 1 lần.
      await tapVisible(tester, find.byKey(const Key('reload_reward_11')));
      expect(meReads(), 2 + rewardPollAttempts);
      expect(find.byKey(const Key('reload_reward_11')), findsOneWidget);

      // Sàn tạo xong: "Tải lại" hiện mã, lời nhắn biến mất.
      afterReload = _reward('issued', code: 'SOGOLD10C');
      reads
        ..clear()
        ..add(afterReload);
      await tapVisible(tester, find.byKey(const Key('reload_reward_11')));
      expect(find.byKey(const Key('copy_SOGOLD10C')), findsOneWidget);
      expect(find.byKey(const Key('milestone_wait_11')), findsNothing);
      expect(find.byKey(const Key('reload_reward_11')), findsNothing);
    });

    testWidgets('thất bại: hiện lý do + "Thử lại", bấm thì gửi yêu cầu mới', (
      tester,
    ) async {
      final be = backend(
        initialReward: _reward('failed', reason: 'Shopee voucher API timeout'),
        rewardAfterPost: [_reward('issued', code: 'SOGOLD10B')],
      );
      await open(tester, be);
      expect(find.text('Chưa tạo được mã'), findsOneWidget);
      expect(find.text('Shopee voucher API timeout'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('retry_reward_11')));
      expect(posts(be), 1);
      expect(find.byKey(const Key('copy_SOGOLD10B')), findsOneWidget);
    });

    Map<String, Object?> dto(
      int id, {
      String status = 'issued',
      String? code,
      String? name = 'Gold',
      Object? percent = 10,
    }) => {
      'id': id,
      'tenantId': 3,
      'campaignId': 100 + id,
      'campaignName': name,
      'discountPercent': percent,
      'customerId': 42,
      'requestKey': 'k$id',
      'status': status,
      'code': code,
      'externalVoucherId': null,
      'failureReason': null,
      'requestedAt': '2026-11-10T02:00:00Z',
      'issuedAt': code == null ? null : '2026-11-10T02:05:00Z',
      'updatedAt': '2026-11-10T02:05:00Z',
    };

    testWidgets('"Voucher đã nhận": giữ mã của mốc đã đóng; mã mono + Sao '
        'chép, tên, % giảm, trạng thái; hơn 3 mã thì thu gọn', (tester) async {
      await open(
        tester,
        backend(
          vouchers: () => [
            dto(1, code: 'SOTRIAN15', name: 'Tri ân 11/11', percent: 15),
            dto(2, code: 'SOGOLD10A'),
            dto(3, status: 'pending'),
            dto(4, status: 'failed', name: 'Platinum', percent: 20),
            dto(5, code: 'SODIA30', name: 'Diamond', percent: '30.00'),
          ],
        ),
      );
      final group = find.byKey(const Key('received_vouchers'));
      expect(group, findsOneWidget);
      // Nằm dưới phần mốc.
      expect(
        tester.getRect(group).top,
        greaterThan(tester.getRect(find.byKey(const Key('milestone_11'))).top),
      );
      final closed = find.byKey(const Key('received_1'));
      for (final text in ['Tri ân 11/11', 'Giảm 15%', 'Đã nhận', 'SOTRIAN15']) {
        expect(
          find.descendant(of: closed, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(find.byKey(const Key('voucher_copy_SOTRIAN15')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('received_3')),
          matching: find.text('Đang tạo mã'),
        ),
        findsOneWidget,
      );
      // 5 voucher: mặc định 3 dòng.
      expect(find.byKey(const Key('received_4')), findsNothing);
      expect(find.text('Xem tất cả (5)'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('vouchers_toggle')));
      expect(find.byKey(const Key('received_5')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('received_4')),
          matching: find.text('Chưa tạo được mã'),
        ),
        findsOneWidget,
      );
      await tapVisible(tester, find.byKey(const Key('vouchers_toggle')));
      expect(find.byKey(const Key('received_5')), findsNothing);
    });

    testWidgets('"Voucher đã nhận" từ 3 mã trở xuống: không thu gọn', (
      tester,
    ) async {
      await open(
        tester,
        backend(
          vouchers: () => [dto(1, code: 'A1'), dto(2, code: 'A2')],
        ),
      );
      expect(find.byKey(const Key('received_2')), findsOneWidget);
      expect(find.byKey(const Key('vouchers_toggle')), findsNothing);
    });

    testWidgets('"Voucher đã nhận": chưa có mã nào thì ẩn cả nhóm', (
      tester,
    ) async {
      await open(tester, backend(vouchers: () => [dto(3, status: 'pending')]));
      expect(find.byKey(const Key('received_vouchers')), findsNothing);
      expect(find.text('Voucher đã nhận'), findsNothing);
    });

    testWidgets('"Voucher đã nhận": danh sách rỗng thì ẩn cả nhóm', (
      tester,
    ) async {
      await open(tester, backend());
      expect(find.byKey(const Key('received_vouchers')), findsNothing);
    });

    testWidgets('hết voucher: availableQuantity = 0 -> "Đã hết voucher", '
        'không có nút', (tester) async {
      await open(tester, backend(available: 0));
      expect(find.byKey(const Key('milestone_soldout_11')), findsOneWidget);
      expect(find.byKey(const Key('claim_reward_11')), findsNothing);
    });

    testWidgets('POST báo hết voucher: toast tiếng Việt, đọc lại', (
      tester,
    ) async {
      final be = backend(postError: 'CAMPAIGN_QUOTA_EXHAUSTED');
      await open(tester, be);
      final before = be.requests.where((r) => r.path == ApiPaths.loyaltyMe);
      final reads = before.length;
      await tapVisible(tester, find.byKey(const Key('claim_reward_11')));
      expect(find.text('Mốc này đã hết voucher.'), findsOneWidget);
      expect(
        be.requests.where((r) => r.path == ApiPaths.loyaltyMe).length,
        reads + 1,
      );
    });
  });
}

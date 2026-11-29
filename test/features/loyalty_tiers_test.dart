import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/loyalty_tiers/data/loyalty_tier_repositories.dart';
import 'package:smartomni_mobile/features/loyalty_tiers/domain/loyalty_tiers.dart';
import 'package:smartomni_mobile/features/loyalty_tiers/presentation/loyalty_tiers_screen.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

TierDraft _d(
  String name,
  String points,
  String percent, {
  String? batch,
  int? id,
}) => TierDraft(
  campaignId: id,
  name: name,
  points: points,
  percent: percent,
  batchTitle: batch,
);

Set<TierIssueKind> _kinds(TierValidation v, int row) => {
  for (final i in v.rows[row] ?? const <TierIssue>[]) i.kind,
};

const _tiktokSetup = TierSetup(
  connectionId: 2,
  platform: Platform.tiktokShop,
  shopName: 'Shop TT',
  tiers: [
    TierConfig(
      campaignId: 77,
      name: 'gold',
      requiredPoints: 400,
      discountPercent: 5,
      tiktokBatchTitle: 'Gold',
    ),
  ],
);

void main() {
  setUp(() => MockDelay.enabled = false);

  group('validateTiers (quy tắc LoyaltyTierService.validate)', () {
    test('3 mốc gợi ý hợp lệ, sắp theo điểm', () {
      final v = validateTiers([
        _d('Diamond', '1500', '30'),
        _d(' Gold ', '500', '10'),
        _d('Platinum', '1.000', '20'),
      ], Platform.shopee);
      expect(v.ok, isTrue);
      expect(
        [for (final t in v.tiers) t.name],
        ['Gold', 'Platinum', 'Diamond'],
      );
      expect(v.tiers[1].requiredPoints, 1000);
    });

    test('số mốc 1–10', () {
      expect(validateTiers(const [], Platform.shopee).countInvalid, isTrue);
      final eleven = [
        for (var i = 1; i <= 11; i++) _d('M$i', '${i * 100}', '5'),
      ];
      expect(validateTiers(eleven, Platform.shopee).countInvalid, isTrue);
      expect(
        validateTiers(eleven.take(10).toList(), Platform.shopee).ok,
        isTrue,
      );
    });

    test('tên rỗng / quá 60 ký tự / trùng (không phân biệt hoa thường)', () {
      final v = validateTiers([
        _d('', '100', '5'),
        _d('x' * 61, '200', '5'),
        _d('Gold', '300', '5'),
        _d('GOLD ', '400', '5'),
      ], Platform.shopee);
      expect(_kinds(v, 0), {TierIssueKind.name});
      expect(_kinds(v, 1), {TierIssueKind.name});
      expect(_kinds(v, 2), isEmpty);
      expect(_kinds(v, 3), {TierIssueKind.nameDuplicate});
      expect(v.tiers, isEmpty);
    });

    test('điểm > 0, số nguyên, không trùng', () {
      final v = validateTiers([
        _d('A', '0', '5'),
        _d('B', 'abc', '5'),
        _d('C', '500', '5'),
        _d('D', '500', '5'),
      ], Platform.shopee);
      expect(_kinds(v, 0), {TierIssueKind.points});
      expect(_kinds(v, 1), {TierIssueKind.points});
      expect(_kinds(v, 3), {TierIssueKind.pointsDuplicate});
    });

    test('% trong (0, 100] và là số nguyên (cả Shopee lẫn TikTok, BE '
        '2fdc516)', () {
      for (final platform in Platform.values) {
        final v = validateTiers([
          _d('A', '100', '0', batch: 'a'),
          _d('B', '200', '100', batch: 'b'),
          _d('C', '300', '100,5', batch: 'c'),
          _d('D', '400', '12,5', batch: 'd'),
          _d('E', '500', '', batch: 'e'),
        ], platform);
        expect(_kinds(v, 0), {TierIssueKind.percent}, reason: '$platform');
        expect(_kinds(v, 1), isEmpty, reason: '$platform');
        expect(_kinds(v, 2), {TierIssueKind.percent}, reason: '$platform');
        expect(_kinds(v, 3), {TierIssueKind.percentWhole}, reason: '$platform');
        expect(_kinds(v, 4), {TierIssueKind.percent}, reason: '$platform');
      }
    });

    test('TikTok: mỗi mốc một lô mã, không dùng chung', () {
      final v = validateTiers([
        _d('Gold', '500', '10'),
        _d('Platinum', '1000', '20', batch: 'Lô A'),
        _d('Diamond', '1500', '30', batch: 'lô a'),
      ], Platform.tiktokShop);
      expect(_kinds(v, 0), {TierIssueKind.batch});
      expect(_kinds(v, 1), isEmpty);
      expect(_kinds(v, 2), {TierIssueKind.batchDuplicate});
      // Shopee không cần lô mã.
      expect(
        validateTiers([_d('Gold', '500', '10')], Platform.shopee).ok,
        isTrue,
      );
    });

    test(
      'TikTok + danh sách lô: % của lô phải khớp, mốc mới cần lô còn mã',
      () {
        const batches = LoyaltyTierMockRepository.batches;
        final v = validateTiers(
          [
            _d('Gold', '500', '15', batch: 'Gold'), // lô giảm 10%
            _d('Platinum', '1000', '20', batch: 'Platinum'),
            _d('Diamond', '1500', '30', batch: 'Diamond'), // lô hết mã
            _d('VIP', '2000', '40', batch: 'Không có'),
            _d('Ship', '2500', '5', batch: 'Freeship 30K'), // giảm tiền
          ],
          Platform.tiktokShop,
          batches: batches,
        );
        expect(_kinds(v, 0), {TierIssueKind.batchPercent});
        expect(v.issue(0, {TierIssueKind.batchPercent})!.batchPercent, 10);
        expect(_kinds(v, 1), isEmpty);
        expect(_kinds(v, 2), {TierIssueKind.batchEmpty});
        expect(_kinds(v, 3), {TierIssueKind.batch});
        expect(_kinds(v, 4), {TierIssueKind.batchPercent});

        // Mốc đã có (có campaignId) vẫn lưu được dù lô hết mã.
        final kept = validateTiers(
          [_d('Diamond', '1500', '30', batch: 'Diamond', id: 9)],
          Platform.tiktokShop,
          batches: batches,
        );
        expect(kept.ok, isTrue);
        expect(kept.tiers.single.tiktokBatchTitle, 'Diamond');
      },
    );
  });

  group('Dùng gợi ý', () {
    test('Gold 500 / 10%, Platinum 1000 / 20%, Diamond 1500 / 30%', () {
      final drafts = applySuggestion(
        const TierSetup(connectionId: 1, platform: Platform.shopee),
      );
      expect(
        [for (final d in drafts) (d.name, d.points, d.percent, d.batchTitle)],
        [
          ('Gold', '500', '10', null),
          ('Platinum', '1000', '20', null),
          ('Diamond', '1500', '30', null),
        ],
      );
      expect(validateTiers(drafts, Platform.shopee).ok, isTrue);
    });

    test(
      'giữ campaignId của mốc cùng tên; TikTok tự chọn lô cùng tên và %',
      () {
        final drafts = applySuggestion(
          _tiktokSetup,
          batches: LoyaltyTierMockRepository.batches,
        );
        expect(drafts.first.campaignId, 77);
        expect(drafts[1].campaignId, isNull);
        expect(
          [for (final d in drafts) d.batchTitle],
          ['Gold', 'Platinum', 'Diamond'],
        );
      },
    );

    test('dùng suggested của BE nếu có', () {
      final drafts = applySuggestion(
        const TierSetup(
          connectionId: 1,
          platform: Platform.shopee,
          suggested: [
            TierConfig(name: 'Bạc', requiredPoints: 300, discountPercent: 5),
          ],
        ),
      );
      expect(drafts.single.name, 'Bạc');
    });
  });

  group('LoyaltyTierRemoteRepository', () {
    test('GET /loyalty/tiers đọc LoyaltyTierSetupDto', () async {
      final backend = FakeBackend(
        (o) async => (
          200,
          ok([
            {
              'connectionId': 2,
              'platform': 'tiktok_shop',
              'shopName': 'Shop TT',
              'provisioningMode': 'import',
              'tiers': [
                {
                  'campaignId': 12,
                  'name': 'Platinum',
                  'requiredPoints': 1000,
                  'discountPercent': 20.00,
                  'tiktokBatchTitle': 'Platinum',
                  'quantity': 30,
                  'availableQuantity': 18,
                  'endsAt': '2027-01-01T00:00:00Z',
                },
                {
                  'campaignId': 11,
                  'name': 'Gold',
                  'requiredPoints': 500,
                  'discountPercent': 10,
                },
              ],
              'suggested': [
                {'name': 'Gold', 'requiredPoints': 500, 'discountPercent': 10},
              ],
            },
            {'connectionId': 3, 'platform': 'lazada'},
          ]),
        ),
      );
      final setups = await LoyaltyTierRemoteRepository(
        fakeDio(backend),
      ).getSetups();
      expect(backend.requests.single.path, ApiPaths.loyaltyTiers);
      final s = setups.single;
      expect(s.platform, Platform.tiktokShop);
      expect(s.provisioningMode, 'import');
      expect([for (final t in s.tiers) t.name], ['Gold', 'Platinum']);
      expect(s.tiers[1].tiktokBatchTitle, 'Platinum');
      expect(s.tiers[1].availableQuantity, 18);
      expect(s.suggested.single.requiredPoints, 500);
    });

    test('PUT /loyalty/tiers gửi connectionId + tiers (TikTok có '
        'tiktokBatchTitle, % số nguyên)', () async {
      final backend = FakeBackend((o) async => (200, ok(null)));
      final repo = LoyaltyTierRemoteRepository(fakeDio(backend));
      await repo.save(_tiktokSetup, const [
        TierConfig(
          campaignId: 77,
          name: 'Gold',
          requiredPoints: 500,
          discountPercent: 10,
          tiktokBatchTitle: 'Gold',
        ),
        TierConfig(
          name: 'Platinum',
          requiredPoints: 1000,
          discountPercent: 20,
          tiktokBatchTitle: 'Platinum',
        ),
      ]);
      final req = backend.requests.single;
      expect(req.method, 'PUT');
      expect(req.path, ApiPaths.loyaltyTiers);
      expect(req.data, {
        'connectionId': 2,
        'tiers': [
          {
            'campaignId': 77,
            'name': 'Gold',
            'requiredPoints': 500,
            'discountPercent': 10,
            'tiktokBatchTitle': 'Gold',
          },
          {
            'name': 'Platinum',
            'requiredPoints': 1000,
            'discountPercent': 20,
            'tiktokBatchTitle': 'Platinum',
          },
        ],
      });

      // Shopee: không gửi tiktokBatchTitle.
      await repo.save(
        const TierSetup(connectionId: 1, platform: Platform.shopee),
        const [
          TierConfig(name: 'Gold', requiredPoints: 500, discountPercent: 10),
        ],
      );
      expect((backend.requests.last.data as Map)['tiers'], [
        {'name': 'Gold', 'requiredPoints': 500, 'discountPercent': 10},
      ]);
    });

    test('GET /tiktok/vouchers/batches đọc TiktokVoucherBatchDto', () async {
      final backend = FakeBackend(
        (o) async => (
          200,
          ok([
            {
              'title': 'Gold',
              'discountType': 'PERCENT_OFF',
              'discountValue': 10.00,
              'freeCodes': 12,
              'ongoingCodes': 20,
              'endTime': '2026-12-31T16:59:59Z',
            },
            {'title': ' '},
          ]),
        ),
      );
      final list = await LoyaltyTierRemoteRepository(
        fakeDio(backend),
      ).tiktokBatches();
      expect(backend.requests.single.path, ApiPaths.tiktokVoucherBatches);
      expect(list.single.isPercent, isTrue);
      expect(list.single.discountValue, 10);
      expect(list.single.freeCodes, 12);
    });

    test(
      'lỗi lưu: INVALID_TIERS về lô TikTok / khác, CONNECTION_NOT_CONNECTED',
      () async {
        Future<Object?> save(String code, String message) async {
          final backend = FakeBackend(
            (o) async =>
                (400, {'success': false, 'message': message, 'code': code}),
          );
          try {
            await LoyaltyTierRemoteRepository(
              fakeDio(backend),
            ).save(_tiktokSetup, const []);
            return null;
          } on Object catch (e) {
            return e;
          }
        }

        final batch = await save(
          'INVALID_TIERS',
          "TikTok batch 'Gold' gives 15%, Gold needs 10%",
        );
        expect((batch! as TierSaveFailure).kind, TierSaveFailureKind.batch);
        final other = await save(
          'INVALID_TIERS',
          'Tier names must be unique: A',
        );
        expect((other! as TierSaveFailure).kind, TierSaveFailureKind.invalid);
        final gone = await save('CONNECTION_NOT_CONNECTED', 'x');
        expect(
          (gone! as TierSaveFailure).kind,
          TierSaveFailureKind.notConnected,
        );
        expect(await save('BOOM', 'x'), isA<ApiException>());
      },
    );
  });

  group('T-30 màn (mock)', () {
    Future<void> open(WidgetTester tester, {bool tall = true}) async {
      await loginAs(tester, 'admin@demo.vn', tallView: tall);
      await tester.tap(find.byKey(const Key('nav_more')));
      await tester.pumpAndSettle();
      // Màn hẹp: mục nằm dưới, chưa dựng tới khi cuộn.
      await tester.scrollUntilVisible(
        find.byKey(const Key('menu_loyalty_tiers')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tapVisible(tester, find.byKey(const Key('menu_loyalty_tiers')));
      expect(find.byType(LoyaltyTiersScreen), findsOneWidget);
    }

    String field(WidgetTester tester, String key) => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(EditableText),
          ),
        )
        .controller
        .text;

    testWidgets('Shopee: "Dùng gợi ý" điền 3 mốc, Lưu', (tester) async {
      await open(tester);
      expect(find.text('Mốc hạng theo sàn'), findsWidgets);
      expect(find.byKey(const Key('tiers_empty_shopee')), findsOneWidget);
      expect(find.textContaining('tên mốc phải'), findsNothing);

      await tapVisible(tester, find.byKey(const Key('tiers_suggest_shopee')));
      expect(field(tester, 'tier_name_shopee_0'), 'Gold');
      expect(field(tester, 'tier_points_shopee_1'), '1000');
      expect(field(tester, 'tier_percent_shopee_2'), '30');

      await tapVisible(tester, find.byKey(const Key('tiers_save_shopee')));
      expect(find.text('Đã lưu mốc Shopee'), findsOneWidget);
    });

    testWidgets('kiểm tra trước khi lưu: % lẻ, điểm trùng', (tester) async {
      await open(tester);
      await tapVisible(tester, find.byKey(const Key('tiers_suggest_shopee')));
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('tier_percent_shopee_0')),
          matching: find.byType(EditableText),
        ),
        '12,5',
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('tier_points_shopee_2')),
          matching: find.byType(EditableText),
        ),
        '1000',
      );
      await tapVisible(tester, find.byKey(const Key('tiers_save_shopee')));
      expect(find.text('% giảm phải là số nguyên.'), findsOneWidget);
      expect(find.text('Hai mốc không được cùng số điểm.'), findsOneWidget);
      expect(find.text('Đã lưu mốc Shopee'), findsNothing);
    });

    testWidgets('TikTok: ghi chú lô mã; gợi ý tự chọn lô; lô Diamond hết mã '
        'thì báo trước khi lưu', (tester) async {
      await open(tester);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('tiers_note_tiktokShop')))
            .data,
        contains('lô mã đã tạo trên Seller Center'),
      );
      await tapVisible(
        tester,
        find.byKey(const Key('tiers_suggest_tiktokShop')),
      );
      expect(find.text('Lô mã: Gold'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('tiers_save_tiktokShop')));
      expect(
        find.byKey(const Key('tier_batch_error_tiktokShop_2')),
        findsOneWidget,
      );
      expect(find.text('Lô mã này đã hết mã.'), findsOneWidget);

      // Bỏ mốc Diamond rồi lưu được.
      await tapVisible(
        tester,
        find.byKey(const Key('tier_remove_tiktokShop_2')),
      );
      await tapVisible(tester, find.byKey(const Key('tiers_save_tiktokShop')));
      expect(find.text('Đã lưu mốc TikTok Shop'), findsOneWidget);
    });

    testWidgets('TikTok: chọn lô mã trong sheet', (tester) async {
      await open(tester);
      await tapVisible(tester, find.byKey(const Key('tiers_add_tiktokShop')));
      await tapVisible(
        tester,
        find.byKey(const Key('tier_batch_tiktokShop_0')),
      );
      expect(find.byKey(const Key('batch_sheet')), findsOneWidget);
      expect(find.text('Giảm 20% · còn 15 mã'), findsOneWidget);
      await tester.tap(find.byKey(const Key('batch_1')));
      await tester.pumpAndSettle();
      expect(find.text('Lô mã: Platinum'), findsOneWidget);
    });

    testWidgets('Staff không thấy mục "Mốc hạng theo sàn"', (tester) async {
      await loginAs(tester, 'staff@demo.vn', tallView: true);
      await tester.tap(find.byKey(const Key('nav_more')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('menu_loyalty_tiers')), findsNothing);
    });

    testWidgets('T-30 vừa bề rộng 360dp', (tester) async {
      useNarrowPhone(tester);
      await open(tester, tall: false);
      final suggest = find.byKey(const Key('tiers_suggest_tiktokShop'));
      await tester.scrollUntilVisible(
        suggest,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tapVisible(tester, suggest);
      await tester.drag(
        find.byType(CustomScrollView).last,
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}

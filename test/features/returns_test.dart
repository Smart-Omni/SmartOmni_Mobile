import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/features/returns/data/proof_image_picker.dart';
import 'package:smartomni_mobile/features/returns/data/return_json.dart';
import 'package:smartomni_mobile/features/returns/data/returns_repositories.dart';
import 'package:smartomni_mobile/features/returns/domain/dispute.dart';
import 'package:smartomni_mobile/features/returns/domain/returns_repository.dart';
import 'package:smartomni_mobile/features/returns/domain/shopee_return.dart';
import 'package:smartomni_mobile/features/returns/domain/warehouse_return.dart';
import 'package:smartomni_mobile/features/returns/presentation/returns_providers.dart';
import 'package:smartomni_mobile/features/returns/presentation/returns_ui.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

final _now = DateTime(2026, 12, 6, 14);

ShopeeReturn _r(
  String status, {
  bool logistics = true,
  String reason = 'DAMAGED',
  Duration? dueIn,
  Duration? disputeIn,
  Duration? expectedIn,
  Duration? deliveredAgo,
  String? negotiation,
  String? compensation,
  Duration age = const Duration(hours: 1),
}) => ShopeeReturn(
  returnSn: 'R-$status',
  orderSn: 'O1',
  rawStatus: status,
  createdAt: _now.subtract(age),
  needsLogistics: logistics,
  reason: reason,
  negotiationStatus: negotiation,
  compensationStatus: compensation,
  refundAmount: 200000,
  dueDate: dueIn == null ? null : _now.add(dueIn),
  disputeDueDate: disputeIn == null ? null : _now.add(disputeIn),
  expectedReturnDate: expectedIn == null ? null : _now.add(expectedIn),
  reverseDeliveredAt: deliveredAgo == null ? null : _now.subtract(deliveredAgo),
);

/// Ảnh PNG 1×1 thật để `Image.memory` giải mã được trong test.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGA'
  'hKmMIQAAAABJRU5ErkJggg==',
);

class _FakePicker implements ProofImagePicker {
  _FakePicker([this.error]);

  final Object? error;
  final sources = <ProofSource>[];

  @override
  Future<PickedProof?> pick(ProofSource source) async {
    sources.add(source);
    if (error case final e?) throw e;
    return PickedProof(bytes: _png, name: 'a.jpg', mimeType: 'image/jpeg');
  }
}

class _MockImagePicker extends Mock implements ImagePicker {}

Future<ReturnsMockRepository> _openReturns(
  WidgetTester tester, {
  ProofImagePicker? picker,
  bool tallView = true,
}) async {
  final repo = ReturnsMockRepository(clock: () => _now);
  await loginAs(
    tester,
    'staff@demo.vn',
    tallView: tallView,
    overrides: [
      clockProvider.overrideWithValue(() => _now),
      returnsRepositoryProvider.overrideWithValue(repo),
      proofImagePickerProvider.overrideWithValue(picker ?? _FakePicker()),
    ],
  );
  await tester.tap(find.byKey(const Key('nav_orders')));
  await tester.pumpAndSettle();
  await tapVisible(tester, find.text('Trả hàng & hoàn tiền'));
  return repo;
}

int? _count(WidgetTester tester, ReturnStage s) =>
    tester.widget<SoFilterChip>(find.byKey(Key('ret_stage_${s.name}'))).count;

List<String> _rows(WidgetTester tester) => tester
    .widgetList<ReturnRow>(find.byType(ReturnRow))
    .map((r) => r.item.returnSn)
    .toList();

void main() {
  group('ReturnRules (như web getReturnMeta / getDueBadge)', () {
    test('REQUESTED: cần xử lý, được chấp nhận / đề xuất / khiếu nại', () {
      final m = ReturnRules.meta(_r('REQUESTED'), _now);
      expect(m.stage, ReturnStage.needAction);
      expect([m.canConfirm, m.canOffer, m.canDispute], [true, true, true]);
    });

    test('đổi ý (CHANGE_OF_MIND): chỉ khiếu nại; đã đề xuất thì hết Đề '
        'xuất', () {
      final m = ReturnRules.meta(
        _r('REQUESTED', reason: 'CHANGE_OF_MIND'),
        _now,
      );
      expect([m.canConfirm, m.canOffer, m.canDispute], [false, false, true]);
      final offered = ReturnRules.meta(
        _r('REQUESTED', negotiation: 'PENDING_BUYER_RESPOND'),
        _now,
      );
      expect(offered.canOffer, isFalse);
      expect(offered.canConfirm, isTrue);
    });

    test('PROCESSING: đang hoàn về → chưa thao tác; đã về → khiếu nại trong '
        'hạn', () {
      final transit = ReturnRules.meta(
        _r('PROCESSING', expectedIn: const Duration(days: 1)),
        _now,
      );
      expect(transit.stage, ReturnStage.inTransit);
      expect(transit.inTransit, isTrue);
      expect([transit.canConfirm, transit.canDispute], [false, false]);
      expect(
        ReturnRules.due(
          _r('PROCESSING', expectedIn: const Duration(days: 1)),
          _now,
        ),
        isNull,
      );

      final arrived = _r(
        'PROCESSING',
        deliveredAgo: const Duration(hours: 2),
        disputeIn: const Duration(hours: 30),
      );
      final m = ReturnRules.meta(arrived, _now);
      expect(m.stage, ReturnStage.needAction);
      expect([m.canConfirm, m.canDispute, m.canOffer], [true, true, true]);
      final due = ReturnRules.due(arrived, _now)!;
      expect([due.dispute, due.urgent, due.hours], [true, true, 30]);

      // Quá hạn khiếu nại: hết Khiếu nại.
      final late = _r(
        'PROCESSING',
        deliveredAgo: const Duration(days: 3),
        disputeIn: const Duration(hours: -1),
      );
      expect(ReturnRules.meta(late, _now).canDispute, isFalse);
      expect(ReturnRules.due(late, _now)!.overdue, isTrue);
    });

    test('ACCEPTED chỉ hoàn tiền: Shopee hoàn ngay, còn khiếu nại được', () {
      final m = ReturnRules.meta(
        _r('ACCEPTED', logistics: false, disputeIn: const Duration(days: 2)),
        _now,
      );
      expect(m.label, ReturnStatusLabel.instantRefund);
      expect(m.stage, ReturnStage.needAction);
      expect([m.canDispute, m.canConfirm], [true, false]);
      // Đang đòi bồi thường thì vào nhóm khiếu nại.
      expect(
        ReturnRules.meta(
          _r(
            'ACCEPTED',
            logistics: false,
            compensation: 'COMPENSATION_REQUESTED',
          ),
          _now,
        ).stage,
        ReturnStage.dispute,
      );
    });

    test('JUDGING / SELLER_DISPUTE → khiếu nại; ACCEPTED / CLOSED → hoàn '
        'tất; mã lạ → hiện nguyên mã', () {
      expect(ReturnRules.meta(_r('JUDGING'), _now).stage, ReturnStage.dispute);
      expect(
        ReturnRules.meta(_r('SELLER_DISPUTE'), _now).stage,
        ReturnStage.dispute,
      );
      expect(
        ReturnRules.meta(_r('ACCEPTED'), _now).label,
        ReturnStatusLabel.refundAccepted,
      );
      expect(
        ReturnRules.meta(_r('CANCELLED'), _now).stage,
        ReturnStage.completed,
      );
      expect(ReturnRules.meta(_r('ODD'), _now).label, ReturnStatusLabel.raw);
    });

    test('hạn: ≤ 48 giờ hoặc quá hạn là gấp; > 48 giờ thì không', () {
      expect(
        ReturnRules.due(
          _r('REQUESTED', dueIn: const Duration(hours: 48)),
          _now,
        )!.urgent,
        isTrue,
      );
      final far = ReturnRules.due(
        _r('REQUESTED', dueIn: const Duration(hours: 49)),
        _now,
      )!;
      expect([far.urgent, far.dispute, far.hours], [false, false, 49]);
      final over = ReturnRules.due(
        _r('REQUESTED', dueIn: const Duration(minutes: -5)),
        _now,
      )!;
      expect([over.overdue, over.urgent], [true, true]);
      // Còn vài phút: tối thiểu 1 giờ (như web).
      expect(
        ReturnRules.due(
          _r('REQUESTED', dueIn: const Duration(minutes: 10)),
          _now,
        )!.hours,
        1,
      );
    });

    test('visible: lọc chip + từ khóa, hạn gần nhất trước, không hạn sau '
        'cùng', () {
      final a = _r('REQUESTED', dueIn: const Duration(hours: 40));
      final b = ShopeeReturn(
        returnSn: 'B',
        orderSn: 'O2',
        rawStatus: 'REQUESTED',
        createdAt: _now,
        dueDate: _now.add(const Duration(hours: 5)),
        items: const [ShopeeReturnItem(name: 'Kem', sku: 'KCN-50')],
      );
      final c = ShopeeReturn(
        returnSn: 'C',
        orderSn: 'O3',
        rawStatus: 'REQUESTED',
        createdAt: _now,
      );
      final list = [a, c, b];
      expect(
        ReturnRules.visible(
          list,
          stage: ReturnStage.needAction,
          now: _now,
        ).map((r) => r.returnSn),
        ['B', 'R-REQUESTED', 'C'],
      );
      expect(
        ReturnRules.visible(
          list,
          stage: ReturnStage.all,
          now: _now,
          query: 'kcn',
        ).map((r) => r.returnSn),
        ['B'],
      );
    });

    test('đề xuất: > 0 và ≤ số tiền hoàn; gợi ý một nửa', () {
      expect(ReturnRules.validateOffer(null, 100), OfferError.invalid);
      expect(ReturnRules.validateOffer(0, 100), OfferError.invalid);
      expect(ReturnRules.validateOffer(101, 100), OfferError.outOfRange);
      expect(ReturnRules.validateOffer(100, 100), isNull);
      expect(ReturnRules.suggestedOffer(289000), 144500);
      expect(ReturnRules.suggestedOffer(1), 1);
    });
  });

  group('JSON + ReturnsRemoteRepository', () {
    test(
      'returns/enriched: tham số trang, trạng thái; đọc returnList',
      () async {
        final backend = FakeBackend(
          (o) async => (
            200,
            ok({
              'returnList': [
                {
                  'returnSn': 'RS1',
                  'orderSn': 'OS1',
                  'status': 'REQUESTED',
                  'refundAmount': 150000.0,
                  'reason': 'DAMAGED',
                  'textReason': 'Móp hộp',
                  'createTime': 1764990000,
                  'dueDate': 1765000000,
                  'needsLogistics': false,
                  'buyerProofImages': ['https://a/1', ''],
                  'items': [
                    {
                      'itemId': 11,
                      'modelId': 22,
                      'name': 'Serum',
                      'quantity': 2,
                      'itemPrice': 75000,
                      'refundAmount': 150000,
                      'variationSku': '',
                    },
                  ],
                },
              ],
              'more': true,
              'total': 31,
            }),
          ),
        );
        final page = await ReturnsRemoteRepository(
          fakeDio(backend),
        ).fetchPage(page: 2, status: 'REQUESTED');
        final req = backend.requests.single;
        expect(req.path, ApiPaths.shopeeReturnsEnriched);
        expect(req.queryParameters, {
          'pageNo': 2,
          'pageSize': ReturnsRemoteRepository.pageSize,
          'status': 'REQUESTED',
        });
        expect([page.more, page.total], [true, 31]);
        final r = page.returns.single;
        expect([r.returnSn, r.orderSn, r.refundOnly], ['RS1', 'OS1', true]);
        expect(r.dueDate, DateTime.fromMillisecondsSinceEpoch(1765000000000));
        expect(r.buyerProofImages, ['https://a/1']);
        expect([r.items.single.sku, r.items.single.variant], ['22', '#22']);
      },
    );

    test(
      'chi tiết: mã mã hóa trong đường dẫn; giữ hạn của danh sách',
      () async {
        final backend = FakeBackend(
          (o) async => (
            200,
            ok({'returnSn': 'A/B', 'orderSn': 'O', 'status': 'PROCESSING'}),
          ),
        );
        final d = await ReturnsRemoteRepository(fakeDio(backend)).detail('A/B');
        expect(backend.requests.single.path, ApiPaths.shopeeReturn('A/B'));
        expect(ApiPaths.shopeeReturn('A/B'), endsWith('/returns/A%2FB'));
        final listed = shopeeReturnFromJson(const {
          'returnSn': 'A/B',
          'status': 'REQUESTED',
          'dueDate': 1765000000,
        });
        final merged = listed.refreshedWith(d);
        expect(merged.rawStatus, 'PROCESSING');
        expect(merged.dueDate, listed.dueDate);
      },
    );
  });

  group('M-20 tab Trả hàng (mock)', () {
    testWidgets('chip giai đoạn có số đếm, mặc định Cần xử lý, hạn gần nhất '
        'trước, hạn gấp tô đỏ', (tester) async {
      await _openReturns(tester);
      expect(find.byKey(const Key('ret_mock_banner')), findsOneWidget);
      // 10 yêu cầu mẫu, trang đầu 8 (mới nhất trước).
      expect(_count(tester, ReturnStage.all), 8);
      expect(_count(tester, ReturnStage.needAction), 5);
      expect(_count(tester, ReturnStage.inTransit), 1);
      expect(_count(tester, ReturnStage.dispute), 2);
      expect(_count(tester, ReturnStage.completed), 0);
      expect(_rows(tester), [
        '2612040000124',
        '2612050000123',
        '2612010000127',
        '2612020000128',
        '2612060000125',
      ]);

      final overdue = tester.widget<ReturnDueTag>(
        find.byKey(const Key('return_due_2612040000124')),
      );
      expect(overdue.due.urgent, isTrue);
      expect(find.text('Quá hạn phản hồi'), findsOneWidget);
      expect(find.text('Còn 18 giờ để phản hồi'), findsOneWidget);
      expect(find.text('Còn 38 giờ để khiếu nại'), findsOneWidget);
      final far = find.descendant(
        of: find.byKey(const Key('return_due_2612060000125')),
        matching: find.byType(SoStatusTag),
      );
      expect(tester.widget<SoStatusTag>(far).status, SoStatus.neutral);
      expect(find.text('Còn 92 giờ'), findsOneWidget);
      expect(find.text('Lý do: Giao sai màu'), findsOneWidget);

      // Tải thêm: đủ 10, có 2 yêu cầu hoàn tất.
      await tapVisible(tester, find.byKey(const Key('ret_load_more')));
      expect(_count(tester, ReturnStage.completed), 2);
      expect(find.text('Đã tải 10 yêu cầu'), findsOneWidget);
    });

    testWidgets('lọc trạng thái ở máy chủ: chip về Tất cả; tìm theo SKU', (
      tester,
    ) async {
      await _openReturns(tester);
      await tapVisible(tester, find.byKey(const Key('ret_status_filter')));
      await tapVisible(tester, find.byKey(const Key('ret_status_CLOSED')));
      expect(_rows(tester), ['2611150000132']);
      expect(
        tester
            .widget<SoFilterChip>(find.byKey(const Key('ret_stage_all')))
            .selected,
        isTrue,
      );

      // Bỏ lọc: về Cần xử lý.
      await tapVisible(tester, find.byKey(const Key('ret_status_filter')));
      await tapVisible(tester, find.byKey(const Key('ret_status_all')));
      expect(_rows(tester), hasLength(5));

      await tapVisible(tester, find.byKey(const Key('orders_search')));
      await tester.enterText(
        find.byKey(const Key('orders_search_field')),
        'KCN-50',
      );
      await tester.pumpAndSettle();
      expect(_rows(tester), ['2612040000124']);
    });

    testWidgets('M-23: mở chi tiết, hiện trạng thái, hạn, sản phẩm, bằng '
        'chứng, lịch sử', (tester) async {
      await _openReturns(tester);
      await tapVisible(tester, find.byKey(const Key('ret_row_2612050000123')));
      expect(
        tester.widget<SoStatusTag>(find.byKey(const Key('ret_status'))).label,
        'Chờ shop xử lý',
      );
      expect(find.byKey(const Key('ret_due')), findsOneWidget);
      expect(find.text('Serum Vitamin C 30ml'), findsOneWidget);
      expect(find.text('Trả hàng & hoàn tiền'), findsOneWidget);
      expect(find.byKey(const Key('ret_buyer_proof_1')), findsOneWidget);
      expect(find.text('Lịch sử xử lý'), findsOneWidget);
    });
  });

  group('Chấp nhận / đề xuất hoàn một phần', () {
    test('remote: confirm, offer gửi đúng đường dẫn + body; cờ false → '
        'ReturnActionRejected', () async {
      var flag = true;
      final backend = FakeBackend((o) async {
        if (o.path.endsWith('/confirm')) {
          return (200, ok({'returnSn': 'R1', 'confirmed': flag}));
        }
        return (200, ok({'returnSn': 'R1', 'offered': flag}));
      });
      final repo = ReturnsRemoteRepository(fakeDio(backend));
      await repo.confirm('R1');
      await repo.offer('R1', amount: 144500, reason: 'Lý do');
      expect(backend.requests.map((r) => r.path), [
        '${ApiPaths.shopeeReturn('R1')}/confirm',
        '${ApiPaths.shopeeReturn('R1')}/offer',
      ]);
      expect(backend.requests.last.data, {
        'offerAmount': 144500,
        'offerReason': 'Lý do',
      });
      flag = false;
      await expectLater(
        repo.confirm('R1'),
        throwsA(isA<ReturnActionRejected>()),
      );
      await expectLater(
        repo.offer('R1', amount: 1, reason: 'x'),
        throwsA(isA<ReturnActionRejected>()),
      );
    });

    testWidgets('chấp nhận hoàn tiền: hỏi lại → Đã chấp nhận, hết nút', (
      tester,
    ) async {
      await _openReturns(tester);
      await tapVisible(tester, find.byKey(const Key('ret_row_2612050000123')));
      await tapVisible(tester, find.byKey(const Key('ret_accept')));
      expect(find.textContaining('Chấp nhận yêu cầu hoàn'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('hub_confirm_ok')));

      expect(
        find.text('Đã chấp nhận hoàn tiền cho yêu cầu 2612050000123.'),
        findsOneWidget,
      );
      expect(
        tester.widget<SoStatusTag>(find.byKey(const Key('ret_status'))).label,
        'Đã chấp nhận hoàn tiền',
      );
      expect(find.byKey(const Key('ret_accept')), findsNothing);
      expect(find.byKey(const Key('ret_offer')), findsNothing);
    });

    testWidgets('đề xuất: gợi ý một nửa, vượt số tiền hoàn thì báo lỗi, hợp '
        'lệ thì gửi và chờ người mua', (tester) async {
      final repo = await _openReturns(tester);
      await tapVisible(tester, find.byKey(const Key('ret_row_2612050000123')));
      await tapVisible(tester, find.byKey(const Key('ret_offer')));
      expect(find.text('144.500'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('offer_amount')), '300000');
      await tapVisible(tester, find.byKey(const Key('offer_submit')));
      expect(find.byKey(const Key('offer_amount_error')), findsOneWidget);
      expect(repo.find('2612050000123').offerPending, isFalse);

      await tester.enterText(find.byKey(const Key('offer_amount')), '100000');
      await tapVisible(tester, find.byKey(const Key('offer_submit')));
      final r = repo.find('2612050000123');
      expect([r.offerPending, r.offerAmount], [true, 100000]);
      expect(r.offerReason, isNotEmpty);
      expect(find.textContaining('Đã gửi đề xuất hoàn'), findsOneWidget);
      expect(find.byKey(const Key('ret_offer_pending')), findsOneWidget);
      // Đang chờ người mua: hết Đề xuất, vẫn Chấp nhận được.
      expect(find.byKey(const Key('ret_offer')), findsNothing);
      expect(find.byKey(const Key('ret_accept')), findsOneWidget);
    });

    testWidgets('đổi ý: không có Chấp nhận / Đề xuất', (tester) async {
      await _openReturns(tester);
      await tapVisible(tester, find.byKey(const Key('ret_row_2612060000125')));
      expect(find.byKey(const Key('ret_accept')), findsNothing);
      expect(find.byKey(const Key('ret_offer')), findsNothing);
    });
  });

  group('Khiếu nại kèm ảnh', () {
    test('DisputeRules: lý do mặc định như web, kiểm tra form, MIME', () {
      expect(
        DisputeRules.defaultReason(defaultDisputeReasons, refundOnly: true),
        50,
      );
      expect(
        DisputeRules.defaultReason(defaultDisputeReasons, refundOnly: false),
        52,
      );
      expect(
        DisputeRules.defaultReason(const [
          DisputeReason(id: 9, name: 'X'),
        ], refundOnly: true),
        9,
      );
      DisputeError? v({
        String text = 'a',
        String email = 'a@b.vn',
        int photos = 1,
        bool uploading = false,
      }) => DisputeRules.validate(
        reasonId: 50,
        text: text,
        email: email,
        photos: photos,
        uploading: uploading,
      );
      expect(v(), isNull);
      expect(v(text: ' '), DisputeError.noText);
      expect(v(email: 'abc'), DisputeError.badEmail);
      expect(v(photos: 0), DisputeError.noPhoto);
      expect(v(uploading: true), DisputeError.uploading);
      expect(DisputeRules.mimeOf('X.PNG'), 'image/png');
      expect(DisputeRules.mimeOf('x.heic'), 'image/jpeg');
    });

    test('JSON: lý do (bỏ mã 0), ảnh không URL → null, proof bọc response', () {
      final reasons = disputeReasonsFromJson([
        {'disputeReasonId': 50, 'disputeName': 'INCORRECT_CLAIM'},
        {'disputeReasonId': 0},
      ]);
      expect(reasons.single.id, 50);
      expect(convertedImageFromJson({'url': ''}), isNull);
      expect(
        proofUrlsFromJson({
          'response': {
            'photo': [
              {'url': 'https://p/1', 'thumbnail': 't'},
              {'thumbnail': 'x'},
            ],
          },
        }),
        ['https://p/1'],
      );
      expect(
        proofUrlsFromJson({
          'photo': ['https://p/2'],
        }),
        ['https://p/2'],
      );
    });

    test('remote: convert-image multipart, dispute + upload-proof body, cờ '
        'false → ReturnActionRejected', () async {
      var flag = true;
      var url = 'https://img/1';
      final backend = FakeBackend((o) async {
        final p = o.path;
        if (p.endsWith('/convert-image')) {
          return (200, ok({'url': url, 'thumbnail': 'https://img/1_tn'}));
        }
        if (p.endsWith('/dispute')) return (200, ok({'disputed': flag}));
        return (200, ok({'uploaded': flag}));
      });
      final repo = ReturnsRemoteRepository(fakeDio(backend));
      final picked = PickedProof(
        bytes: Uint8List.fromList([1, 2, 3]),
        name: 'a.jpg',
        mimeType: 'image/jpeg',
      );
      final img = await repo.convertImage(picked, returnSn: 'R1');
      expect([img.url, img.thumbnail], ['https://img/1', 'https://img/1_tn']);
      final form = backend.requests.single.data as FormData;
      expect(backend.requests.single.path, ApiPaths.shopeeReturnConvertImage);
      expect({for (final f in form.fields) f.key: f.value}, {'returnSn': 'R1'});
      expect(form.files.single.key, 'file');
      expect(form.files.single.value.filename, 'a.jpg');
      expect(form.files.single.value.contentType.toString(), 'image/jpeg');

      await repo.dispute(
        'R1',
        reasonId: 50,
        text: 'Hàng còn nguyên',
        email: 'a@b.vn',
        proofImages: [img.url],
      );
      expect(
        backend.requests.last.path,
        '${ApiPaths.shopeeReturn('R1')}/dispute',
      );
      expect(backend.requests.last.data, {
        'disputeReasonId': 50,
        'disputeTextReason': 'Hàng còn nguyên',
        'email': 'a@b.vn',
        'proofImages': ['https://img/1'],
      });
      await repo.uploadProof('R1', description: 'Mô tả', photos: [img]);
      expect(
        backend.requests.last.path,
        '${ApiPaths.shopeeReturn('R1')}/upload-proof',
      );
      expect(backend.requests.last.data, {
        'description': 'Mô tả',
        'photos': [
          {'url': 'https://img/1', 'thumbnail': 'https://img/1_tn'},
        ],
      });

      flag = false;
      url = '';
      await expectLater(
        repo.convertImage(picked),
        throwsA(isA<ReturnActionRejected>()),
      );
      await expectLater(
        repo.dispute(
          'R1',
          reasonId: 50,
          text: 'x',
          email: 'a@b.vn',
          proofImages: const [],
        ),
        throwsA(isA<ReturnActionRejected>()),
      );
    });

    test('image_picker: nén khi chọn, từ chối quyền → ProofPermissionDenied, '
        'quá lớn → ProofTooLarge', () async {
      final mock = _MockImagePicker();
      final picker = SystemProofImagePicker(mock);
      when(
        () => mock.pickImage(
          source: ImageSource.gallery,
          maxWidth: DisputeRules.maxDimension,
          maxHeight: DisputeRules.maxDimension,
          imageQuality: DisputeRules.quality,
          requestFullMetadata: false,
        ),
      ).thenAnswer((_) async => XFile.fromData(_png, path: 'p.png'));
      final got = await picker.pick(ProofSource.gallery);
      expect([got!.name, got.mimeType], ['p.png', 'image/png']);

      when(
        () => mock.pickImage(
          source: ImageSource.camera,
          maxWidth: any(named: 'maxWidth'),
          maxHeight: any(named: 'maxHeight'),
          imageQuality: any(named: 'imageQuality'),
          requestFullMetadata: any(named: 'requestFullMetadata'),
        ),
      ).thenThrow(PlatformException(code: 'camera_access_denied'));
      await expectLater(
        picker.pick(ProofSource.camera),
        throwsA(
          isA<ProofPermissionDenied>().having(
            (e) => e.source,
            'source',
            ProofSource.camera,
          ),
        ),
      );

      when(
        () => mock.pickImage(
          source: ImageSource.gallery,
          maxWidth: any(named: 'maxWidth'),
          maxHeight: any(named: 'maxHeight'),
          imageQuality: any(named: 'imageQuality'),
          requestFullMetadata: any(named: 'requestFullMetadata'),
        ),
      ).thenAnswer(
        (_) async => XFile.fromData(
          Uint8List(DisputeRules.maxBytes + 1),
          path: 'big.jpg',
        ),
      );
      await expectLater(
        picker.pick(ProofSource.gallery),
        throwsA(isA<ProofTooLarge>()),
      );
    });

    testWidgets('khiếu nại: thiếu giải trình / ảnh thì báo; chọn ảnh, gửi → '
        'Đang khiếu nại, hiện ảnh của shop', (tester) async {
      final picker = _FakePicker();
      final repo = await _openReturns(tester, picker: picker);
      await tapVisible(tester, find.byKey(const Key('ret_row_2612050000123')));
      // Có Chấp nhận / Đề xuất ở thanh dưới: Khiếu nại ở "Thao tác khác".
      await tapVisible(tester, find.byKey(const Key('ret_dispute')));
      expect(find.text('Khiếu nại yêu cầu hoàn'), findsOneWidget);
      // Trả hàng & hoàn tiền: mặc định lý do 52.
      expect(
        find.descendant(
          of: find.byKey(const Key('dispute_reason_52')),
          matching: find.byIcon(LucideIcons.circleCheck),
        ),
        findsOneWidget,
      );

      await tapVisible(tester, find.byKey(const Key('dispute_submit')));
      expect(find.byKey(const Key('dispute_text_error')), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('dispute_reason_47')));
      await tester.enterText(
        find.byKey(const Key('dispute_text')),
        'Hàng hoàn bị trầy',
      );
      await tester.enterText(
        find.byKey(const Key('dispute_email')),
        'shop@demo.vn',
      );
      await tapVisible(tester, find.byKey(const Key('dispute_submit')));
      expect(find.byKey(const Key('dispute_photo_error')), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('dispute_gallery')));
      await tapVisible(tester, find.byKey(const Key('dispute_camera')));
      expect(picker.sources, [ProofSource.gallery, ProofSource.camera]);
      expect(find.byKey(const Key('dispute_photo_1')), findsOneWidget);
      expect(find.text('Ảnh bằng chứng (2/5)'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('dispute_submit')));
      final r = repo.find('2612050000123');
      expect(r.rawStatus, 'SELLER_DISPUTE');
      expect(r.sellerProofImages, hasLength(2));
      expect(await repo.proof('2612050000123'), hasLength(2));
      expect(
        find.textContaining('Đã gửi khiếu nại cho yêu cầu'),
        findsOneWidget,
      );
      expect(
        tester.widget<SoStatusTag>(find.byKey(const Key('ret_status'))).label,
        'Đang khiếu nại (Shopee 3–5 ngày)',
      );
      expect(find.byKey(const Key('ret_seller_proof_1')), findsOneWidget);
      expect(find.byKey(const Key('ret_dispute')), findsNothing);
    });

    testWidgets('chỉ khiếu nại được (đổi ý): Khiếu nại là nút chính; từ '
        'chối quyền camera thì báo', (tester) async {
      await _openReturns(
        tester,
        picker: _FakePicker(const ProofPermissionDenied(ProofSource.camera)),
      );
      await tapVisible(tester, find.byKey(const Key('ret_row_2612060000125')));
      expect(
        find.descendant(
          of: find.byType(SoActionBar),
          matching: find.byKey(const Key('ret_dispute')),
        ),
        findsOneWidget,
      );
      await tapVisible(tester, find.byKey(const Key('ret_dispute')));
      await tapVisible(tester, find.byKey(const Key('dispute_camera')));
      expect(
        find.byKey(const Key('dispute_permission_denied')),
        findsOneWidget,
      );
      expect(find.text('Chưa có quyền dùng camera'), findsOneWidget);
    });
  });

  group('Kiểm hàng hoàn kho', () {
    WarehouseReturn w({
      int id = 1,
      String? sn = 'R1',
      String platform = 'SHOPEE',
      String type = 'PHYSICAL_RETURN',
      String status = 'REQUESTED',
      String result = 'PENDING',
      bool restocked = false,
      String? marketplace,
      List<WarehouseReturnItem> items = const [
        WarehouseReturnItem(id: 1, skuId: 11, quantityReturned: 1),
      ],
    }) => WarehouseReturn(
      id: id,
      externalReturnId: sn,
      platform: platform,
      returnType: type,
      status: status,
      inspectionResult: result,
      restocked: restocked,
      marketplaceStatus: marketplace,
      items: items,
    );

    test('pending như web: Shopee REQUESTED chưa nhập kho; TikTok chỉ khi '
        'người mua đã gửi', () {
      expect(WarehouseRules.pending(w()), isTrue);
      expect(WarehouseRules.pending(w(result: 'MATCHED')), isFalse);
      expect(WarehouseRules.pending(w(status: 'APPROVED')), isFalse);
      expect(WarehouseRules.pending(w(restocked: true)), isFalse);
      expect(WarehouseRules.pending(null), isFalse);
      final tiktok = w(platform: 'TIKTOK_SHOP', type: 'RETURN_AND_REFUND');
      expect(WarehouseRules.pending(tiktok), isFalse);
      expect(
        WarehouseRules.pending(
          w(
            platform: 'TIKTOK_SHOP',
            type: 'RETURN_AND_REFUND',
            marketplace: 'BUYER_SHIPPED_ITEM',
          ),
        ),
        isTrue,
      );
    });

    test('Khớp hàng chỉ khi đủ SKU, số lượng rõ, không trùng SKU; TikTok '
        'luôn được (chỉ ghi nhận)', () {
      expect(WarehouseRules.canRestock(w()), isTrue);
      expect(WarehouseRules.canRestock(w(items: const [])), isFalse);
      expect(
        WarehouseRules.canRestock(
          w(items: const [WarehouseReturnItem(id: 1, quantityReturned: 1)]),
        ),
        isFalse,
      );
      expect(
        WarehouseRules.canRestock(
          w(
            items: const [
              WarehouseReturnItem(id: 1, skuId: 1, quantityReturned: 2),
              WarehouseReturnItem(id: 2, skuId: 1, quantityReturned: 1),
            ],
          ),
        ),
        isFalse,
      );
      expect(
        WarehouseRules.canRestock(
          w(
            items: const [
              WarehouseReturnItem(
                id: 1,
                skuId: 1,
                quantityReturned: 2,
                quantityInspected: 1,
              ),
            ],
          ),
        ),
        isFalse,
      );
      expect(
        WarehouseRules.matchedAllowed(
          w(platform: 'TIKTOK_SHOP', items: const []),
        ),
        isTrue,
      );
      expect(
        WarehouseRules.validate(
          w(items: const []),
          result: InspectionResult.matched,
          video: '',
        ),
        InspectionError.matchedUnavailable,
      );
      expect(
        WarehouseRules.validate(
          w(),
          result: InspectionResult.damaged,
          video: 'http://x',
        ),
        InspectionError.videoNotHttps,
      );
      expect(
        WarehouseRules.validate(
          w(),
          result: InspectionResult.damaged,
          video: 'https://x',
        ),
        isNull,
      );
    });

    test('byReturn ưu tiên bản chờ kiểm; unmatched là kiện chờ kiểm không có '
        'yêu cầu', () {
      final done = w(id: 2, result: 'DAMAGED');
      final pend = w(id: 1);
      expect(WarehouseRules.byReturn([done, pend])['R1']!.id, 1);
      final other = w(id: 3, sn: 'R9');
      expect(
        WarehouseRules.unmatched([done, pend, other], ['R1']).map((r) => r.id),
        [3],
      );
    });

    test('remote: đọc hết các trang, chỉ giữ Shopee trả hàng; inspection '
        'gửi snake_case', () async {
      Map<String, Object?> rec(int id, String platform, String type) => {
        'id': id,
        'external_return_id': 'R$id',
        'platform': platform,
        'return_type': type,
        'status': 'REQUESTED',
        'inspection_result': 'PENDING',
        'restocked': false,
        'items': [
          {'id': 9, 'sku_id': 5, 'item_name': 'A', 'quantity_returned': 2},
        ],
      };
      final backend = FakeBackend((o) async {
        if (o.method == 'POST') {
          return (
            200,
            ok({
              ...rec(1, 'SHOPEE', 'PHYSICAL_RETURN'),
              'inspection_result': 'MATCHED',
              'restocked': true,
            }),
          );
        }
        final page = o.queryParameters['page'] as int;
        return (
          200,
          ok({
            'content': page == 0
                ? [rec(1, 'SHOPEE', 'PHYSICAL_RETURN')]
                : [
                    rec(2, 'TIKTOK_SHOP', 'RETURN_AND_REFUND'),
                    rec(3, 'SHOPEE', 'PHYSICAL_RETURN'),
                  ],
            'totalPages': 2,
            'number': page,
          }),
        );
      });
      final repo = ReturnsRemoteRepository(fakeDio(backend));
      final list = await repo.warehouseReturns();
      expect(list.map((r) => r.id), [1, 3]);
      expect(backend.requests.map((r) => r.queryParameters), [
        {'page': 0, 'size': 100, 'sort': 'id,desc'},
        {'page': 1, 'size': 100, 'sort': 'id,desc'},
      ]);
      expect(list.first.items.single.skuId, 5);

      final after = await repo.inspect(
        1,
        result: InspectionResult.matched,
        videoUrl: 'https://v',
      );
      expect(
        backend.requests.last.path,
        '${ApiPaths.warehouseReturn(1)}/inspection',
      );
      expect(backend.requests.last.data, {
        'result': 'MATCHED',
        'video_evidence_url': 'https://v',
      });
      expect(after.restocked, isTrue);
      await repo.inspect(1, result: InspectionResult.damaged);
      expect(backend.requests.last.data, {'result': 'DAMAGED'});
    });

    testWidgets('thẻ hiện Chờ kiểm hàng; M-23 kiểm Khớp hàng → nhập lại kho', (
      tester,
    ) async {
      final repo = await _openReturns(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('ret_row_2612010000127')),
          matching: find.text('Chờ kiểm hàng'),
        ),
        findsOneWidget,
      );
      await tapVisible(tester, find.byKey(const Key('ret_row_2612010000127')));
      await tapVisible(tester, find.byKey(const Key('ret_inspect')));
      expect(find.text('Kiểm hàng hoàn kho 2612010000127'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('inspect_result_MATCHED')));
      expect(find.text('Xác nhận và nhập lại kho'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('inspect_submit')));

      expect(find.text('Đã lưu kết quả kiểm hàng.'), findsOneWidget);
      final rec = repo.warehouse.firstWhere((r) => r.id == 501);
      expect([rec.inspectionResult, rec.restocked], ['MATCHED', true]);
      expect(find.text('Khớp hàng · Đã nhập lại kho'), findsOneWidget);
    });

    testWidgets('kiện chưa khớp yêu cầu: thiếu SKU thì không chọn được Khớp '
        'hàng, video phải HTTPS', (tester) async {
      final repo = await _openReturns(tester);
      expect(find.byKey(const Key('ret_unmatched')), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('ret_unmatched_504')));
      expect(
        find.byKey(const Key('inspect_matched_unavailable')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<SoListRow>(find.byKey(const Key('inspect_result_MATCHED')))
            .enabled,
        isFalse,
      );
      await tapVisible(tester, find.byKey(const Key('inspect_result_DAMAGED')));
      expect(find.text('Lưu kết quả kiểm hàng'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('inspect_video')),
        'http://video',
      );
      await tapVisible(tester, find.byKey(const Key('inspect_submit')));
      expect(find.byKey(const Key('inspect_video_error')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('inspect_video')),
        'https://video',
      );
      await tapVisible(tester, find.byKey(const Key('inspect_submit')));
      final rec = repo.warehouse.firstWhere((r) => r.id == 504);
      expect([rec.inspectionResult, rec.restocked], ['DAMAGED', false]);
      expect(rec.videoEvidenceUrl, 'https://video');
      expect(find.byKey(const Key('ret_unmatched')), findsNothing);
    });
  });

  testWidgets('tab Trả hàng, M-23, sheet khiếu nại / đề xuất / kiểm hàng vừa '
      '360dp, chữ 130%', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openReturns(tester, tallView: false);
    expect(tester.takeException(), isNull);

    // Vùng cuộn dọc của M-20 (Scrollable cuối có thể là hàng chip ngang).
    final row = find.byKey(const Key('ret_row_2612010000127'));
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tapVisible(tester, row);
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -3000),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    Future<void> openAndClose(Key open, Key close) async {
      await tapVisible(tester, find.byKey(open));
      expect(tester.takeException(), isNull);
      await tapVisible(tester, find.byKey(close));
    }

    await openAndClose(const Key('ret_offer'), const Key('offer_cancel'));
    await openAndClose(const Key('ret_dispute'), const Key('dispute_cancel'));
    await openAndClose(const Key('ret_inspect'), const Key('inspect_cancel'));
    expect(tester.takeException(), isNull);
  });

  group('BE thật', () {
    testWidgets('không banner mẫu; lỗi tải thì báo + Thử lại gọi lại', (
      tester,
    ) async {
      var fail = true;
      final backend = FakeBackend((o) async {
        if (o.path == ApiPaths.returns) {
          return (200, ok({'content': const [], 'totalPages': 1}));
        }
        if (fail) return (500, apiError('Shopee lỗi'));
        return (
          200,
          ok({
            'returnList': [
              {
                'returnSn': 'RS1',
                'orderSn': 'OS1',
                'status': 'REQUESTED',
                'createTime': 1764990000,
                'items': [
                  {'name': 'Serum', 'variationSku': 'SRM'},
                ],
              },
            ],
            'more': false,
            'total': 1,
          }),
        );
      });
      await loginAs(
        tester,
        'admin@demo.vn',
        tallView: true,
        overrides: [
          clockProvider.overrideWithValue(() => _now),
          returnsUseRemoteProvider.overrideWithValue(true),
          returnsRepositoryProvider.overrideWithValue(
            ReturnsRemoteRepository(fakeDio(backend)),
          ),
        ],
      );
      await tester.tap(find.byKey(const Key('nav_orders')));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Trả hàng & hoàn tiền'));

      expect(find.byKey(const Key('ret_error')), findsOneWidget);
      expect(find.byKey(const Key('ret_mock_banner')), findsNothing);
      fail = false;
      await tapVisible(tester, find.text('Thử lại'));
      expect(find.byKey(const Key('ret_row_RS1')), findsOneWidget);
      expect(backend.calls(ApiPaths.shopeeReturnsEnriched), 2);
    });
  });
}

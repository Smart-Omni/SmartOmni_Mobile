import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smartomni_mobile/app/router/routes.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/marketplace_vouchers/data/marketplace_voucher_repositories.dart';
import 'package:smartomni_mobile/features/marketplace_vouchers/domain/marketplace_voucher.dart';
import 'package:smartomni_mobile/features/marketplace_vouchers/presentation/marketplace_voucher_providers.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

final _now = DateTime(2026, 12, 6, 10);

Set<VoucherFormError> _v({
  String name = 'Sale',
  String code = 'VIP15',
  bool percentOff = true,
  String percentage = '10',
  String maxPrice = '',
  String amount = '20000',
  String minBasket = '',
  String usage = '50',
  DateTime? start,
  DateTime? end,
}) => VoucherRules.validate(
  name: name,
  code: code,
  percentOff: percentOff,
  percentage: percentage,
  maxPrice: maxPrice,
  amount: amount,
  minBasket: minBasket,
  usage: usage,
  start: start ?? _now,
  end: end ?? _now.add(const Duration(days: 1)),
);

Future<(ShopeeVoucherMockRepository, TiktokVoucherMockRepository)> _open(
  WidgetTester tester, {
  String email = 'staff@demo.vn',
  bool tallView = true,
  List<Override> overrides = const [],
  ShopeeVoucherRepository? shopeeRepo,
}) async {
  final shopee = ShopeeVoucherMockRepository(clock: () => _now);
  final tiktok = TiktokVoucherMockRepository(clock: () => _now);
  await loginAs(
    tester,
    email,
    tallView: tallView,
    overrides: [
      clockProvider.overrideWithValue(() => _now),
      shopeeVoucherRepositoryProvider.overrideWithValue(shopeeRepo ?? shopee),
      tiktokVoucherRepositoryProvider.overrideWithValue(tiktok),
      ...overrides,
    ],
  );
  final ctx = tester.element(find.byType(Navigator).first);
  unawaited(GoRouter.of(ctx).push(Routes.merchantVouchers));
  await tester.pumpAndSettle();
  return (shopee, tiktok);
}

void main() {
  setUp(() => MockDelay.enabled = false);

  group('VoucherRules', () {
    test('validate như web', () {
      expect(_v(), isEmpty);
      expect(_v(name: ' '), {VoucherFormError.noName});
      expect(_v(code: 'vip15'), isEmpty);
      expect(_v(code: 'VIP-1'), {VoucherFormError.badCode});
      expect(_v(code: 'ABCDEF'), {VoucherFormError.badCode});
      expect(_v(percentage: '0'), {VoucherFormError.badPercentage});
      expect(_v(percentage: '101'), {VoucherFormError.badPercentage});
      expect(_v(percentOff: false, amount: '999'), {
        VoucherFormError.badAmount,
      });
      expect(_v(percentOff: false, percentage: ''), isEmpty);
      expect(_v(usage: '0'), {VoucherFormError.badUsage});
      expect(_v(end: _now), {VoucherFormError.endBeforeStart});
    });

    test('toJson: % kèm trần, bỏ trường trống, giờ UTC', () {
      final pct = ShopeeVoucherDraft(
        name: ' Sale ',
        code: 'vip15',
        percentOff: true,
        percentage: 15,
        usageQuantity: 50,
        startTime: DateTime.utc(2026, 12, 6, 3),
        endTime: DateTime.utc(2027, 1, 5, 3),
      ).toJson();
      expect(pct, {
        'voucherName': 'Sale',
        'voucherCode': 'VIP15',
        'rewardType': 2,
        'percentage': 15,
        'usageQuantity': 50,
        'visibility': 'public',
        'startTime': '2026-12-06T03:00:00.000Z',
        'endTime': '2027-01-05T03:00:00.000Z',
      });
      final fixed = ShopeeVoucherDraft(
        name: 'A',
        code: 'A1',
        percentOff: false,
        percentage: 15,
        discountAmount: 20000,
        minBasketPrice: 100000,
        usageQuantity: 1,
        isPublic: false,
        startTime: DateTime.utc(2026),
        endTime: DateTime.utc(2027),
      ).toJson();
      expect(fixed['rewardType'], 1);
      expect(fixed.containsKey('percentage'), isFalse);
      expect(fixed['discountAmount'], 20000);
      expect(fixed['minBasketPrice'], 100000);
      expect(fixed['visibility'], 'private');
    });

    test('tìm theo tên hoặc mã, bỏ dấu', () {
      expect(VoucherRules.matches('uu dai', 'Ưu đãi VIP', 'VIP15'), isTrue);
      expect(VoucherRules.matches('vip15', 'Sale', 'VIP15'), isTrue);
      expect(VoucherRules.matches('xyz', 'Sale', null), isFalse);
    });
  });

  test('remote Shopee: list ?status, detail, create, end', () async {
    final backend = FakeBackend((o) async {
      final one = {
        'voucherId': 7,
        'voucherCode': 'VIP15',
        'voucherName': 'Sale',
        'rewardType': 2,
        'percentage': 15,
        'status': 'ONGOING',
        'smartomniLoyalty': true,
      };
      return (
        200,
        ok(o.method == 'GET' && o.path.endsWith('vouchers') ? [one] : one),
      );
    });
    final repo = ShopeeVoucherRemoteRepository(fakeDio(backend));
    final list = await repo.list(ShopeeVoucherFilter.upcoming);
    expect(backend.requests.last.path, ApiPaths.shopeeVouchers);
    expect(backend.requests.last.queryParameters, {'status': 'upcoming'});
    expect(list.single.loyalty, isTrue);
    expect(list.single.percentOff, isTrue);
    expect(list.single.canEnd, isTrue);
    await repo.detail(7);
    expect(backend.requests.last.path, '${ApiPaths.shopeeVouchers}/7');
    await repo.end(7);
    expect(backend.requests.last.method, 'POST');
    expect(backend.requests.last.path, '${ApiPaths.shopeeVouchers}/7/end');
  });

  test('remote TikTok: list, sync', () async {
    final backend = FakeBackend(
      (o) async => (
        200,
        ok([
          {
            'tiktokVoucherId': 'tt-1',
            'title': 'Giảm 10%',
            'discountType': 'PERCENT_OFF',
            'discountValue': 10,
            'redeemedCount': 3,
            'status': 'ACTIVE',
          },
        ]),
      ),
    );
    final repo = TiktokVoucherRemoteRepository(fakeDio(backend));
    final list = await repo.list();
    expect(list.single.key, 'tt-1');
    expect(list.single.status.live, isTrue);
    await repo.sync();
    expect(backend.requests.last.method, 'POST');
    expect(backend.requests.last.path, ApiPaths.tiktokVouchersSync);
  });

  testWidgets('M-80 Shopee: chỉ số, lọc, tìm, chi tiết, kết thúc', (
    tester,
  ) async {
    final (shopee, _) = await _open(tester);
    expect(find.byKey(const Key('vch_mock_banner')), findsOneWidget);
    expect(find.text('Ưu đãi cuối tuần VIP 15%'), findsOneWidget);
    expect(find.text('Khách hàng thân thiết (Riêng tư) · 10%'), findsOneWidget);
    expect(find.textContaining('15% (tối đa 50.000'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('vch_search_shopee')),
      'tet',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('vch_shopee_9002')), findsOneWidget);
    expect(find.byKey(const Key('vch_shopee_9001')), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('vch_search_shopee')), '');
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('vch_filter_expired')));
    expect(find.byKey(const Key('vch_shopee_9004')), findsOneWidget);
    expect(find.byKey(const Key('vch_shopee_9001')), findsNothing);
    await tapVisible(tester, find.byKey(const Key('vch_filter_all')));

    // Voucher sắp diễn ra: không có nút kết thúc.
    await tapVisible(tester, find.byKey(const Key('vch_shopee_9002')));
    expect(find.byKey(const Key('vch_end')), findsNothing);
    await tapVisible(tester, find.byKey(const Key('vch_sheet_close')));

    await tapVisible(tester, find.byKey(const Key('vch_shopee_9001')));
    await tapVisible(tester, find.byKey(const Key('vch_end')));
    expect(find.text('Kết thúc voucher VIP15?'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('hub_confirm_ok')));
    expect(find.text('Đã kết thúc voucher VIP15.'), findsOneWidget);
    expect(
      shopee.items.firstWhere((v) => v.id == 9001).status,
      VoucherStatus.expired,
    );
  });

  testWidgets('M-80 tạo voucher Shopee: kiểm form, lỗi BE, thành công', (
    tester,
  ) async {
    final (shopee, _) = await _open(tester, email: 'admin@demo.vn');
    await tapVisible(tester, find.byKey(const Key('vch_create')));
    await tapVisible(tester, find.byKey(const Key('vch_form_submit')));
    expect(find.byKey(const Key('vch_name_error')), findsOneWidget);
    expect(find.byKey(const Key('vch_code_error')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('vch_name')), 'Giảm cuối năm');
    await tester.enterText(find.byKey(const Key('vch_code')), 'vip-15');
    await tester.pump();
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(const Key('vch_code')),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      'VIP15',
    );
    await tapVisible(tester, find.byKey(const Key('vch_form_submit')));
    expect(find.byKey(const Key('vch_form_error')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('vch_code')), 'yen5');
    await tapVisible(tester, find.text('Số tiền'));
    await tester.enterText(find.byKey(const Key('vch_amount')), '500');
    await tapVisible(tester, find.byKey(const Key('vch_form_submit')));
    expect(find.byKey(const Key('vch_amount_error')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('vch_amount')), '30000');
    await tapVisible(tester, find.byKey(const Key('vch_form_submit')));

    expect(find.text('Đã tạo voucher Shopee YEN5.'), findsOneWidget);
    final created = shopee.items.last;
    expect(created.code, 'YEN5');
    expect(created.percentOff, isFalse);
    expect(created.discountAmount, 30000);
    expect(created.endTime!.difference(created.startTime!).inDays, 30);
    expect(find.text('Giảm cuối năm'), findsOneWidget);
  });

  testWidgets('M-80 TikTok: lọc trạng thái, đồng bộ', (tester) async {
    await _open(tester);
    await tapVisible(tester, find.text('TikTok Shop'));
    expect(find.text('Giảm 10% đơn từ 300K'), findsOneWidget);
    expect(find.byKey(const Key('vch_create')), findsNothing);
    await tapVisible(tester, find.byKey(const Key('vch_tt_expired')));
    expect(find.text('Freeship 15K'), findsOneWidget);
    expect(find.text('Giảm 10% đơn từ 300K'), findsNothing);
    await tapVisible(tester, find.byKey(const Key('vch_tt_all')));

    await tapVisible(tester, find.byKey(const Key('vch_sync')));
    expect(find.text('Đã đồng bộ 3 voucher.'), findsOneWidget);
    expect(find.text('Live tối thứ Sáu giảm 25K'), findsOneWidget);
  });

  testWidgets('M-80 BE thật: không banner, lỗi → Thử lại', (tester) async {
    var fail = true;
    final backend = FakeBackend((o) async {
      if (fail) return (502, apiError('Shopee đang bận'));
      return (200, ok(<Object>[]));
    });
    await _open(
      tester,
      overrides: [vouchersUseRemoteProvider.overrideWithValue(true)],
      shopeeRepo: ShopeeVoucherRemoteRepository(fakeDio(backend)),
    );
    expect(find.byKey(const Key('vch_mock_banner')), findsNothing);
    expect(find.text('Shopee đang bận'), findsOneWidget);
    fail = false;
    await tapVisible(tester, find.text('Thử lại'));
    expect(find.text('Chưa có voucher Shopee nào.'), findsOneWidget);
  });

  testWidgets('M-80 và form vừa 360dp, chữ 130%', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, tallView: false);
    expect(tester.takeException(), isNull);
    await tapVisible(tester, find.byKey(const Key('vch_create')));
    expect(tester.takeException(), isNull);
  });
}

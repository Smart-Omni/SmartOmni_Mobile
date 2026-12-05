import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/features/loyalty/domain/loyalty_rules.dart';
import 'package:smartomni_mobile/features/loyalty/presentation/loyalty_providers.dart';
import 'package:smartomni_mobile/features/loyalty/presentation/loyalty_screen.dart';

import '../helpers/test_app.dart';

Future<void> _openLoyalty(WidgetTester tester, {bool tall = true}) async {
  await loginAs(
    tester,
    'customer@demo.vn',
    tallView: tall,
    overrides: [rewardPollIntervalProvider.overrideWithValue(Duration.zero)],
  );
  await tester.tap(find.text('Điểm & hạng'));
  await tester.pumpAndSettle();
  expect(find.byType(LoyaltyScreen), findsOneWidget);
}

String _richText(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).textSpan!.toPlainText();

void main() {
  testWidgets('C-20 Shop Demo (mock): thẻ hạng, thanh mốc Shopee, nhận '
      'voucher -> đang tạo -> có mã, Sao chép', (tester) async {
    await _openLoyalty(tester);

    expect(
      tester
          .widget<SoShopSwitcher>(find.byKey(const Key('shop_switcher')))
          .name,
      'Shop Demo',
    );
    expect(find.byType(SoMockBanner), findsOneWidget);

    // Thẻ hạng: khớp số điểm ở C-00; mặc định sàn đầu tiên có mốc (Shopee).
    final tier = find.byKey(const Key('tier_card'));
    expect(tier, findsOneWidget);
    // Bản 3: thẻ hạng là thẻ trắng đặc, không phải kính.
    expect(
      find.descendant(of: tier, matching: find.byType(SoGlass)),
      findsNothing,
    );
    expect(tester.widget(tier), isA<Container>());
    expect(find.text('620'), findsOneWidget);
    expect(
      tester.widget<SoTierBadge>(find.byType(SoTierBadge)).tier,
      LoyaltyTier.gold,
    );
    expect(
      _richText(tester, 'tier_next'),
      'Còn 380 điểm để lên Platinum ở Shopee.',
    );
    expect(find.textContaining('Platinum · 1.000 · −20%'), findsOneWidget);
    // Trình đọc màn hình: một câu tóm tắt cả thanh.
    final bar = tester.widget<Semantics>(
      find.byKey(const Key('milestone_progress')),
    );
    expect(bar.properties.label, contains('620 trên 1.500 điểm'));
    expect(bar.properties.label, contains('Gold 500 điểm, giảm 10%, đã đạt'));
    expect(bar.properties.value, '41%');

    // Gold đủ điểm: "Nhận voucher"; Platinum chưa đủ.
    expect(find.byKey(const Key('milestone_locked_102')), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('claim_reward_101')));
    // BE phát mã bất đồng bộ: đọc lại tới khi có mã.
    expect(find.byKey(const Key('claim_reward_101')), findsNothing);
    expect(find.byKey(const Key('copy_SO101X7')), findsOneWidget);

    // Giả lập clipboard của nền tảng.
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tapVisible(tester, find.byKey(const Key('copy_SO101X7')));
    expect(copied, 'SO101X7');
    expect(find.text('Đã sao chép SO101X7'), findsOneWidget);
    // Nhận voucher không trừ điểm.
    expect(find.text('620'), findsOneWidget);

    // "Voucher đã nhận": mã vừa nhận và mã của mốc shop đã đóng.
    expect(find.byKey(const Key('voucher_copy_SO101X7')), findsOneWidget);
    expect(find.byKey(const Key('voucher_copy_SOTRIAN15')), findsOneWidget);
    expect(find.text('Tri ân 11/11'), findsOneWidget);

    // TikTok Shop: Gold đủ điểm nhưng đã hết voucher.
    await tester.tap(find.text('TikTok Shop'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('milestone_soldout_201')), findsOneWidget);
    expect(find.text('Đã hết voucher'), findsOneWidget);
    expect(find.byKey(const Key('claim_reward_201')), findsNothing);

    // Lịch sử: mới nhất trước; số điểm nằm trọn trong thẻ (không bị cắt).
    final row = find.byKey(const Key('history_240905SHOP11'));
    final points = find.descendant(of: row, matching: find.text('+520'));
    expect(points, findsOneWidget);
    expect(
      tester.getRect(points).right,
      lessThanOrEqualTo(tester.getRect(row).right - SoSpace.s16 + 0.5),
    );
    expect(
      tester.getRect(row).top,
      lessThan(
        tester.getRect(find.byKey(const Key('history_240815SHOP09'))).top,
      ),
    );
  });

  testWidgets('C-20 đổi sang Hoa Mộc: điểm, mốc, lịch sử theo cửa hàng; sàn '
      'chưa đặt mốc', (tester) async {
    await _openLoyalty(tester);
    await tester.tap(find.byKey(const Key('shop_switcher')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shop_2')));
    await tester.pumpAndSettle();

    expect(find.text('120'), findsOneWidget);
    expect(
      tester.widget<SoTierBadge>(find.byType(SoTierBadge)).tier,
      LoyaltyTier.standard,
    );
    expect(find.byKey(const Key('milestone_locked_301')), findsOneWidget);
    expect(find.byKey(const Key('history_240930HM0007')), findsOneWidget);
    expect(find.byKey(const Key('history_240905SHOP11')), findsNothing);

    await tester.tap(find.text('TikTok Shop'));
    await tester.pumpAndSettle();
    expect(find.text('Cửa hàng chưa đặt mốc cho sàn này.'), findsOneWidget);
    expect(find.byKey(const Key('milestone_301')), findsNothing);
  });

  testWidgets('C-20 vừa bề rộng 360dp, chữ phóng 1.3', (tester) async {
    useNarrowPhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openLoyalty(tester, tall: false);
    expect(tester.takeException(), isNull);
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

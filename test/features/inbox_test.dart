import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smartomni_mobile/app/router/routes.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/features/inbox/data/inbox_mock_repository.dart';
import 'package:smartomni_mobile/features/inbox/domain/inbox.dart';
import 'package:smartomni_mobile/features/inbox/presentation/inbox_providers.dart';
import 'package:smartomni_mobile/features/order_hub/domain/hub_order.dart';
import 'package:smartomni_mobile/features/order_hub/presentation/hub_order_detail_screen.dart';
import 'package:smartomni_mobile/features/inbox/presentation/conversation_screen.dart';
import 'package:smartomni_mobile/features/inbox/presentation/inbox_screen.dart';

import '../helpers/test_app.dart';

final _now = DateTime(2026, 10, 21, 14, 30);

Conversation _conv({
  ConversationKind kind = ConversationKind.normal,
  bool awaitingReply = false,
  bool resolved = false,
  Platform platform = Platform.shopee,
}) => Conversation(
  id: 1,
  platform: platform,
  customerName: 'Khách',
  lastMessage: 'Tin',
  lastMessageAt: _now,
  kind: kind,
  awaitingReply: awaitingReply,
  resolved: resolved,
);

/// Gửi tin luôn lỗi, để thử trạng thái "chưa rõ".
class _FailingSendRepository extends InboxMockRepository {
  _FailingSendRepository() : super(clock: () => _now);

  @override
  Future<Message> sendMessage(int conversationId, String text) async =>
      throw const ApiException(type: ApiErrorType.timeout, message: 'Hết giờ');
}

/// Gắn đơn luôn lỗi, để thử báo lỗi trong sheet.
class _FailingAttachRepository extends InboxMockRepository {
  _FailingAttachRepository() : super(clock: () => _now);

  @override
  Future<void> attachOrder(int conversationId, HubOrder order) async =>
      throw const ApiException(
        type: ApiErrorType.server,
        message: 'Sàn đang bận, thử lại sau.',
      );
}

Future<void> _openInbox(
  WidgetTester tester, {
  bool failAttach = false,
  bool failSend = false,
}) async {
  await loginAs(
    tester,
    'staff@demo.vn',
    tallView: true,
    overrides: [
      clockProvider.overrideWithValue(() => _now),
      if (failAttach)
        inboxRepositoryProvider.overrideWithValue(_FailingAttachRepository()),
      if (failSend)
        inboxRepositoryProvider.overrideWithValue(_FailingSendRepository()),
    ],
  );
  await tester.tap(find.byKey(const Key('nav_more')));
  await tester.pumpAndSettle();
  // M-50: số hội thoại chưa đọc cạnh "Hộp thư CSKH".
  expect(
    tester.widget<Text>(find.byKey(const Key('menu_inbox_unread'))).data,
    '2',
  );
  await tapVisible(tester, find.byKey(const Key('menu_inbox')));
}

void main() {
  group('inboxTagOf: một nhãn theo ưu tiên', () {
    test('Đã giải quyết thắng mọi nhãn', () {
      expect(
        inboxTagOf(
          _conv(
            kind: ConversationKind.complaint,
            awaitingReply: true,
            resolved: true,
          ),
        ),
        InboxTag.resolved,
      );
    });

    test('Khiếu nại chưa trả lời vẫn là Khiếu nại', () {
      expect(
        inboxTagOf(
          _conv(kind: ConversationKind.complaint, awaitingReply: true),
        ),
        InboxTag.complaint,
      );
    });

    test('Cần kiểm tra trước Chưa trả lời', () {
      expect(
        inboxTagOf(
          _conv(kind: ConversationKind.needsReview, awaitingReply: true),
        ),
        InboxTag.needsReview,
      );
      expect(inboxTagOf(_conv(awaitingReply: true)), InboxTag.awaitingReply);
    });

    test('bình thường đã trả lời: không nhãn', () {
      expect(inboxTagOf(_conv()), isNull);
    });
  });

  test('InboxFilter: Chưa trả lời bỏ hội thoại đã giải quyết', () {
    expect(
      InboxFilter.awaitingReply.matches(
        _conv(kind: ConversationKind.complaint, awaitingReply: true),
      ),
      isTrue,
    );
    expect(
      InboxFilter.awaitingReply.matches(
        _conv(awaitingReply: true, resolved: true),
      ),
      isFalse,
    );
    expect(
      InboxFilter.complaint.matches(
        _conv(kind: ConversationKind.complaint, resolved: true),
      ),
      isTrue,
    );
    expect(
      InboxFilter.tiktokShop.matches(_conv(platform: Platform.tiktokShop)),
      isTrue,
    );
    expect(
      InboxFilter.shopee.matches(_conv(platform: Platform.tiktokShop)),
      isFalse,
    );
  });

  test('inboxTimeLabel: hôm nay giờ, hôm qua, cũ hơn ngày/tháng', () {
    expect(inboxTimeLabel(DateTime(2026, 10, 21, 9, 5), now: _now), '09:05');
    expect(
      inboxTimeLabel(DateTime(2026, 10, 20, 23, 59), now: _now),
      'Hôm qua',
    );
    expect(inboxTimeLabel(DateTime(2026, 10, 3, 8), now: _now), '03/10');
  });

  testWidgets('M-50 hiện số chưa đọc, mở M-60 có dữ liệu mẫu', (tester) async {
    await _openInbox(tester);

    expect(find.byType(InboxScreen), findsOneWidget);
    expect(find.byType(SoMockBanner), findsOneWidget);
    expect(find.text('Nguyễn Văn A'), findsOneWidget);
    expect(find.byKey(const Key('unread_dot')), findsNWidgets(2));
    expect(
      tester
          .widget<SoStatusTag>(find.byKey(const Key('conversation_tag_1')))
          .label,
      'Khiếu nại',
    );
    expect(find.byKey(const Key('conversation_tag_4')), findsNothing);
  });

  testWidgets('chip lọc Khiếu nại / Chưa trả lời / sàn', (tester) async {
    await _openInbox(tester);
    // Hàng chip cuộn ngang: cuộn chip vào khung rồi mới chạm.
    Future<void> tapChip(String key) async {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    await tapChip('inbox_filter_complaint');
    expect(find.byKey(const Key('conversation_1')), findsOneWidget);
    expect(find.byKey(const Key('conversation_2')), findsNothing);

    await tapChip('inbox_filter_awaitingReply');
    expect(find.byKey(const Key('conversation_2')), findsOneWidget);
    expect(find.byKey(const Key('conversation_6')), findsNothing);

    await tapChip('inbox_filter_tiktokShop');
    expect(find.byKey(const Key('conversation_1')), findsNothing);
    expect(find.byKey(const Key('conversation_5')), findsOneWidget);
  });

  testWidgets('M-60 vừa bề rộng 360dp', (tester) async {
    useNarrowPhone(tester);
    await loginAs(tester, 'staff@demo.vn');
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('menu_inbox')));
    expect(tester.takeException(), isNull);
  });

  test('responseDueLabel: hôm nay, ngày khác, quá hạn', () {
    expect(
      responseDueLabel(DateTime(2026, 10, 21, 16, 30), now: _now),
      'Khiếu nại · phản hồi trước 16:30',
    );
    expect(
      responseDueLabel(DateTime(2026, 10, 22, 9), now: _now),
      'Khiếu nại · phản hồi trước 09:00 22/10',
    );
    expect(
      responseDueLabel(DateTime(2026, 10, 21, 12), now: _now),
      'Khiếu nại · đã quá hạn phản hồi (12:00)',
    );
    expect(
      responseDueLabel(DateTime(2026, 10, 20, 23), now: _now),
      'Khiếu nại · đã quá hạn phản hồi (23:00 20/10)',
    );
  });

  testWidgets('M-61 khiếu nại: banner hạn, thẻ đơn, trạng thái tin, gửi tin', (
    tester,
  ) async {
    await _openInbox(tester);
    await tapVisible(tester, find.byKey(const Key('conversation_1')));

    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(find.byType(SoMockBanner), findsOneWidget);
    expect(find.text('Khiếu nại · phản hồi trước 16:30'), findsOneWidget);
    expect(find.text('2612060001SPE'), findsOneWidget);
    expect(find.text('Không xem được nội dung này'), findsOneWidget);
    expect(
      find.text('Chưa rõ đã gửi chưa · đối soát trước khi gửi lại'),
      findsOneWidget,
    );
    expect(find.text('Lan'), findsNothing);
    expect(find.textContaining('Lan · '), findsOneWidget);

    // Nút gửi khóa khi ô trống.
    final send = find.byKey(const Key('composer_send'));
    expect(tester.widget<IconButton>(send).onPressed, isNull);
    await tester.enterText(
      find.byKey(const Key('composer_input')),
      'Dạ shop đổi áo mới cho anh ạ',
    );
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.text('Dạ shop đổi áo mới cho anh ạ'), findsOneWidget);
    expect(find.text('Bạn · 14:30 · Đã gửi'), findsOneWidget);

    // Nút ảnh chưa có: báo sắp có.
    await tester.tap(find.byKey(const Key('composer_photo')));
    await tester.pump();
    expect(find.text('Gửi ảnh sắp có'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));

    // Chạm thẻ đơn → chi tiết đơn của Trung tâm đơn hàng.
    await tapVisible(tester, find.byKey(const Key('conversation_order')));
    expect(find.byType(HubOrderDetailScreen), findsOneWidget);
  });

  testWidgets(
    'thẻ đơn mở chi tiết đơn của Trung tâm đơn hàng; Chuẩn bị '
    'hàng ở đó thì thẻ trong hội thoại thấy ngay (dùng chung danh sách đơn)',
    (tester) async {
      await _openInbox(tester);
      await tapVisible(tester, find.byKey(const Key('conversation_1')));
      final card = find.byKey(const Key('conversation_order'));
      expect(
        find.descendant(of: card, matching: find.text('2612060001SPE')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Chờ chuẩn bị')),
        findsOneWidget,
      );

      await tapVisible(tester, card);
      expect(find.byType(HubOrderDetailScreen), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('hub_prepare')));
      await tapVisible(tester, find.byKey(const Key('ship_branch_201')));
      await tapVisible(tester, find.byKey(const Key('ship_submit')));
      await tester.tap(find.byKey(const Key('so_app_bar_leading')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: card,
          matching: find.text('Đã chuẩn bị · Chờ bàn giao'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('M-61 thường: không banner, chưa gắn đơn có Tìm đơn', (
    tester,
  ) async {
    await _openInbox(tester);
    await tapVisible(tester, find.byKey(const Key('conversation_2')));

    expect(find.byKey(const Key('conversation_deadline')), findsNothing);
    expect(find.byKey(const Key('conversation_no_order')), findsOneWidget);
    expect(find.byKey(const Key('conversation_find_order')), findsOneWidget);
  });

  testWidgets('mở hội thoại thì đã đọc; Đã giải quyết bỏ banner và nút', (
    tester,
  ) async {
    await _openInbox(tester);
    await tapVisible(tester, find.byKey(const Key('conversation_1')));

    await tester.tap(find.byKey(const Key('conversation_resolve')));
    await tester.pumpAndSettle();
    expect(find.text('Đã đánh dấu đã giải quyết'), findsOneWidget);
    expect(find.byKey(const Key('conversation_deadline')), findsNothing);
    expect(find.byKey(const Key('conversation_resolve')), findsNothing);

    await tester.tap(find.byKey(const Key('so_app_bar_leading')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('unread_dot')), findsOneWidget);
    expect(
      tester
          .widget<SoStatusTag>(find.byKey(const Key('conversation_tag_1')))
          .label,
      'Đã giải quyết',
    );
  });

  testWidgets('M-61 vừa bề rộng 360dp', (tester) async {
    useNarrowPhone(tester);
    await loginAs(tester, 'staff@demo.vn');
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('menu_inbox')));
    await tapVisible(tester, find.byKey(const Key('conversation_1')));
    expect(tester.takeException(), isNull);
    await tapVisible(
      tester,
      find.byKey(const Key('conversation_change_order')),
    );
    expect(tester.takeException(), isNull);
  });

  test('gắn đơn: chỉ cùng sàn; ô mã khớp một phần, không phân biệt hoa', () {
    final o = HubOrder(
      id: '241014ABCD12',
      platform: Platform.shopee,
      rawStatus: 'READY_TO_SHIP',
      createdAt: _now,
      updatedAt: _now,
      totalAmount: 0,
    );
    expect(canAttachOrder(_conv(), o), isTrue);
    expect(canAttachOrder(_conv(platform: Platform.tiktokShop), o), isFalse);
    expect(orderCodeMatches(o, ' abcd '), isTrue);
    expect(orderCodeMatches(o, ''), isTrue);
    expect(orderCodeMatches(o, 'XYZ'), isFalse);
  });

  testWidgets('sheet gắn đơn: Tìm đơn → lọc mã, chọn, Gắn đơn', (tester) async {
    await _openInbox(tester);
    await tapVisible(tester, find.byKey(const Key('conversation_2')));
    await tapVisible(tester, find.byKey(const Key('conversation_find_order')));

    expect(find.text('Gắn đơn vào hội thoại'), findsOneWidget);
    // Hội thoại TikTok Shop: chỉ đơn TikTok Shop.
    expect(
      find.byKey(const Key('attach_order_577001234567890001')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('attach_order_2612060001SPE')), findsNothing);
    SoButton submit() =>
        tester.widget<SoButton>(find.byKey(const Key('attach_submit')));
    expect(submit().onPressed, isNull);

    await tester.enterText(find.byKey(const Key('attach_code')), 'zzz');
    await tester.pump();
    expect(find.byKey(const Key('attach_empty')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('attach_code')), '890003');
    await tester.pump();
    expect(
      find.byKey(const Key('attach_order_577001234567890001')),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('attach_order_577001234567890003')));
    await tester.pump();
    expect(
      tester
          .widget<SoOrderRow>(
            find.byKey(const Key('attach_order_577001234567890003')),
          )
          .selected,
      isTrue,
    );
    await tester.tap(find.byKey(const Key('attach_submit')));
    await tester.pumpAndSettle();

    expect(find.text('Gắn đơn vào hội thoại'), findsNothing);
    expect(find.text('Đã gắn đơn 577001234567890003'), findsOneWidget);
    expect(find.byKey(const Key('conversation_order')), findsOneWidget);
    expect(find.text('577001234567890003'), findsOneWidget);
  });

  testWidgets('sheet từ Đổi: chọn sẵn đơn đang gắn, Gắn đơn khóa', (
    tester,
  ) async {
    await _openInbox(tester);
    await tapVisible(tester, find.byKey(const Key('conversation_1')));
    await tapVisible(
      tester,
      find.byKey(const Key('conversation_change_order')),
    );

    expect(
      tester
          .widget<SoOrderRow>(
            find.byKey(const Key('attach_order_2612060001SPE')),
          )
          .selected,
      isTrue,
    );
    expect(
      tester.widget<SoButton>(find.byKey(const Key('attach_submit'))).onPressed,
      isNull,
    );
  });

  testWidgets('gắn đơn lỗi: báo trong sheet, sheet vẫn mở', (tester) async {
    await _openInbox(tester, failAttach: true);
    await tapVisible(tester, find.byKey(const Key('conversation_2')));
    await tapVisible(tester, find.byKey(const Key('conversation_find_order')));

    await tester.tap(find.byKey(const Key('attach_order_577001234567890003')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('attach_submit')));
    await tester.pumpAndSettle();

    expect(find.text('Gắn đơn vào hội thoại'), findsOneWidget);
    expect(find.byKey(const Key('attach_error')), findsOneWidget);
    expect(find.text('Sàn đang bận, thử lại sau.'), findsOneWidget);

    // Chọn đơn khác thì lỗi cũ mất.
    await tester.tap(find.byKey(const Key('attach_order_577001234567890001')));
    await tester.pump();
    expect(find.byKey(const Key('attach_error')), findsNothing);
  });

  testWidgets('gửi lỗi: tin chuyển sang Chưa rõ, mở lại nút gửi', (
    tester,
  ) async {
    await _openInbox(tester, failSend: true);
    await tapVisible(tester, find.byKey(const Key('conversation_2')));

    await tester.enterText(
      find.byKey(const Key('composer_input')),
      'Dạ còn màu đen ạ',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('composer_send')));
    await tester.pumpAndSettle();

    expect(find.text('Dạ còn màu đen ạ'), findsOneWidget);
    expect(
      find.text('Chưa rõ đã gửi chưa · đối soát trước khi gửi lại'),
      findsOneWidget,
    );
    expect(find.text('Bạn · 14:30'), findsOneWidget);
  });

  testWidgets('sheet: đơn đã chọn bị lọc khuất thì không gắn được', (
    tester,
  ) async {
    await _openInbox(tester);
    await tapVisible(tester, find.byKey(const Key('conversation_2')));
    await tapVisible(tester, find.byKey(const Key('conversation_find_order')));

    await tester.tap(find.byKey(const Key('attach_order_577001234567890003')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('attach_code')), '890001');
    await tester.pump();
    expect(
      find.byKey(const Key('attach_order_577001234567890003')),
      findsNothing,
    );
    expect(
      tester.widget<SoButton>(find.byKey(const Key('attach_submit'))).onPressed,
      isNull,
    );
  });

  testWidgets('mở hội thoại không tồn tại: đánh dấu đã đọc không văng lỗi', (
    tester,
  ) async {
    await _openInbox(tester);
    unawaited(
      GoRouter.of(
        tester.element(find.byType(InboxScreen)),
      ).push(Routes.merchantConversation(999)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

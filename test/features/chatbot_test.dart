import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/features/chatbot/domain/chatbot.dart';
import 'package:smartomni_mobile/features/chatbot/presentation/chatbot_screen.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/storefront/data/storefront_repositories.dart';
import 'package:smartomni_mobile/features/storefront/presentation/storefront_screens.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

/// Trợ lý luôn lỗi, để thử câu trả lời dự phòng khi gọi lỗi.
class _FailingChatbot implements ChatbotRepository {
  @override
  Future<ChatReply> ask(String subdomain, String question) async =>
      throw Exception('mất mạng');
}

Future<void> _openChat(WidgetTester tester, {bool fail = false}) async {
  await loginAs(
    tester,
    'customer@demo.vn',
    tallView: true,
    overrides: [
      if (fail) chatbotRepositoryProvider.overrideWithValue(_FailingChatbot()),
    ],
  );
  await tester.tap(find.byKey(const Key('ask_ai')));
  await tester.pumpAndSettle();
}

Future<void> _ask(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('composer_input')), text);
  await tester.pump();
  await tester.tap(find.byKey(const Key('composer_send')));
  await tester.pumpAndSettle();
}

SoChatBubble _bubble(WidgetTester tester, String key) =>
    tester.widget<SoChatBubble>(
      find.descendant(
        of: find.byKey(Key(key)),
        matching: find.byType(SoChatBubble),
      ),
    );

void main() {
  test('isOrderIntent: nhận ra muốn đặt / mua, có dấu hay không', () {
    expect(isOrderIntent('Mình muốn đặt hàng'), isTrue);
    expect(isOrderIntent('MUA 2 cái được không'), isTrue);
    expect(isOrderIntent('thanh toan the nao'), isTrue);
    expect(isOrderIntent('Áo thun còn size L không?'), isFalse);
    // "mua" phải là một từ riêng, không phải một phần từ khác.
    expect(isOrderIntent('mùa hè mặc gì'), isFalse);
    expect(isOrderIntent('mua o dau vay shop'), isTrue);
  });

  testWidgets('C-12: AppBar, nhãn AI, câu chào, không có câu hỏi gợi ý', (
    tester,
  ) async {
    await _openChat(tester);

    expect(find.byType(ChatbotScreen), findsOneWidget);
    expect(find.text('Trợ lý Shop Demo'), findsOneWidget);
    expect(find.text('Tư vấn sản phẩm · không đặt hàng'), findsOneWidget);
    expect(find.byType(SoAiLabel), findsOneWidget);
    expect(find.byType(SoMockBanner), findsOneWidget);
    expect(find.byKey(const Key('chat_greeting')), findsOneWidget);
    expect(find.byType(SoFilterChip), findsNothing);
    expect(find.byKey(const Key('composer_photo')), findsNothing);
  });

  testWidgets('hỏi sản phẩm: trả lời kèm thẻ, chạm thẻ mở C-11', (
    tester,
  ) async {
    await _openChat(tester);
    await _ask(tester, 'Áo thun có màu gì?');

    expect(find.text('Áo thun có màu gì?'), findsOneWidget);
    expect(_bubble(tester, 'chat_reply_1').tone, SoChatTone.normal);
    expect(find.byKey(const Key('chat_product_1')), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('chat_product_1')));
    expect(find.byType(StorefrontProductScreen), findsOneWidget);
  });

  testWidgets('không trả lời được / gọi lỗi: câu dự phòng nền warningTint', (
    tester,
  ) async {
    await _openChat(tester);
    await _ask(tester, 'Shop mở cửa mấy giờ?');
    expect(_bubble(tester, 'chat_reply_1').tone, SoChatTone.fallback);
    expect(find.textContaining('Mình chưa trả lời được'), findsOneWidget);
  });

  testWidgets('gọi lỗi: câu dự phòng "Trợ lý đang bận"', (tester) async {
    await _openChat(tester, fail: true);
    await _ask(tester, 'Áo thun còn không?');
    expect(_bubble(tester, 'chat_reply_1').tone, SoChatTone.fallback);
    expect(find.text('Trợ lý đang bận, bạn thử lại sau nhé.'), findsOneWidget);
  });

  testWidgets('hỏi đặt hàng: nhắc mua trên sàn', (tester) async {
    await _openChat(tester);
    await _ask(tester, 'Mình muốn đặt hàng áo thun');
    expect(find.textContaining('Mình không đặt hàng được'), findsOneWidget);
    expect(find.byKey(const Key('chat_product_1')), findsOneWidget);
  });

  testWidgets('C-12 vừa bề rộng 360dp', (tester) async {
    useNarrowPhone(tester);
    await loginAs(tester, 'customer@demo.vn');
    await tester.tap(find.byKey(const Key('ask_ai')));
    await tester.pumpAndSettle();
    await _ask(tester, 'Áo thun có màu gì?');
    expect(tester.takeException(), isNull);
  });

  group('C-12 khi C-10 dùng BE thật', () {
    setUp(() => MockDelay.enabled = false);

    /// Sản phẩm thật (id 501) của catalog công khai; [fail]: catalog lỗi.
    FakeBackend catalog({bool fail = false}) => FakeBackend((o) async {
      if (fail) return (500, apiError('Internal error'));
      final product = {
        'id': 501,
        'name': 'Áo khoác gió thật',
        'description': null,
        'imageUrl': null,
        'variants': [
          {
            'id': 9001,
            'variantName': 'Size M',
            'offers': [
              {
                'platform': 'shopee',
                'price': 259000,
                'currency': 'VND',
                'available': true,
                'url': 'https://shopee.vn/ao-khoac',
              },
            ],
          },
        ],
      };
      if (o.path == ApiPaths.storefrontProducts('shop-that')) {
        return (
          200,
          ok({
            'content': [product],
            'totalElements': 1,
            'totalPages': 1,
            'number': 0,
            'size': 20,
          }),
        );
      }
      if (o.path == ApiPaths.storefrontProduct('shop-that', 501)) {
        return (200, ok(product));
      }
      return (404, apiError('Product not found in this store'));
    });

    Future<void> openRemote(WidgetTester tester, FakeBackend backend) async {
      await loginAs(
        tester,
        'customer@demo.vn',
        tallView: true,
        overrides: [
          storefrontUseRemoteProvider.overrideWithValue(true),
          storefrontSubdomainProvider.overrideWith((ref) async => 'shop-that'),
          storefrontRepositoryProvider.overrideWithValue(
            StorefrontRemoteRepository(fakeDio(backend)),
          ),
        ],
      );
      await tester.tap(find.byKey(const Key('ask_ai')));
      await tester.pumpAndSettle();
    }

    testWidgets('gợi ý sản phẩm thật từ trang đầu, chạm mở đúng C-11', (
      tester,
    ) async {
      final backend = catalog();
      await openRemote(tester, backend);
      await _ask(tester, 'Có áo khoác không?');

      expect(find.byKey(const Key('chat_product_501')), findsOneWidget);
      expect(find.text('Áo khoác gió thật'), findsOneWidget);
      // Không lẫn sản phẩm mẫu.
      expect(find.byKey(const Key('chat_product_1')), findsNothing);
      final list = backend.requests.lastWhere(
        (r) => r.path == ApiPaths.storefrontProducts('shop-that'),
      );
      expect(list.queryParameters['page'], 0);

      await tester.tap(find.byKey(const Key('chat_product_501')));
      await tester.pumpAndSettle();
      expect(find.byType(StorefrontProductScreen), findsOneWidget);
      expect(
        backend.requests.map((r) => r.path),
        contains(ApiPaths.storefrontProduct('shop-that', 501)),
      );
      expect(find.text('Áo khoác gió thật'), findsOneWidget);
    });

    testWidgets('catalog lỗi: không có thẻ gợi ý, không hiện sản phẩm mẫu', (
      tester,
    ) async {
      await openRemote(tester, catalog(fail: true));
      await _ask(tester, 'Áo thun có màu gì?');

      expect(find.text('Áo thun có màu gì?'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('chat_product_'),
        ),
        findsNothing,
      );
      // Vẫn trả lời (dự phòng), không văng lỗi.
      expect(find.byKey(const Key('chat_reply_1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/features/chatbot/data/chatbot_remote_repository.dart';
import 'package:smartomni_mobile/features/chatbot/domain/chatbot.dart';
import 'package:smartomni_mobile/features/chatbot/presentation/chatbot_screen.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/storefront/data/storefront_repositories.dart';
import 'package:smartomni_mobile/features/storefront/presentation/storefront_screens.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

/// Trợ lý lỗi [failures] lần đầu rồi trả lời bình thường.
class _FailingChatbot implements ChatbotRepository {
  int failures = 1;
  var calls = 0;

  @override
  Future<ChatReply> ask(
    String subdomain,
    String question, {
    int? productId,
    int? variantId,
  }) async {
    calls++;
    if (failures > 0) {
      failures--;
      throw Exception('mất mạng');
    }
    return ChatReply(text: 'Trả lời: $question');
  }
}

Future<void> _openChat(WidgetTester tester, {ChatbotRepository? repo}) async {
  await loginAs(
    tester,
    'customer@demo.vn',
    tallView: true,
    overrides: [
      if (repo != null) chatbotRepositoryProvider.overrideWithValue(repo),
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

  testWidgets('ngoài phạm vi: vẫn hiện câu trả lời, kèm chú thích nhỏ', (
    tester,
  ) async {
    await _openChat(tester);
    await _ask(tester, 'Shop mở cửa mấy giờ?');
    expect(_bubble(tester, 'chat_reply_1').tone, SoChatTone.normal);
    expect(find.textContaining('Mình chưa trả lời được'), findsOneWidget);
    expect(find.byKey(const Key('chat_out_of_scope_1')), findsOneWidget);
    expect(find.text('Trợ lý chỉ trả lời về cửa hàng này'), findsOneWidget);
  });

  testWidgets('gọi lỗi: tin lỗi trong khung chat + Thử lại hỏi lại đúng câu', (
    tester,
  ) async {
    final repo = _FailingChatbot();
    await _openChat(tester, repo: repo);
    await _ask(tester, 'Áo thun còn không?');
    expect(_bubble(tester, 'chat_failed_1').tone, SoChatTone.fallback);
    expect(find.text('Trợ lý đang bận, bạn thử lại sau nhé.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('chat_retry_1')));
    await tester.pumpAndSettle();
    expect(repo.calls, 2);
    expect(find.byKey(const Key('chat_failed_1')), findsNothing);
    expect(find.text('Trả lời: Áo thun còn không?'), findsOneWidget);
    // Câu hỏi không bị lặp.
    expect(find.text('Áo thun còn không?'), findsOneWidget);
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

  group('C-12 nối API chat thật', () {
    setUp(() => MockDelay.enabled = false);

    const product = {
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
        {
          'id': 9002,
          'variantName': 'Size L',
          'offers': [
            {
              'platform': 'shopee',
              'price': 269000,
              'currency': 'VND',
              'available': true,
              'url': 'https://shopee.vn/ao-khoac',
            },
          ],
        },
      ],
    };

    /// Catalog công khai + API chat. [chat] trả `(status, body)` cho mỗi
    /// câu hỏi; [gate] giữ câu trả lời tới khi complete.
    FakeBackend backend(
      Future<(int, Object?)> Function(Map<String, dynamic> body) chat, {
      Completer<void>? gate,
    }) => FakeBackend((o) async {
      if (o.path == ApiPaths.storefrontChat('shop-that')) {
        await gate?.future;
        return chat(o.data as Map<String, dynamic>);
      }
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
      return (404, apiError('Not found'));
    });

    Future<void> login(WidgetTester tester, FakeBackend b) => loginAs(
      tester,
      'customer@demo.vn',
      tallView: true,
      overrides: [
        storefrontUseRemoteProvider.overrideWithValue(true),
        storefrontSubdomainProvider.overrideWith((ref) async => 'shop-that'),
        storefrontRepositoryProvider.overrideWithValue(
          StorefrontRemoteRepository(fakeDio(b)),
        ),
        chatbotUseRemoteProvider.overrideWithValue(true),
        chatbotRepositoryProvider.overrideWithValue(
          ChatbotRemoteRepository(fakeDio(b)),
        ),
      ],
    );

    test('repository: 200 → reply/inScope/productName; 429 → '
        'ChatRateLimited; đường dẫn công khai', () async {
      var status = 200;
      Object? body = ok({
        'reply': ' Còn size M ạ. ',
        'inScope': true,
        'productName': 'Áo khoác',
      });
      final b = FakeBackend((o) async => (status, body));
      final repo = ChatbotRemoteRepository(fakeDio(b));

      final r = await repo.ask('shop-that', ' còn size M? ', productId: 501);
      expect(
        b.requests.last.path,
        '/api/v1/ai/public/storefront/shop-that/chat',
      );
      expect(ApiPaths.isPublic(b.requests.last.path), isTrue);
      expect(b.requests.last.data, {
        'message': 'còn size M?',
        'productId': 501,
      });
      expect(r.text, 'Còn size M ạ.');
      expect(r.inScope, isTrue);
      expect(r.productName, 'Áo khoác');

      body = ok({'reply': 'Ngoài phạm vi', 'inScope': false});
      final out = await repo.ask('shop-that', 'thời tiết?');
      expect(out.inScope, isFalse);
      expect(out.productName, isNull);
      expect(b.requests.last.data, {'message': 'thời tiết?'});

      status = 429;
      body = apiError('Too many requests');
      await expectLater(
        repo.ask('shop-that', 'a'),
        throwsA(isA<ChatRateLimited>()),
      );
      status = 400;
      body = apiError('Câu hỏi quá dài (tối đa 1000 ký tự).');
      await expectLater(
        repo.ask('shop-that', 'a'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Câu hỏi quá dài (tối đa 1000 ký tự).',
          ),
        ),
      );
    });

    testWidgets('gửi/nhận: đang chờ hiện "Đang trả lời…" và khóa ô gửi; '
        'không có banner mẫu', (tester) async {
      final gate = Completer<void>();
      final b = backend(
        (_) async => (200, ok({'reply': 'Shop có áo khoác.', 'inScope': true})),
        gate: gate,
      );
      await login(tester, b);
      await tester.tap(find.byKey(const Key('ask_ai')));
      await tester.pumpAndSettle();
      expect(find.byType(SoMockBanner), findsNothing);

      await tester.enterText(find.byKey(const Key('composer_input')), 'Có áo?');
      await tester.pump();
      await tester.tap(find.byKey(const Key('composer_send')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('chat_typing')), findsOneWidget);
      expect(find.text('Đang trả lời…'), findsOneWidget);
      expect(
        tester.widget<SoChatComposer>(find.byType(SoChatComposer)).sending,
        isTrue,
      );

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat_typing')), findsNothing);
      expect(find.text('Shop có áo khoác.'), findsOneWidget);
      expect(
        tester.widget<SoChatComposer>(find.byType(SoChatComposer)).sending,
        isFalse,
      );
      // Không còn gợi ý mẫu: BE không trả productName thì không có thẻ.
      expect(find.byKey(const Key('chat_product_501')), findsNothing);
    });

    testWidgets('mở từ C-11: gửi productId + variantId; productName trùng '
        'sản phẩm thì hiện thẻ, chạm mở C-11', (tester) async {
      Map<String, dynamic>? sent;
      final b = backend((body) async {
        sent = body;
        return (
          200,
          ok({
            'reply': 'Size L còn hàng.',
            'inScope': true,
            'productName': 'Áo khoác gió thật',
          }),
        );
      });
      await login(tester, b);
      await tapVisible(tester, find.byKey(const Key('storefront_product_501')));
      await tapVisible(tester, find.byKey(const Key('variant_9002')));
      await tapVisible(tester, find.byKey(const Key('product_ask_ai')));
      expect(find.byType(ChatbotScreen), findsOneWidget);
      expect(
        find.text('Bạn muốn hỏi gì về Áo khoác gió thật?'),
        findsOneWidget,
      );

      await _ask(tester, 'Size L còn không?');
      expect(sent, {
        'message': 'Size L còn không?',
        'productId': 501,
        'variantId': 9002,
      });
      expect(find.text('Size L còn hàng.'), findsOneWidget);
      final card = find.byKey(const Key('chat_product_501'));
      expect(card, findsOneWidget);
      await tapVisible(tester, card);
      expect(find.byType(StorefrontProductScreen), findsWidgets);
    });

    testWidgets('mở từ C-10: productName trùng tên sản phẩm đã tải thì hiện '
        'thẻ; khác tên thì không', (tester) async {
      var name = 'ÁO KHOÁC GIÓ THẬT';
      final b = backend(
        (_) async =>
            (200, ok({'reply': 'Có ạ.', 'inScope': true, 'productName': name})),
      );
      await login(tester, b);
      await tester.tap(find.byKey(const Key('ask_ai')));
      await tester.pumpAndSettle();
      await _ask(tester, 'Áo khoác?');
      expect(find.byKey(const Key('chat_product_501')), findsOneWidget);

      name = 'Quần không có';
      await _ask(tester, 'Quần?');
      expect(find.byKey(const Key('chat_reply_3')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('chat_reply_3')),
          matching: find.byKey(const Key('chat_product_501')),
        ),
        findsNothing,
      );
    });

    testWidgets('inScope=false: hiện reply kèm chú thích; 429: tin lỗi + Thử '
        'lại', (tester) async {
      var calls = 0;
      final b = backend((_) async {
        calls++;
        return switch (calls) {
          1 => (
            200,
            ok({'reply': 'Mình chỉ hỗ trợ về shop.', 'inScope': false}),
          ),
          2 => (429, apiError('Too many requests')),
          _ => (200, ok({'reply': 'Giờ thì được.', 'inScope': true})),
        };
      });
      await login(tester, b);
      await tester.tap(find.byKey(const Key('ask_ai')));
      await tester.pumpAndSettle();

      await _ask(tester, 'Thời tiết?');
      expect(find.text('Mình chỉ hỗ trợ về shop.'), findsOneWidget);
      expect(find.byKey(const Key('chat_out_of_scope_1')), findsOneWidget);

      await _ask(tester, 'Áo còn không?');
      expect(find.byKey(const Key('chat_failed_3')), findsOneWidget);
      expect(
        find.text('Bạn hỏi hơi nhanh, thử lại sau ít phút'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('chat_retry_3')));
      await tester.pumpAndSettle();
      expect(calls, 3);
      expect(find.text('Giờ thì được.'), findsOneWidget);
      expect(find.byKey(const Key('chat_failed_3')), findsNothing);
    });

    testWidgets('mất mạng: tin lỗi trong khung chat', (tester) async {
      final b = backend((_) async => throw Exception('x'));
      await login(tester, b);
      await tester.tap(find.byKey(const Key('ask_ai')));
      await tester.pumpAndSettle();
      await _ask(tester, 'Áo?');
      expect(find.byKey(const Key('chat_failed_1')), findsOneWidget);
      expect(find.byKey(const Key('chat_retry_1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

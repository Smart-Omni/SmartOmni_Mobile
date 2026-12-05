import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../customer_shop/domain/customer_shop.dart';
import '../../customer_shop/presentation/customer_shop_providers.dart';
import '../../customer_shop/presentation/no_shop_state.dart';
import '../../storefront/domain/storefront_repository.dart';
import '../../storefront/presentation/storefront_screens.dart';
import '../data/chatbot_mock_repository.dart';
import '../data/chatbot_remote_repository.dart';
import '../domain/chatbot.dart';
import '../../../l10n/l10n.dart';

/// `false`: trợ lý mẫu, màn hiện `SoMockBanner`.
final chatbotUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.chatbot),
);

final chatbotRepositoryProvider = Provider<ChatbotRepository>(
  (ref) => ref.watch(chatbotUseRemoteProvider)
      ? ChatbotRemoteRepository(ref.watch(dioProvider))
      : ChatbotMockRepository(ref.watch(storefrontRepositoryProvider)),
);

/// Một dòng trong khung chat.
sealed class _Entry {
  const _Entry();
}

/// Câu hỏi của khách.
class _Question extends _Entry {
  const _Question(this.text);
  final String text;
}

/// Đang chờ trợ lý trả lời.
class _Pending extends _Entry {
  const _Pending();
}

/// Câu trả lời, kèm thẻ sản phẩm (đã tìm lúc nhận).
class _Answer extends _Entry {
  const _Answer(this.reply, this.products);
  final ChatReply reply;
  final List<StorefrontProduct> products;
}

/// Hỏi lỗi (429, mạng…): hiện lỗi + "Thử lại" câu [question].
class _Failed extends _Entry {
  const _Failed(this.question, this.error);
  final String question;
  final Object error;
}

/// C-12 Trợ lý cửa hàng (DESIGN.md mục 8b): tư vấn sản phẩm của cửa hàng
/// đang xem, không đặt hàng. Mở từ C-11 thì hỏi kèm [productId] /
/// [variantId]. Lịch sử chỉ giữ trong lúc mở màn (không lưu máy).
class ChatbotScreen extends ConsumerStatefulWidget {
  const ChatbotScreen({super.key, this.productId, this.variantId});

  final int? productId;
  final int? variantId;

  @override
  ConsumerState<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends ConsumerState<ChatbotScreen> {
  final _scroll = ScrollController();
  final _input = TextEditingController();
  final List<_Entry> _entries = [];

  bool get _waiting => _entries.isNotEmpty && _entries.last is _Pending;

  @override
  void dispose() {
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _send(CustomerShop shop) {
    final text = _input.text.trim();
    if (text.isEmpty || _waiting) return;
    if (text.length > chatMessageMax) {
      showSoToast(context, context.l10n.chatTooLong(chatMessageMax));
      return;
    }
    setState(() {
      _entries.add(_Question(text));
      _input.clear();
    });
    unawaited(_ask(shop, text));
  }

  /// Gửi [question]; lỗi thì thay dòng chờ bằng [_Failed] để thử lại.
  Future<void> _ask(CustomerShop shop, String question) async {
    setState(() => _entries.add(const _Pending()));
    _scrollToEnd();
    _Entry result;
    try {
      final subdomain =
          await ref.read(storefrontSubdomainProvider.future) ??
          shop.code.toLowerCase();
      final reply = await ref
          .read(chatbotRepositoryProvider)
          .ask(
            subdomain,
            question,
            productId: widget.productId,
            variantId: widget.variantId,
          );
      result = _Answer(reply, _productsFor(reply));
    } catch (e) {
      result = _Failed(question, e);
    }
    if (!mounted) return;
    setState(() => _entries.last = result);
    _scrollToEnd();
  }

  void _retry(CustomerShop shop, int index) {
    if (_waiting) return;
    final failed = _entries[index];
    if (failed is! _Failed) return;
    setState(() => _entries.removeAt(index));
    unawaited(_ask(shop, failed.question));
  }

  /// Thẻ sản phẩm cho câu trả lời: gợi ý của trợ lý mẫu; BE thật thì tìm
  /// sản phẩm trùng [ChatReply.productName] (sản phẩm đang hỏi ở C-11, hoặc
  /// trong các trang C-10 đã tải).
  List<StorefrontProduct> _productsFor(ChatReply reply) {
    if (reply.products.isNotEmpty) return reply.products;
    final name = reply.productName;
    if (name == null) return const [];
    final loaded = [
      if (widget.productId case final id?)
        ?ref.read(storefrontProductProvider(id)).value,
      for (var i = 0; i < ref.read(storefrontPageCountProvider); i++)
        ...?ref.read(storefrontPageProvider(i)).value?.items,
    ];
    return [?productNamed(loaded, name)];
  }

  @override
  Widget build(BuildContext context) {
    final shopAsync = ref.watch(currentShopProvider);
    final shop = shopAsync.value;
    final mock = !ref.watch(chatbotUseRemoteProvider);
    final about = widget.productId == null
        ? null
        : ref.watch(storefrontProductProvider(widget.productId!)).value;

    return SoScaffold(
      controller: _scroll,
      scrollable: shopAsync.hasValue || shopAsync.hasError,
      appBar: SoAppBar(
        title: shop == null
            ? context.l10n.chatTitle
            : context.l10n.chatTitleShop(shop.name),
        subtitle: context.l10n.chatSubtitle,
        subtitleIsCode: false,
        actions: const [
          Center(child: SoAiLabel()),
          SizedBox(width: SoSpace.screen),
        ],
      ),
      bottomBar: shop == null
          ? null
          : SoChatComposer(
              controller: _input,
              sending: _waiting,
              hint: context.l10n.chatInputProduct,
              onSend: () => _send(shop),
            ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: switch (shopAsync) {
            AsyncData(value: null) => const SliverToBoxAdapter(
              child: NoShopState(),
            ),
            AsyncData(value: final shop?) => SliverList.list(
              children: [
                if (mock) ...[
                  SoMockBanner(message: context.l10n.chatMockNote),
                  const SizedBox(height: SoSpace.s16),
                ],
                SoChatBubble(
                  key: const Key('chat_greeting'),
                  mine: false,
                  child: Text(
                    about == null
                        ? context.l10n.chatGreeting(shop.name)
                        : context.l10n.chatGreetingProduct(about.name),
                  ),
                ),
                for (final (i, e) in _entries.indexed) ...[
                  const SizedBox(height: SoSpace.s12),
                  switch (e) {
                    _Question(:final text) => SoChatBubble(
                      key: Key('chat_question_$i'),
                      mine: true,
                      child: Text(text),
                    ),
                    _Answer(:final reply, :final products) => _ReplyBubble(
                      key: Key('chat_reply_$i'),
                      index: i,
                      reply: reply,
                      products: products,
                    ),
                    _Failed(:final error) => _FailedBubble(
                      key: Key('chat_failed_$i'),
                      index: i,
                      error: error,
                      onRetry: _waiting ? null : () => _retry(shop, i),
                    ),
                    _Pending() => const _Typing(),
                  },
                ],
              ],
            ),
            AsyncError(:final error) => SliverToBoxAdapter(
              child: SoEmptyState.error(
                title: context.l10n.chatShopLoadFailed,
                message: AsyncValueView.errorMessage(error),
                onAction: () => ref.invalidate(myShopsProvider),
              ),
            ),
            _ => const SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.centerLeft,
                child: SoSkeleton(width: 240, height: 48, radius: SoRadius.lg),
              ),
            ),
          },
        ),
      ],
    );
  }
}

/// Câu trả lời của trợ lý + thẻ sản phẩm. Ngoài phạm vi cửa hàng: thêm chú
/// thích nhỏ dưới bong bóng.
class _ReplyBubble extends StatelessWidget {
  const _ReplyBubble({
    super.key,
    required this.index,
    required this.reply,
    required this.products,
  });

  final int index;
  final ChatReply reply;
  final List<StorefrontProduct> products;

  @override
  Widget build(BuildContext context) {
    return SoChatBubble(
      mine: false,
      below: [
        if (!reply.inScope)
          Text(
            context.l10n.chatOutOfScope,
            key: Key('chat_out_of_scope_$index'),
            style: context.textTheme.bodySmall?.copyWith(
              color: context.soColors.ink2,
            ),
          ),
        for (final p in products) ...[
          const SizedBox(height: SoSpace.s4),
          _ProductSuggestion(product: p),
        ],
      ],
      child: Text(reply.text),
    );
  }
}

/// Hỏi lỗi: bong bóng nền warningTint + nút "Thử lại".
class _FailedBubble extends StatelessWidget {
  const _FailedBubble({
    super.key,
    required this.index,
    required this.error,
    required this.onRetry,
  });

  final int index;
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return SoChatBubble(
      mine: false,
      tone: SoChatTone.fallback,
      below: [
        SoButton.secondary(
          key: Key('chat_retry_$index'),
          label: context.l10n.retry,
          icon: LucideIcons.rotateCcw,
          size: SoButtonSize.small,
          onPressed: onRetry,
        ),
      ],
      child: Text(switch (error) {
        ChatRateLimited() => context.l10n.chatRateLimited,
        final ApiException e => e.message,
        _ => context.l10n.chatBusy,
      }),
    );
  }
}

/// Thẻ sản phẩm ngang trong chat: ô ảnh 56, tên, giá "Từ", kênh → C-11.
class _ProductSuggestion extends StatelessWidget {
  const _ProductSuggestion({required this.product});

  final StorefrontProduct product;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final p = product;
    final price = context.l10n.priceFrom(Formatters.vnd(p.minPrice));
    final channels = p.platforms;
    return DecoratedBox(
      decoration: SoShape.card(c),
      child: Material(
        type: MaterialType.transparency,
        shape: SoShape.squircle(SoRadius.lgAll),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('chat_product_${p.id}'),
          onTap: () => context.push(Routes.customerProduct(p.id)),
          child: Semantics(
            button: true,
            label: '${p.name}, $price',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.all(SoSpace.s12),
              child: Row(
                children: [
                  // Chưa có ảnh sản phẩm thật: ô fill + icon (như C-10).
                  Container(
                    width: 56,
                    height: 56,
                    decoration: ShapeDecoration(
                      color: c.fill,
                      shape: SoShape.squircle(SoRadius.smAll),
                    ),
                    child: Icon(LucideIcons.image, color: c.muted),
                  ),
                  const SizedBox(width: SoSpace.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.titleMedium,
                        ),
                        Text(price, style: context.soText.money),
                        if (channels.isNotEmpty) ...[
                          const SizedBox(height: SoSpace.s4),
                          Wrap(
                            spacing: SoSpace.s8,
                            runSpacing: SoSpace.s4,
                            children: [
                              for (final platform in channels)
                                SoChannelTag(platform: platform),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Trợ lý đang trả lời: 3 chấm tĩnh + "Đang trả lời…" trong bong bóng trắng.
class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return SoChatBubble(
      key: const Key('chat_typing'),
      mine: false,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: SoSpace.s4),
            DecoratedBox(
              decoration: BoxDecoration(color: c.muted, shape: BoxShape.circle),
              child: const SizedBox.square(dimension: 6),
            ),
          ],
          const SizedBox(width: SoSpace.s8),
          Flexible(
            child: Text(
              context.l10n.chatTypingShort,
              style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
            ),
          ),
        ],
      ),
    );
  }
}

import '../../../core/utils/mock_delay.dart';
import '../../../core/utils/text_fold.dart';
import '../../storefront/domain/storefront_repository.dart';
import '../domain/chatbot.dart';
import '../../../l10n/l10n.dart';

/// Trợ lý mẫu (`USE_MOCK=true`): gợi ý sản phẩm của cửa hàng đang xem (cùng
/// nguồn với C-10) có tên chứa từ trong câu hỏi; không khớp thì coi như ngoài
/// phạm vi. Hỏi kèm [productId] thì trả lời về sản phẩm đó.
class ChatbotMockRepository implements ChatbotRepository {
  ChatbotMockRepository(this._storefront);

  final StorefrontRepository _storefront;

  @override
  Future<ChatReply> ask(
    String subdomain,
    String question, {
    int? productId,
    int? variantId,
  }) async {
    await MockDelay.short();
    // Gợi ý lấy từ trang đầu của catalog C-10 (BE thật thì là sản phẩm thật).
    // Catalog lỗi: không gợi ý gì, tuyệt đối không thay bằng sản phẩm mẫu.
    List<StorefrontProduct> products;
    try {
      products = (await _storefront.listProducts(subdomain, page: 0)).items;
    } on Object {
      products = const [];
    }
    if (productId != null) {
      final product = products.where((p) => p.id == productId).firstOrNull;
      if (product != null) {
        return ChatReply(
          text: appL10n.chatAboutProduct(product.name),
          productName: product.name,
        );
      }
    }
    final found = _match(products, question);
    if (isOrderIntent(question)) {
      return ChatReply(text: appL10n.chatCantOrder, products: found);
    }
    if (found.isEmpty) {
      return ChatReply(text: appL10n.chatFallback, inScope: false);
    }
    return ChatReply(text: appL10n.chatFound(found.length), products: found);
  }

  /// Từ có từ 3 chữ cái trở lên trong câu hỏi xuất hiện trong tên sản phẩm.
  static List<StorefrontProduct> _match(
    List<StorefrontProduct> products,
    String question,
  ) {
    final words = foldVietnamese(
      question,
    ).split(RegExp(r'[^a-z0-9]+')).where((w) => w.length >= 3).toSet();
    return [
      for (final p in products)
        if (foldVietnamese(
          p.name,
        ).split(RegExp(r'[^a-z0-9]+')).any(words.contains))
          p,
    ].take(maxSuggestions).toList();
  }
}

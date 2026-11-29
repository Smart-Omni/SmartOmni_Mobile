import '../../../core/utils/mock_delay.dart';
import '../../../core/utils/text_fold.dart';
import '../../storefront/domain/storefront_repository.dart';
import '../domain/chatbot.dart';

/// Trợ lý mẫu (BE chưa có API chatbot): gợi ý sản phẩm của cửa hàng đang xem
/// (cùng nguồn với C-10, kể cả khi C-10 dùng BE thật) có tên chứa từ trong câu
/// hỏi; không khớp thì trả lời dự phòng.
class ChatbotMockRepository implements ChatbotRepository {
  ChatbotMockRepository(this._storefront);

  final StorefrontRepository _storefront;

  @override
  Future<ChatReply> ask(String subdomain, String question) async {
    await MockDelay.short();
    // Gợi ý lấy từ trang đầu của catalog C-10 (BE thật thì là sản phẩm thật).
    // Catalog lỗi: không gợi ý gì, tuyệt đối không thay bằng sản phẩm mẫu.
    List<StorefrontProduct> products;
    try {
      products = (await _storefront.listProducts(subdomain, page: 0)).items;
    } on Object {
      products = const [];
    }
    final found = _match(products, question);
    if (isOrderIntent(question)) {
      return ChatReply(
        text:
            'Mình không đặt hàng được. Bạn chọn sản phẩm rồi mua trên Shopee '
            'hoặc TikTok Shop nhé.',
        products: found,
      );
    }
    if (found.isEmpty) {
      return const ChatReply(
        text:
            'Mình chưa trả lời được câu này. Bạn xem thêm ở trang Sản phẩm '
            'hoặc nhắn shop trên sàn nhé.',
        fallback: true,
      );
    }
    return ChatReply(
      text: 'Mình tìm được ${found.length} sản phẩm phù hợp:',
      products: found,
    );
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

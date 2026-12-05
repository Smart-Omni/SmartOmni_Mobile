import '../../../core/network/api_response.dart';
import '../../../core/utils/text_fold.dart';
import '../../storefront/domain/storefront_repository.dart';

/// Câu trả lời của trợ lý C-12. Trợ lý chỉ tư vấn, không đặt hàng
/// (docs/REQUIREMENTS.md: khách mua trên sàn).
class ChatReply {
  const ChatReply({
    required this.text,
    this.inScope = true,
    this.productName,
    this.products = const [],
  });

  /// `StorefrontChatResponse { reply, inScope, productName }` của ai-service.
  factory ChatReply.fromJson(JsonMap json) => ChatReply(
    text: Json.asString(json['reply'])?.trim() ?? '',
    // Thiếu trường: coi như trong phạm vi (vẫn hiện câu trả lời).
    inScope: json['inScope'] != false,
    productName: switch (Json.asString(json['productName'])?.trim()) {
      final s? when s.isNotEmpty => s,
      _ => null,
    },
  );

  final String text;

  /// `false`: câu hỏi ngoài phạm vi cửa hàng; [text] là câu từ chối của BE.
  final bool inScope;

  /// Sản phẩm BE dùng làm ngữ cảnh (khi hỏi kèm `productId`).
  final String? productName;

  /// Sản phẩm gợi ý sẵn (chỉ trợ lý mẫu), tối đa [maxSuggestions]. BE thật
  /// không trả: màn tìm theo [productName].
  final List<StorefrontProduct> products;
}

/// Hỏi quá nhanh: BE giới hạn theo IP (20 câu / 10 phút) và theo cửa hàng,
/// trả 429.
class ChatRateLimited implements Exception {
  const ChatRateLimited();

  @override
  String toString() => 'ChatRateLimited';
}

/// ai-service `POST /api/v1/ai/public/storefront/{subdomain}/chat` (công
/// khai, không cần token). Mỗi câu hỏi độc lập: BE không nhận lịch sử chat.
abstract interface class ChatbotRepository {
  /// [subdomain]: cửa hàng đang xem (cùng nguồn sản phẩm với C-10).
  /// [productId] / [variantId]: hỏi về sản phẩm đang xem ở C-11.
  Future<ChatReply> ask(
    String subdomain,
    String question, {
    int? productId,
    int? variantId,
  });
}

const maxSuggestions = 3;

/// BE từ chối câu hỏi dài hơn (`maxMessageLength`).
const chatMessageMax = 1000;

/// Sản phẩm trùng tên [name] (không phân biệt hoa thường, dấu) trong
/// [products]; không có thì `null`.
StorefrontProduct? productNamed(
  Iterable<StorefrontProduct> products,
  String name,
) {
  final key = foldVietnamese(name.trim().toLowerCase());
  return products
      .where((p) => foldVietnamese(p.name.trim().toLowerCase()) == key)
      .firstOrNull;
}

const _orderWords = ['đặt hàng', 'đặt mua', 'mua', 'thanh toán', 'chốt đơn'];

/// Khách muốn đặt / mua hàng ngay trong chat: trợ lý mẫu nhắc mua trên sàn.
///
/// Câu có dấu thì so theo từ có dấu ("mùa hè" không phải "mua"); câu gõ
/// không dấu thì so theo từ đã bỏ dấu.
bool isOrderIntent(String question) {
  final lower = question.toLowerCase();
  final folded = foldVietnamese(lower);
  final accented = folded != lower;
  final q =
      ' ${(accented ? lower : folded).replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')} ';
  return _orderWords.any(
    (w) => q.contains(' ${accented ? w : foldVietnamese(w)} '),
  );
}

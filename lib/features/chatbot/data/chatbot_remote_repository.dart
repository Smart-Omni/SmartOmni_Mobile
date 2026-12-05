import 'package:dio/dio.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/network/api_response.dart';
import '../domain/chatbot.dart';

/// ai-service, chatbot công khai của cửa hàng (Gemini). Cửa hàng lấy từ
/// [subdomain] trên đường dẫn, không từ token.
class ChatbotRemoteRepository implements ChatbotRepository {
  ChatbotRemoteRepository(this._dio);

  final Dio _dio;

  @override
  Future<ChatReply> ask(
    String subdomain,
    String question, {
    int? productId,
    int? variantId,
  }) async {
    try {
      final res = await _dio.post<Object?>(
        ApiPaths.storefrontChat(subdomain),
        data: {
          'message': question.trim(),
          'productId': ?productId,
          'variantId': ?variantId,
        },
      );
      return unwrapResponse(
        res.data,
        (data) => ChatReply.fromJson(data as Map<String, dynamic>? ?? const {}),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 429) throw const ChatRateLimited();
      throw ApiException.fromDio(e);
    }
  }
}

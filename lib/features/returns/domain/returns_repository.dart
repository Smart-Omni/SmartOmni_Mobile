import 'shopee_return.dart';

/// Trả hàng & hoàn tiền Shopee (integration-service
/// `ShopeeFinanceAndReturnsController`).
abstract interface class ReturnsRepository {
  /// `GET …/shopee/returns/enriched?pageNo&pageSize&status` (trang từ 1).
  Future<ReturnPage> fetchPage({int page = 1, String? status});

  /// `GET …/shopee/returns/{returnSn}`.
  Future<ShopeeReturn> detail(String returnSn);

  /// `POST …/returns/{returnSn}/confirm` → `{ returnSn, confirmed }`:
  /// chấp nhận hoàn tiền.
  Future<void> confirm(String returnSn);

  /// `POST …/returns/{returnSn}/offer` `{ offerAmount, offerReason }` →
  /// `{ returnSn, offered }`: đề xuất hoàn một phần, không cần trả hàng.
  Future<void> offer(
    String returnSn, {
    required int amount,
    required String reason,
  });
}

/// Sàn trả cờ `false` (`confirmed`, `offered`, `disputed`…): không chấp
/// nhận thao tác (web báo "Shopee không chấp nhận…").
class ReturnActionRejected implements Exception {
  const ReturnActionRejected();
}

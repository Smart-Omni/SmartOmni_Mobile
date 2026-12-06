import 'dispute.dart';
import 'shopee_return.dart';
import 'warehouse_return.dart';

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

  /// `GET …/returns/{returnSn}/dispute-reasons` → `[{ disputeReasonId,
  /// disputeName, disputeRequirement }]` (rỗng thì app dùng lý do mặc định).
  Future<List<DisputeReason>> disputeReasons(String returnSn);

  /// `POST …/returns/convert-image` (multipart `file`, `returnSn`) →
  /// `{ url, thumbnail }`: đưa ảnh lên Shopee, lấy URL dùng cho khiếu nại.
  Future<ConvertedImage> convertImage(PickedProof image, {String? returnSn});

  /// `POST …/returns/{returnSn}/dispute` `{ disputeReasonId,
  /// disputeTextReason, email, proofImages }` → `{ returnSn, disputed }`.
  Future<void> dispute(
    String returnSn, {
    required int reasonId,
    required String text,
    required String email,
    required List<String> proofImages,
  });

  /// `POST …/returns/{returnSn}/upload-proof` `{ description, photos:
  /// [{ url, thumbnail }] }` → `{ returnSn, uploaded }`.
  Future<void> uploadProof(
    String returnSn, {
    required String description,
    required List<ConvertedImage> photos,
  });

  /// `GET …/returns/{returnSn}/proof`: bằng chứng shop đã gửi (URL ảnh).
  Future<List<String>> proof(String returnSn);

  /// Kiện hoàn Shopee của kho: `GET /api/v1/returns?page&size=100&sort=id,desc`
  /// đọc hết các trang (API không lọc được theo mã hoàn, như web), giữ
  /// `platform = SHOPEE`, `return_type = PHYSICAL_RETURN`.
  Future<List<WarehouseReturn>> warehouseReturns();

  /// `GET /api/v1/returns/{id}`.
  Future<WarehouseReturn> warehouseReturn(int id);

  /// `POST /api/v1/returns/{id}/inspection` `{ result, video_evidence_url? }`
  /// → bản ghi sau khi kiểm. "Khớp hàng" thì BE nhập lại kho.
  Future<WarehouseReturn> inspect(
    int id, {
    required InspectionResult result,
    String? videoUrl,
  });
}

/// Sàn trả cờ `false` (`confirmed`, `offered`, `disputed`…): không chấp
/// nhận thao tác (web báo "Shopee không chấp nhận…").
class ReturnActionRejected implements Exception {
  const ReturnActionRejected();
}

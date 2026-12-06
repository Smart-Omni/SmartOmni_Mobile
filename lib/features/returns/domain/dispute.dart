import 'dart:typed_data';

/// Lý do khiếu nại của Shopee (`GET …/returns/{returnSn}/dispute-reasons`).
class DisputeReason {
  const DisputeReason({
    required this.id,
    required this.name,
    this.requirement = '',
  });

  final int id;

  /// Mã của Shopee, vd. `INCORRECT_CLAIM`.
  final String name;

  /// Shopee yêu cầu bằng chứng gì (rỗng thì app dùng mô tả có sẵn).
  final String requirement;
}

/// Lý do mặc định khi sàn không trả danh sách (web
/// `DEFAULT_SHOPEE_DISPUTE_REASON_DEFS`, giữ đúng thứ tự).
const defaultDisputeReasons = [
  DisputeReason(id: 47, name: 'ITEM_DAMAGED_BY_BUYER'),
  DisputeReason(id: 48, name: 'WEIGHT_MEASUREMENT_MISMATCH'),
  DisputeReason(id: 50, name: 'INCORRECT_CLAIM'),
  DisputeReason(id: 51, name: 'NON_RECEIPT_REJECT'),
  DisputeReason(id: 52, name: 'NOT_RECEIVED_RETURN'),
  DisputeReason(id: 49, name: 'OTHER'),
];

/// Ảnh đã đưa lên Shopee (`POST …/returns/convert-image` → `ConvertedImage`).
class ConvertedImage {
  const ConvertedImage({required this.url, this.thumbnail});

  final String url;
  final String? thumbnail;

  Map<String, Object?> toJson() => {
    'url': url,
    if (thumbnail != null) 'thumbnail': thumbnail,
  };
}

/// Ảnh đã chọn và nén trên máy, chưa gửi.
class PickedProof {
  const PickedProof({
    required this.bytes,
    required this.name,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String name;

  /// `image/jpeg` hoặc `image/png` (web chỉ nhận 2 loại này).
  final String mimeType;
}

/// Lỗi kiểm tra form khiếu nại.
enum DisputeError { noReason, noText, badEmail, noPhoto, uploading }

class DisputeRules {
  const DisputeRules._();

  /// Tối đa số ảnh một lần khiếu nại.
  static const maxPhotos = 5;

  /// Ảnh sau khi nén vẫn lớn hơn mức này thì không gửi.
  static const maxBytes = 5 * 1024 * 1024;

  /// Cạnh dài nhất khi nén (ảnh điện thoại 4000px → ~1600px, vài trăm KB).
  static const maxDimension = 1600.0;

  /// Chất lượng JPEG khi nén (0–100).
  static const quality = 80;

  /// Nội dung giải trình tối đa (web `maxLength={2000}`).
  static const maxText = 2000;

  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Lý do mặc định như web: chỉ hoàn tiền → 50 (khiếu nại sai), trả hàng →
  /// 52 (chưa nhận được hàng hoàn). Không có trong danh sách thì lấy đầu.
  static int defaultReason(
    List<DisputeReason> reasons, {
    required bool refundOnly,
  }) {
    final want = refundOnly ? 50 : 52;
    if (reasons.any((r) => r.id == want)) return want;
    return reasons.isEmpty ? want : reasons.first.id;
  }

  /// Lỗi đầu tiên của form (`null` = gửi được). Web bắt buộc giải trình,
  /// email và ít nhất một ảnh bằng chứng.
  static DisputeError? validate({
    required int? reasonId,
    required String text,
    required String email,
    required int photos,
    required bool uploading,
  }) {
    if (reasonId == null) return DisputeError.noReason;
    if (text.trim().isEmpty) return DisputeError.noText;
    if (!_email.hasMatch(email.trim())) return DisputeError.badEmail;
    if (uploading) return DisputeError.uploading;
    if (photos == 0) return DisputeError.noPhoto;
    return null;
  }

  /// MIME theo đuôi tệp; ảnh lạ (HEIC đã được image_picker chuyển JPEG khi
  /// nén) coi là JPEG.
  static String mimeOf(String name) {
    final n = name.toLowerCase();
    return n.endsWith('.png') ? 'image/png' : 'image/jpeg';
  }
}

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/dispute.dart';

enum ProofSource { camera, gallery }

/// Người dùng (hoặc cài đặt hạn chế của máy) không cho dùng camera / thư
/// viện ảnh. iOS: phải bật lại trong Cài đặt; hệ thống không hỏi lần hai.
class ProofPermissionDenied implements Exception {
  const ProofPermissionDenied(this.source);

  final ProofSource source;
}

/// Ảnh sau khi nén vẫn lớn hơn [DisputeRules.maxBytes].
class ProofTooLarge implements Exception {
  const ProofTooLarge();
}

/// Chụp / chọn một ảnh bằng chứng, đã nén. `null` khi người dùng bỏ ngang.
abstract interface class ProofImagePicker {
  Future<PickedProof?> pick(ProofSource source);
}

/// `image_picker`:
/// - Android: chụp bằng app camera của máy (intent, không cần quyền
///   `CAMERA`), chọn ảnh bằng Photo Picker của hệ thống (không cần quyền đọc
///   bộ nhớ). Khai báo ở `AndroidManifest.xml`.
/// - iOS: hệ thống tự hỏi quyền lần đầu theo `NSCameraUsageDescription` /
///   `NSPhotoLibraryUsageDescription` trong `Info.plist`; từ chối →
///   [ProofPermissionDenied].
///
/// Nén ngay lúc chọn bằng `maxWidth`/`maxHeight` + `imageQuality` (JPEG),
/// ảnh 4000px vài MB còn khoảng vài trăm KB.
class SystemProofImagePicker implements ProofImagePicker {
  SystemProofImagePicker([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<PickedProof?> pick(ProofSource source) async {
    final XFile? file;
    try {
      file = await _picker.pickImage(
        source: source == ProofSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: DisputeRules.maxDimension,
        maxHeight: DisputeRules.maxDimension,
        imageQuality: DisputeRules.quality,
        requestFullMetadata: false,
      );
    } on PlatformException catch (e) {
      if (e.code.endsWith('_access_denied') ||
          e.code.endsWith('_access_restricted')) {
        throw ProofPermissionDenied(source);
      }
      rethrow;
    }
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > DisputeRules.maxBytes) throw const ProofTooLarge();
    return PickedProof(
      bytes: bytes,
      name: file.name,
      mimeType: DisputeRules.mimeOf(file.name),
    );
  }
}

final proofImagePickerProvider = Provider<ProofImagePicker>(
  (ref) => SystemProofImagePicker(),
);

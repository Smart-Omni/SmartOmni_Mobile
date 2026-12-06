import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../auth/presentation/auth_controller.dart'
    show currentSessionProvider;
import '../../../core/design/design.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../data/proof_image_picker.dart';
import '../domain/dispute.dart';
import '../domain/shopee_return.dart';
import 'return_actions.dart';
import 'returns_providers.dart';

/// Kết quả gửi khiếu nại. [proofSaved] = `false`: khiếu nại đã gửi nhưng
/// `upload-proof` lỗi (báo phụ, không coi là thất bại).
typedef DisputeResult = ({bool proofSaved});

/// "Khiếu nại" (web: hộp thoại dispute của `ReturnHubDemo`):
/// 1. tải lý do `dispute-reasons` (lỗi / rỗng → danh sách mặc định như web);
/// 2. chụp / chọn ảnh (đã nén), mỗi ảnh đưa lên ngay bằng `convert-image`
///    như web làm khi chọn tệp, lấy `{ url, thumbnail }`;
/// 3. "Gửi khiếu nại": `dispute` với `proofImages` = các URL;
/// 4. rồi `upload-proof` (mô tả + ảnh) để Shopee lưu bằng chứng của shop.
Future<DisputeResult?> showDisputeSheet(
  BuildContext context,
  ShopeeReturn item,
) => showSoBottomSheet<DisputeResult>(
  context: context,
  builder: (_) => _DisputeSheet(item: item),
);

/// Lý do khiếu nại đã dịch (mã Shopee 47–52); lý do lạ dùng mô tả của sàn.
String disputeReasonTitle(AppLocalizations l10n, DisputeReason r) =>
    switch (r.id) {
      47 => l10n.retReason47,
      48 => l10n.retReason48,
      49 => l10n.retReason49,
      50 => l10n.retReason50,
      51 => l10n.retReason51,
      52 => l10n.retReason52,
      _ => r.requirement.isNotEmpty ? r.requirement : r.name,
    };

final _disputeReasonsProvider = FutureProvider.autoDispose
    .family<List<DisputeReason>, String>(
      (ref, sn) => ref.watch(returnsRepositoryProvider).disputeReasons(sn),
    );

/// Một ảnh trong form: đang tải lên, đã có URL, hoặc lỗi (chạm để thử lại).
class _Photo {
  _Photo(this.picked);

  final PickedProof picked;
  ConvertedImage? converted;
  Object? error;
  bool get uploading => converted == null && error == null;
}

class _DisputeSheet extends ConsumerStatefulWidget {
  const _DisputeSheet({required this.item});

  final ShopeeReturn item;

  @override
  ConsumerState<_DisputeSheet> createState() => _DisputeSheetState();
}

class _DisputeSheetState extends ConsumerState<_DisputeSheet> {
  final _text = TextEditingController();
  late final _email = TextEditingController(
    text: ref.read(currentSessionProvider)?.email ?? '',
  );
  final _photos = <_Photo>[];
  int? _reason;
  DisputeError? _invalid;
  bool _picking = false;
  bool _busy = false;

  /// Lỗi lấy ảnh (quyền, quá lớn…) hoặc lỗi gửi.
  Object? _pickError;
  Object? _error;

  @override
  void dispose() {
    _text.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _upload(_Photo p) async {
    setState(() {
      p.error = null;
      p.converted = null;
    });
    try {
      final img = await ref
          .read(returnsRepositoryProvider)
          .convertImage(p.picked, returnSn: widget.item.returnSn);
      if (mounted) setState(() => p.converted = img);
    } catch (e) {
      if (mounted) setState(() => p.error = e);
    }
  }

  Future<void> _pick(ProofSource source) async {
    if (_picking || _busy || _photos.length >= DisputeRules.maxPhotos) return;
    setState(() {
      _picking = true;
      _pickError = null;
    });
    try {
      final picked = await ref.read(proofImagePickerProvider).pick(source);
      if (!mounted) return;
      setState(() => _picking = false);
      if (picked == null) return;
      final photo = _Photo(picked);
      setState(() {
        _photos.add(photo);
        if (_invalid == DisputeError.noPhoto) _invalid = null;
      });
      await _upload(photo);
    } catch (e) {
      if (mounted) {
        setState(() {
          _picking = false;
          _pickError = e;
        });
      }
    }
  }

  Future<void> _submit(List<DisputeReason> reasons) async {
    if (_busy) return;
    final reason = _reason ?? _defaultReason(reasons);
    final ready = [for (final p in _photos) ?p.converted];
    final invalid = DisputeRules.validate(
      reasonId: reason,
      text: _text.text,
      email: _email.text,
      // Ảnh lỗi chưa tải lên thì không tính.
      photos: ready.length,
      uploading: _photos.any((p) => p.uploading),
    );
    setState(() {
      _invalid = invalid;
      _error = null;
    });
    if (invalid != null) return;
    setState(() => _busy = true);
    final repo = ref.read(returnsRepositoryProvider);
    final sn = widget.item.returnSn;
    final text = _text.text.trim();
    try {
      await repo.dispute(
        sn,
        reasonId: reason,
        text: text,
        email: _email.text.trim(),
        proofImages: [for (final c in ready) c.url],
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
      return;
    }
    var proofSaved = true;
    try {
      await repo.uploadProof(sn, description: text, photos: ready);
    } catch (_) {
      proofSaved = false;
    }
    if (mounted) Navigator.pop(context, (proofSaved: proofSaved));
  }

  int _defaultReason(List<DisputeReason> reasons) =>
      DisputeRules.defaultReason(reasons, refundOnly: widget.item.refundOnly);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final loaded = ref.watch(_disputeReasonsProvider(widget.item.returnSn));
    final fromShopee = loaded.value ?? const <DisputeReason>[];
    final reasons = fromShopee.isEmpty ? defaultDisputeReasons : fromShopee;
    final selected = _reason ?? _defaultReason(reasons);
    return SoBottomSheet(
      title: l10n.retDisputeTitle,
      secondary: SoButton.secondary(
        key: const Key('dispute_cancel'),
        label: l10n.cancel,
        onPressed: _busy ? null : () => Navigator.pop(context),
      ),
      primary: SoButton(
        key: const Key('dispute_submit'),
        label: l10n.retDisputeSubmit,
        loading: _busy,
        onPressed: _busy || loaded.isLoading ? null : () => _submit(reasons),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.retDisputeHint(widget.item.returnSn),
            style: context.textTheme.bodySmall,
          ),
          _label(context, l10n.retDisputeReason),
          if (loaded.isLoading)
            const SoSkeletonList(count: 3)
          else ...[
            if (loaded.hasError) ...[
              Text(
                key: const Key('dispute_reasons_fallback'),
                l10n.retDisputeReasonsFallback,
                style: context.textTheme.bodySmall,
              ),
              const SizedBox(height: SoSpace.s8),
            ],
            SoListGroup(
              children: [
                for (final r in reasons)
                  SoListRow(
                    key: Key('dispute_reason_${r.id}'),
                    title: disputeReasonTitle(l10n, r),
                    subtitle: '#${r.id} · ${r.name}',
                    trailing: Icon(
                      r.id == selected
                          ? LucideIcons.circleCheck
                          : LucideIcons.circle,
                      size: SoSize.iconSmall,
                      color: r.id == selected
                          ? context.soColors.brand
                          : context.soColors.muted,
                    ),
                    onTap: _busy ? null : () => setState(() => _reason = r.id),
                  ),
              ],
            ),
          ],
          const SizedBox(height: SoSpace.s16),
          SoTextField(
            key: const Key('dispute_text'),
            label: l10n.retDisputeText,
            hint: l10n.retDisputeTextHint,
            controller: _text,
            enabled: !_busy,
            maxLines: 4,
            inputFormatters: [
              LengthLimitingTextInputFormatter(DisputeRules.maxText),
            ],
            errorKey: const Key('dispute_text_error'),
            errorText: _invalid == DisputeError.noText
                ? l10n.retDisputeNoText
                : null,
          ),
          const SizedBox(height: SoSpace.s12),
          SoTextField(
            key: const Key('dispute_email'),
            label: l10n.retDisputeEmail,
            controller: _email,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            errorKey: const Key('dispute_email_error'),
            errorText: _invalid == DisputeError.badEmail
                ? l10n.valEmailInvalid
                : null,
          ),
          _label(
            context,
            l10n.retProofTitle(_photos.length, '${DisputeRules.maxPhotos}'),
          ),
          Text(l10n.retProofHelp, style: context.textTheme.bodySmall),
          const SizedBox(height: SoSpace.s8),
          if (_photos.isNotEmpty) ...[
            Wrap(
              spacing: SoSpace.s8,
              runSpacing: SoSpace.s8,
              children: [
                for (final (i, p) in _photos.indexed)
                  _Thumb(
                    key: Key('dispute_photo_$i'),
                    photo: p,
                    onRetry: _busy || p.error == null ? null : () => _upload(p),
                    onRemove: _busy
                        ? null
                        : () => setState(() => _photos.remove(p)),
                  ),
              ],
            ),
            const SizedBox(height: SoSpace.s8),
          ],
          if (_photos.length < DisputeRules.maxPhotos)
            Wrap(
              spacing: SoSpace.s8,
              runSpacing: SoSpace.s8,
              children: [
                SoButton.secondary(
                  key: const Key('dispute_camera'),
                  label: l10n.retTakePhoto,
                  icon: LucideIcons.camera,
                  size: SoButtonSize.small,
                  onPressed: _busy || _picking
                      ? null
                      : () => _pick(ProofSource.camera),
                ),
                SoButton.secondary(
                  key: const Key('dispute_gallery'),
                  label: l10n.retPickPhoto,
                  icon: LucideIcons.images,
                  size: SoButtonSize.small,
                  onPressed: _busy || _picking
                      ? null
                      : () => _pick(ProofSource.gallery),
                ),
              ],
            ),
          ..._notices(context),
        ],
      ),
    );
  }

  List<Widget> _notices(BuildContext context) {
    final l10n = context.l10n;
    final failed = _photos.where((p) => p.error != null).length;
    Widget gap(Widget w) => Padding(
      padding: const EdgeInsets.only(top: SoSpace.s12),
      child: w,
    );
    return [
      if (_invalid case final e?
          when e == DisputeError.noPhoto || e == DisputeError.uploading)
        gap(
          Text(
            key: const Key('dispute_photo_error'),
            e == DisputeError.noPhoto
                ? l10n.retDisputeNoPhoto
                : l10n.retDisputeUploading,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.soColors.danger,
            ),
          ),
        ),
      if (failed > 0)
        gap(
          SoBanner(
            key: const Key('dispute_upload_failed'),
            tone: SoBannerTone.warning,
            title: l10n.retPhotoUploadFailed(failed),
            message: returnActionError(
              _photos.firstWhere((p) => p.error != null).error!,
              l10n.retUploadNoUrl,
            ),
          ),
        ),
      if (_pickError case final e?) gap(_pickBanner(context, e)),
      if (_error case final e?)
        gap(
          SoBanner(
            key: const Key('dispute_error'),
            tone: SoBannerTone.danger,
            title: l10n.retDisputeFailed,
            message: returnActionError(e, l10n.retDisputeRejected),
          ),
        ),
    ];
  }

  Widget _pickBanner(BuildContext context, Object e) {
    final l10n = context.l10n;
    return switch (e) {
      ProofPermissionDenied(:final source) => SoBanner(
        key: const Key('dispute_permission_denied'),
        tone: SoBannerTone.warning,
        title: source == ProofSource.camera
            ? l10n.retCameraDenied
            : l10n.retPhotosDenied,
        message: l10n.retPermissionHint,
        // iOS mở thẳng trang quyền của app; Android không vào nhánh này
        // (image_picker không cần quyền runtime).
        actionLabel: _isIos ? l10n.retOpenSettings : null,
        onAction: _isIos ? () => launchUrl(Uri.parse('app-settings:')) : null,
      ),
      ProofTooLarge() => SoBanner(
        key: const Key('dispute_photo_too_large'),
        tone: SoBannerTone.warning,
        title: l10n.retPhotoTooLarge,
      ),
      _ => SoBanner(
        key: const Key('dispute_pick_failed'),
        tone: SoBannerTone.danger,
        title: l10n.retPhotoFailed,
        message: AsyncValueView.errorMessage(e),
      ),
    };
  }

  static bool get _isIos {
    try {
      return Platform.isIOS;
    } catch (_) {
      return false;
    }
  }

  Widget _label(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: SoSpace.s16, bottom: SoSpace.s8),
    child: Text(text, style: context.soText.title3),
  );
}

/// Ảnh thu nhỏ 72px: đang tải lên (vòng quay), lỗi (chạm để thử lại), nút
/// xóa ở góc.
class _Thumb extends StatelessWidget {
  const _Thumb({
    super.key,
    required this.photo,
    required this.onRetry,
    required this.onRemove,
  });

  final _Photo photo;
  final VoidCallback? onRetry;
  final VoidCallback? onRemove;

  static const double size = 72;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final l10n = context.l10n;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(SoRadius.sm),
            child: Image.memory(
              photo.picked.bytes,
              fit: BoxFit.cover,
              cacheWidth: (size * 2).toInt(),
              errorBuilder: (_, _, _) => ColoredBox(
                color: c.fill,
                child: Icon(LucideIcons.image, color: c.muted),
              ),
            ),
          ),
          if (photo.uploading || photo.error != null)
            Semantics(
              button: photo.error != null,
              label: photo.error != null ? l10n.retRetryPhoto : null,
              child: InkWell(
                onTap: onRetry,
                child: Container(
                  decoration: BoxDecoration(
                    color: c.surface.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(SoRadius.sm),
                  ),
                  alignment: Alignment.center,
                  child: photo.uploading
                      ? const SizedBox.square(
                          dimension: SoSize.iconSmall,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(LucideIcons.rotateCw, color: c.danger),
                ),
              ),
            ),
          Positioned(
            top: 2,
            right: 2,
            child: Material(
              color: c.surface,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onRemove,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    LucideIcons.x,
                    size: SoSize.iconSmall,
                    color: c.ink,
                    semanticLabel: l10n.retRemovePhoto,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

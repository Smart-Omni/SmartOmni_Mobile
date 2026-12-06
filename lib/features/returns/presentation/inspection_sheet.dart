import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/warehouse_return.dart';
import 'returns_providers.dart';

/// Nhãn kết quả kiểm (web `inspectionLabel`): mã lạ hiện nguyên văn.
String inspectionLabel(BuildContext context, WarehouseReturn r) {
  final l10n = context.l10n;
  if (r.inspectionResult == 'PENDING') return l10n.retInspPending;
  return switch (InspectionResult.fromCode(r.inspectionResult)) {
    final res? => inspectionResultLabel(context, res),
    null => r.inspectionResult ?? '—',
  };
}

String inspectionResultLabel(BuildContext context, InspectionResult r) {
  final l10n = context.l10n;
  return switch (r) {
    InspectionResult.matched => l10n.retInspMATCHED,
    InspectionResult.damaged => l10n.retInspDAMAGED,
    InspectionResult.swapped => l10n.retInspSWAPPED,
    InspectionResult.missingItems => l10n.retInspMISSING_ITEMS,
  };
}

/// Kiểm hàng hoàn kho (web `InspectionDialog`): tải kiện, hiện hàng hoàn;
/// còn chờ kiểm thì chọn kết quả + video bằng chứng (HTTPS, không bắt buộc).
/// "Khớp hàng" chỉ chọn được khi mọi dòng đủ SKU + số lượng (Shopee nhập
/// lại kho). Trả `true` khi đã lưu.
Future<bool> showInspectionSheet(BuildContext context, int returnId) async =>
    await showSoBottomSheet<bool>(
      context: context,
      builder: (_) => _InspectionSheet(returnId: returnId),
    ) ??
    false;

class _InspectionSheet extends ConsumerStatefulWidget {
  const _InspectionSheet({required this.returnId});

  final int returnId;

  @override
  ConsumerState<_InspectionSheet> createState() => _InspectionSheetState();
}

class _InspectionSheetState extends ConsumerState<_InspectionSheet> {
  final _video = TextEditingController();
  InspectionResult? _result;
  InspectionError? _invalid;
  bool _busy = false;
  Object? _error;

  @override
  void dispose() {
    _video.dispose();
    super.dispose();
  }

  Future<void> _submit(WarehouseReturn r) async {
    if (_busy) return;
    final invalid = WarehouseRules.validate(
      r,
      result: _result,
      video: _video.text,
    );
    setState(() {
      _invalid = invalid;
      _error = null;
    });
    if (invalid != null) return;
    setState(() => _busy = true);
    try {
      final video = _video.text.trim();
      await ref
          .read(returnsRepositoryProvider)
          .inspect(
            r.id,
            result: _result!,
            videoUrl: video.isEmpty ? null : video,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(warehouseReturnProvider(widget.returnId));
    final r = async.value;
    final pending = WarehouseRules.pending(r);
    final restockLabel =
        _result == InspectionResult.matched &&
        r != null &&
        !WarehouseRules.recordOnly(r);
    return SoBottomSheet(
      title: l10n.retInspectTitle(r?.externalReturnId ?? '#${widget.returnId}'),
      secondary: pending
          ? SoButton.secondary(
              key: const Key('inspect_cancel'),
              label: l10n.cancel,
              onPressed: _busy ? null : () => Navigator.pop(context, false),
            )
          : null,
      primary: pending
          ? SoButton(
              key: const Key('inspect_submit'),
              label: restockLabel
                  ? l10n.retConfirmRestock
                  : l10n.retSaveInspection,
              loading: _busy,
              onPressed: _busy || _result == null ? null : () => _submit(r!),
            )
          : SoButton.secondary(
              key: const Key('inspect_close'),
              label: l10n.close,
              onPressed: () => Navigator.pop(context, false),
            ),
      child: switch (async) {
        AsyncData(:final value) => _body(context, value, pending),
        AsyncError(:final error) => SoEmptyState.error(
          key: const Key('inspect_load_error'),
          title: l10n.retInspectLoadFailed,
          message: AsyncValueView.errorMessage(error),
          actionLabel: l10n.retry,
          onAction: () =>
              ref.invalidate(warehouseReturnProvider(widget.returnId)),
        ),
        _ => const SoSkeletonList(count: 3),
      },
    );
  }

  Widget _body(BuildContext context, WarehouseReturn r, bool pending) {
    final l10n = context.l10n;
    final matchedOk = WarehouseRules.matchedAllowed(r);
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: SoSpace.s16, bottom: SoSpace.s8),
      child: Text(text, style: context.soText.title3),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          WarehouseRules.recordOnly(r)
              ? l10n.retInspectRecordHint
              : l10n.retInspectRestockHint,
          style: context.textTheme.bodySmall,
        ),
        const SizedBox(height: SoSpace.s12),
        Wrap(
          spacing: SoSpace.s8,
          runSpacing: SoSpace.s8,
          children: [
            if (r.status case final s?)
              SoStatusTag(label: s, status: SoStatus.neutral),
            SoStatusTag(
              key: const Key('inspect_state'),
              label: inspectionLabel(context, r),
              status: pending ? SoStatus.warning : SoStatus.neutral,
            ),
            if (r.restocked)
              SoStatusTag(
                key: const Key('inspect_restocked'),
                label: l10n.retRestocked,
                status: SoStatus.success,
              ),
          ],
        ),
        if (r.items.isNotEmpty) ...[
          label(l10n.retInspectItems),
          SoListGroup(
            children: [
              for (final i in r.items)
                SoListRow(
                  title: i.itemName ?? i.externalItemId ?? '—',
                  subtitle: l10n.retInspectItemLine(
                    i.skuId?.toString() ?? '—',
                    i.quantityReturned?.toString() ?? '—',
                  ),
                ),
            ],
          ),
        ],
        if (pending) ...[
          label(l10n.retInspectResult),
          SoListGroup(
            children: [
              for (final res in InspectionResult.values)
                SoListRow(
                  key: Key('inspect_result_${res.code}'),
                  title: inspectionResultLabel(context, res),
                  enabled: res != InspectionResult.matched || matchedOk,
                  trailing: Icon(
                    res == _result
                        ? LucideIcons.circleCheck
                        : LucideIcons.circle,
                    size: SoSize.iconSmall,
                    color: res == _result
                        ? context.soColors.brand
                        : context.soColors.muted,
                  ),
                  onTap: _busy
                      ? null
                      : () => setState(() {
                          _result = res;
                          _invalid = null;
                        }),
                ),
            ],
          ),
          if (!matchedOk) ...[
            const SizedBox(height: SoSpace.s8),
            Text(
              key: const Key('inspect_matched_unavailable'),
              l10n.retMatchedUnavailable,
              style: context.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: SoSpace.s16),
          SoTextField(
            key: const Key('inspect_video'),
            label: l10n.retVideoUrl,
            hint: 'https://',
            controller: _video,
            enabled: !_busy,
            keyboardType: TextInputType.url,
            errorKey: const Key('inspect_video_error'),
            errorText: _invalid == InspectionError.videoNotHttps
                ? l10n.retVideoHttps
                : null,
          ),
        ],
        if (_error case final e?) ...[
          const SizedBox(height: SoSpace.s12),
          SoBanner(
            key: const Key('inspect_error'),
            tone: SoBannerTone.danger,
            title: l10n.retInspectFailed,
            message: AsyncValueView.errorMessage(e),
          ),
        ],
      ],
    );
  }
}

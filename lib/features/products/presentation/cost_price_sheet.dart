import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/input_formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/catalog.dart';
import 'catalog_providers.dart';

/// Mở sheet "Giá vốn SKU". Trả `true` nếu đã lưu.
Future<bool?> showCostPriceSheet(
  BuildContext context, {
  required int productId,
  required UnifiedSku sku,
}) => showSoBottomSheet<bool>(
  context: context,
  builder: (_) => CostPriceSheet(productId: productId, sku: sku),
);

/// Sửa giá vốn: số ≥ 0, để trống = xóa. Lưu xong cập nhật M-30/M-31 ngay
/// (không tải lại cả danh sách).
class CostPriceSheet extends ConsumerStatefulWidget {
  const CostPriceSheet({super.key, required this.productId, required this.sku});

  final int productId;
  final UnifiedSku sku;

  @override
  ConsumerState<CostPriceSheet> createState() => _CostPriceSheetState();
}

class _CostPriceSheetState extends ConsumerState<CostPriceSheet> {
  late final _ctrl = TextEditingController(
    text: switch (widget.sku.costPrice) {
      null => '',
      final v => Formatters.number(v.round()),
    },
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = VndInputFormatter.parse(_ctrl.text)?.toDouble();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await ref
          .read(catalogRepositoryProvider)
          .updateCostPrice(widget.sku.id, value);
      final list = ref.read(catalogListProvider.notifier);
      final inList = ref
          .read(catalogListProvider)
          .items
          .any((p) => p.id == widget.productId);
      list.patchSkuCost(widget.sku.id, saved);
      // M-31 mở thẳng (không qua M-30): sản phẩm không nằm trong danh sách.
      if (!inList) ref.invalidate(catalogProductProvider(widget.productId));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = AsyncValueView.errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sku = widget.sku;
    final c = context.soColors;
    return SoBottomSheet(
      title: context.l10n.costPriceSheetTitle,
      secondary: SoButton.secondary(
        label: context.l10n.cancel,
        onPressed: _busy ? null : () => Navigator.of(context).pop(),
      ),
      primary: SoButton(
        key: const Key('cost_price_save'),
        label: context.l10n.costPriceSave,
        loading: _busy,
        onPressed: _save,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sku.variantName != null) ...[
            Text(sku.variantName!, style: context.textTheme.titleMedium),
            const SizedBox(height: SoSpace.s8),
          ],
          Row(children: [Flexible(child: SoCodeTag(sku.skuCode))]),
          const SizedBox(height: SoSpace.s12),
          Text(
            context.l10n.costPriceSellingPrice(Formatters.vnd(sku.basePrice)),
            style: context.textTheme.bodySmall?.copyWith(color: c.ink2),
          ),
          const SizedBox(height: SoSpace.s16),
          SoTextField(
            key: const Key('cost_price_input'),
            label: context.l10n.costPriceLabel,
            controller: _ctrl,
            mono: true,
            keyboardType: TextInputType.number,
            inputFormatters: const [VndInputFormatter()],
            suffixText: '₫',
            helper: context.l10n.costPriceHelp,
            onSubmitted: (_) => _save(),
          ),
          if (_error != null) ...[
            const SizedBox(height: SoSpace.s12),
            SoBanner(
              tone: SoBannerTone.danger,
              title: context.l10n.costPriceSaveFailed,
              message: _error,
            ),
          ],
        ],
      ),
    );
  }
}

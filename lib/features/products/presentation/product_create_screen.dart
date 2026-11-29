import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/input_formatters.dart';
import '../../../core/utils/validators.dart';
import '../../account/presentation/account_widgets.dart';
import '../domain/product.dart';
import 'products_providers.dart';
import '../../../l10n/l10n.dart';

/// M-32 Tạo sản phẩm mới kèm 1 SKU (POST /api/products), DESIGN.md mục 8b.
/// Nhiều SKU, ảnh, link sàn: "Sắp có" (USER_FLOWS F-S3 bước 4).
class ProductCreateScreen extends ConsumerStatefulWidget {
  const ProductCreateScreen({super.key});

  @override
  ConsumerState<ProductCreateScreen> createState() =>
      _ProductCreateScreenState();
}

class _ProductCreateScreenState extends ConsumerState<ProductCreateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _desc = TextEditingController();
  final _skuCode = TextEditingController();
  final _variant = TextEditingController();
  final _price = TextEditingController();
  bool _busy = false;

  /// Lỗi từ server: gắn vào ô mã SKU nếu nói về SKU, còn lại hiện ở đầu form.
  String? _skuError;
  String? _formError;

  List<TextEditingController> get _fields => [
    _name,
    _desc,
    _skuCode,
    _variant,
    _price,
  ];

  bool get _dirty => _fields.any((c) => c.text.trim().isNotEmpty);

  @override
  void dispose() {
    for (final c in _fields) {
      c.dispose();
    }
    super.dispose();
  }

  String? _optional(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _submit() async {
    // Phím Done ở ô giá vẫn gọi được khi nút Lưu đang khóa.
    if (_busy) return;
    setState(() => _skuError = _formError = null);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final created = await ref
          .read(productsRepositoryProvider)
          .createProduct(
            CreateProductInput(
              name: _name.text.trim(),
              description: _optional(_desc),
              skus: [
                CreateSkuInput(
                  skuCode: _skuCode.text.trim(),
                  variantName: _optional(_variant),
                  basePrice: VndInputFormatter.parse(_price.text)!.toDouble(),
                ),
              ],
            ),
          );
      ref.invalidate(productsListProvider);
      if (!mounted) return;
      showSoToast(context, context.l10n.productCreated);
      // Mở chi tiết sản phẩm mới; quay lại thì M-30 đã tải lại.
      context.pushReplacement(Routes.merchantProductDetail(created.id));
    } catch (e) {
      if (!mounted) return;
      final message = e is ApiException
          ? e.message
          : context.l10n.errCheckConnection;
      // Vượt hạn mức SKU của gói là lỗi cả form, không phải lỗi ô Mã SKU
      // (dù message có chữ "SKU").
      final skuLimit = e is ApiException && e.code == 'SKU_LIMIT_EXCEEDED';
      setState(() {
        if (!skuLimit && message.toLowerCase().contains('sku')) {
          _skuError = message;
        } else {
          _formError = message;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Back khi form đã có dữ liệu: hỏi trước khi bỏ.
  Future<void> _confirmDiscard() async {
    final discard = await showSoBottomSheet<bool>(
      context: context,
      builder: (sheetContext) => SoBottomSheet(
        title: sheetContext.l10n.productDiscardTitle,
        secondary: SoButton.secondary(
          key: const Key('discard_cancel'),
          label: sheetContext.l10n.productKeepEditing,
          onPressed: () => Navigator.pop(sheetContext, false),
        ),
        primary: SoButton.danger(
          key: const Key('discard_confirm'),
          label: sheetContext.l10n.productDiscard,
          onPressed: () => Navigator.pop(sheetContext, true),
        ),
        child: Text(
          sheetContext.l10n.productDiscardMessage,
          // context của sheet: màn tạo có thể đã đóng khi sheet còn đang đóng.
          style: sheetContext.textTheme.bodyMedium,
        ),
      ),
    );
    if ((discard ?? false) && mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _busy) return;
        _dirty ? _confirmDiscard() : context.pop();
      },
      child: Form(
        key: _formKey,
        child: SoScaffold(
          appBar: SoAppBar(title: context.l10n.productNewTitle, close: true),
          bottomBar: SoActionBar(
            // Hủy đi qua PopScope: form có dữ liệu thì hỏi trước khi bỏ.
            secondary: SoButton.secondary(
              key: const Key('product_create_cancel'),
              label: context.l10n.cancel,
              onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
            ),
            primary: SoButton(
              key: const Key('product_create_submit'),
              label: context.l10n.productSave,
              loading: _busy,
              onPressed: _submit,
            ),
          ),
          slivers: [
            // Form: dựng hết các ô một lần (không lười) để validate() thấy
            // cả ô đang nằm ngoài màn.
            SliverPadding(
              padding: SoSpace.page,
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_formError != null) ...[
                      SoBanner(
                        key: const Key('product_create_error'),
                        tone: SoBannerTone.danger,
                        title: context.l10n.productCreateFailed,
                        message: _formError,
                      ),
                      const SizedBox(height: SoSpace.s16),
                    ],
                    _Card(
                      children: [
                        SoTextField(
                          key: const Key('product_name'),
                          label: context.l10n.productNameLabel,
                          controller: _name,
                          hint: context.l10n.productNameHint,
                          textInputAction: TextInputAction.next,
                          validator: (v) => Validators.required(
                            v,
                            field: context.l10n.productNameField,
                          ),
                        ),
                        SoTextField(
                          key: const Key('product_desc'),
                          label: context.l10n.productDescription,
                          controller: _desc,
                          maxLines: 3,
                          keyboardType: TextInputType.multiline,
                        ),
                      ],
                    ),
                    const GroupTitle('SKU'),
                    Text(
                      context.l10n.productMoreSkusSoon,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: c.ink2,
                      ),
                    ),
                    const SizedBox(height: SoSpace.sectionTitle),
                    _Card(
                      children: [
                        SoTextField(
                          key: const Key('sku_code'),
                          label: context.l10n.productSkuLabel,
                          controller: _skuCode,
                          hint: 'AT-001-M',
                          helper: context.l10n.productSkuHelp,
                          mono: true,
                          errorText: _skuError,
                          inputFormatters: skuCodeFormatters,
                          textInputAction: TextInputAction.next,
                          validator: (v) => Validators.required(
                            v,
                            field: context.l10n.productSkuField,
                          ),
                        ),
                        SoTextField(
                          key: const Key('sku_variant'),
                          label: context.l10n.productVariant,
                          controller: _variant,
                          hint: context.l10n.productVariantHint,
                          textInputAction: TextInputAction.next,
                        ),
                        SoTextField(
                          key: const Key('sku_price'),
                          label: context.l10n.productPriceLabel,
                          controller: _price,
                          hint: context.l10n.exampleHint('159.000'),
                          keyboardType: TextInputType.number,
                          inputFormatters: const [VndInputFormatter()],
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                          suffixText: '₫',
                          validator: (v) => Validators.positiveVnd(
                            v,
                            field: context.l10n.productPriceField,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thẻ đặc chứa các ô nhập của một nhóm, cách nhau 16.
class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: SoSpace.card,
      decoration: SoShape.card(context.soColors),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, field) in children.indexed) ...[
            if (i > 0) const SizedBox(height: SoSpace.s16),
            field,
          ],
        ],
      ),
    );
  }
}

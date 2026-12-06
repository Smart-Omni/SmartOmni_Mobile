import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/marketplace_voucher.dart';
import 'marketplace_voucher_providers.dart';

/// Form "Tạo voucher Shopee" như web: tên (≤ 100), mã 1–5 chữ/số (viết
/// hoa), loại giảm (% kèm giảm tối đa, hoặc số tiền cố định), đơn tối thiểu,
/// số lượng, hiển thị (công khai / riêng tư), bắt đầu (mặc định bây giờ),
/// kết thúc (mặc định +30 ngày). Trả voucher vừa tạo.
Future<ShopeeVoucher?> showShopeeVoucherForm(BuildContext context) =>
    showSoBottomSheet<ShopeeVoucher>(
      context: context,
      builder: (_) => const _Form(),
    );

class _Form extends ConsumerStatefulWidget {
  const _Form();

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _percentage = TextEditingController(text: '10');
  final _maxPrice = TextEditingController();
  final _amount = TextEditingController(text: '20000');
  final _minBasket = TextEditingController();
  final _usage = TextEditingController(text: '50');
  bool _percentOff = true;
  bool _public = true;
  late DateTime _start = _now();
  late DateTime _end = _start.add(const Duration(days: 30));
  Set<VoucherFormError> _errors = const {};
  bool _busy = false;
  Object? _error;

  DateTime _now() {
    final n = ref.read(clockProvider)();
    return DateTime(n.year, n.month, n.day, n.hour, n.minute);
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _code,
      _percentage,
      _maxPrice,
      _amount,
      _minBasket,
      _usage,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final current = start ? _start : _end;
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035, 12, 31),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    final picked = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      if (start) {
        _start = picked;
      } else {
        _end = picked;
      }
      _errors = {..._errors}..remove(VoucherFormError.endBeforeStart);
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final errors = VoucherRules.validate(
      name: _name.text,
      code: _code.text,
      percentOff: _percentOff,
      percentage: _percentage.text,
      maxPrice: _maxPrice.text,
      amount: _amount.text,
      minBasket: _minBasket.text,
      usage: _usage.text,
      start: _start,
      end: _end,
    );
    setState(() {
      _errors = errors;
      _error = null;
    });
    if (errors.isNotEmpty) return;
    final draft = ShopeeVoucherDraft(
      name: _name.text,
      code: _code.text,
      percentOff: _percentOff,
      percentage: VoucherRules.whole(_percentage.text),
      maxPrice: VoucherRules.whole(_maxPrice.text)?.toDouble(),
      discountAmount: VoucherRules.whole(_amount.text)?.toDouble(),
      minBasketPrice: VoucherRules.whole(_minBasket.text)?.toDouble(),
      usageQuantity: VoucherRules.whole(_usage.text)!,
      isPublic: _public,
      startTime: _start,
      endTime: _end,
    );
    setState(() => _busy = true);
    try {
      final created = await ref
          .read(shopeeVoucherRepositoryProvider)
          .create(draft);
      if (mounted) Navigator.pop(context, created);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    }
  }

  String? _err(VoucherFormError e, String message) =>
      _errors.contains(e) ? message : null;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const number = TextInputType.number;
    final digits = [FilteringTextInputFormatter.digitsOnly];
    Widget gap() => const SizedBox(height: SoSpace.s16);
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(bottom: SoSpace.s8),
      child: Text(t, style: context.textTheme.labelLarge),
    );
    return SoBottomSheet(
      title: l10n.vchNewShopee,
      secondary: SoButton.secondary(
        key: const Key('vch_form_cancel'),
        label: l10n.cancel,
        onPressed: _busy ? null : () => Navigator.pop(context),
      ),
      primary: SoButton(
        key: const Key('vch_form_submit'),
        label: l10n.vchCreate,
        loading: _busy,
        onPressed: _submit,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoTextField(
            key: const Key('vch_name'),
            label: l10n.vchNameLabel,
            hint: l10n.vchNameHint,
            controller: _name,
            enabled: !_busy,
            inputFormatters: [LengthLimitingTextInputFormatter(100)],
            errorKey: const Key('vch_name_error'),
            errorText: _err(VoucherFormError.noName, l10n.vchErrName),
          ),
          gap(),
          SoTextField(
            key: const Key('vch_code'),
            label: l10n.vchCodeLabel,
            hint: 'VIP15',
            controller: _code,
            enabled: !_busy,
            mono: true,
            inputFormatters: [
              // Lọc ký tự trước rồi mới cắt độ dài ("vip-15" → "VIP15").
              FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
              LengthLimitingTextInputFormatter(5),
              TextInputFormatter.withFunction(
                (_, v) => v.copyWith(text: v.text.toUpperCase()),
              ),
            ],
            errorKey: const Key('vch_code_error'),
            errorText: _err(VoucherFormError.badCode, l10n.vchErrCode),
          ),
          gap(),
          label(l10n.vchDiscountType),
          SoSegmented<bool>(
            key: const Key('vch_type'),
            segments: [
              SoSegment(value: true, label: l10n.vchPercent),
              SoSegment(value: false, label: l10n.vchFixed),
            ],
            selected: _percentOff,
            onChanged: (v) => setState(() => _percentOff = v),
          ),
          gap(),
          if (_percentOff) ...[
            SoTextField(
              key: const Key('vch_percentage'),
              label: l10n.vchPercentLabel,
              controller: _percentage,
              enabled: !_busy,
              keyboardType: number,
              inputFormatters: digits,
              suffixText: '%',
              errorKey: const Key('vch_percentage_error'),
              errorText: _err(
                VoucherFormError.badPercentage,
                l10n.vchErrPercent,
              ),
            ),
            gap(),
            SoTextField(
              key: const Key('vch_max'),
              label: l10n.vchMaxLabel,
              hint: l10n.vchMaxHint,
              controller: _maxPrice,
              enabled: !_busy,
              keyboardType: number,
              inputFormatters: digits,
              suffixText: '₫',
            ),
          ] else
            SoTextField(
              key: const Key('vch_amount'),
              label: l10n.vchAmountLabel,
              controller: _amount,
              enabled: !_busy,
              keyboardType: number,
              inputFormatters: digits,
              suffixText: '₫',
              errorKey: const Key('vch_amount_error'),
              errorText: _err(VoucherFormError.badAmount, l10n.vchErrAmount),
            ),
          gap(),
          SoTextField(
            key: const Key('vch_min'),
            label: l10n.vchMinLabel,
            hint: l10n.vchMinHint,
            controller: _minBasket,
            enabled: !_busy,
            keyboardType: number,
            inputFormatters: digits,
            suffixText: '₫',
          ),
          gap(),
          SoTextField(
            key: const Key('vch_usage'),
            label: l10n.vchUsageLabel,
            controller: _usage,
            enabled: !_busy,
            keyboardType: number,
            inputFormatters: digits,
            errorKey: const Key('vch_usage_error'),
            errorText: _err(VoucherFormError.badUsage, l10n.vchErrUsage),
          ),
          gap(),
          label(l10n.vchVisibility),
          SoSegmented<bool>(
            key: const Key('vch_visibility'),
            segments: [
              SoSegment(value: true, label: l10n.vchPublic),
              SoSegment(value: false, label: l10n.vchPrivate),
            ],
            selected: _public,
            onChanged: (v) => setState(() => _public = v),
          ),
          const SizedBox(height: SoSpace.s4),
          Text(
            _public ? l10n.vchPublicHelp : l10n.vchPrivateHelp,
            style: context.textTheme.bodySmall,
          ),
          gap(),
          SoListGroup(
            children: [
              SoListRow(
                key: const Key('vch_start'),
                icon: LucideIcons.calendarClock,
                title: l10n.vchFieldStart,
                subtitle: Formatters.dateTime(_start),
                onTap: _busy ? null : () => _pick(true),
              ),
              SoListRow(
                key: const Key('vch_end_time'),
                icon: LucideIcons.calendarClock,
                title: l10n.vchFieldEnd,
                subtitle: Formatters.dateTime(_end),
                onTap: _busy ? null : () => _pick(false),
              ),
            ],
          ),
          if (_errors.contains(VoucherFormError.endBeforeStart))
            Padding(
              padding: const EdgeInsets.only(top: SoSpace.s4),
              child: Text(
                key: const Key('vch_time_error'),
                l10n.vchErrEnd,
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.soColors.danger,
                ),
              ),
            ),
          if (_error case final e?) ...[
            gap(),
            SoBanner(
              key: const Key('vch_form_error'),
              tone: SoBannerTone.danger,
              title: l10n.vchCreateFailed,
              message: AsyncValueView.errorMessage(e),
            ),
          ],
        ],
      ),
    );
  }
}

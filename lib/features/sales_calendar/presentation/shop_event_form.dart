import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../inventory/presentation/inventory_providers.dart';
import '../domain/sales_calendar.dart';
import 'calendar_ui.dart';
import 'sales_calendar_providers.dart';

/// Kết quả lưu form: câu báo + ngày bắt đầu (lịch nhảy tới tháng đó như web).
typedef ShopEventSaved = ({String message, DateTime start});

/// Form "Thêm đợt sale riêng" / "Chỉnh sửa đợt sale" như web: tên, sàn,
/// loại, ngày bắt đầu / kết thúc, giảm giá, phạm vi (mọi sản phẩm hoặc chọn
/// SKU), ghi chú, ghi đè mức tăng nhu cầu (nâng cao).
Future<ShopEventSaved?> showShopEventForm(
  BuildContext context, {
  CalendarEvent? editing,
  DateTime? date,
}) => showSoBottomSheet<ShopEventSaved>(
  context: context,
  builder: (_) => _ShopEventForm(editing: editing, date: date),
);

String shopEventTypeLabel(AppLocalizations l10n, ShopEventType t) =>
    switch (t) {
      ShopEventType.livestream => l10n.calTypeLivestream,
      ShopEventType.promotion => l10n.calTypePromotion,
      ShopEventType.campaign => l10n.calTypeCampaign,
      ShopEventType.launch => l10n.calTypeLaunch,
      ShopEventType.other => l10n.calTypeOther,
    };

class _ShopEventForm extends ConsumerStatefulWidget {
  const _ShopEventForm({this.editing, this.date});

  final CalendarEvent? editing;
  final DateTime? date;

  @override
  ConsumerState<_ShopEventForm> createState() => _ShopEventFormState();
}

class _ShopEventFormState extends ConsumerState<_ShopEventForm> {
  late final ShopEventDraft? _initial = switch (widget.editing) {
    final e? => ShopEventDraft.of(e),
    null => null,
  };
  late final _name = TextEditingController(text: _initial?.name ?? '');
  late final _discount = TextEditingController(
    text: _num(_initial?.discountPercent),
  );
  late final _uplift = TextEditingController(text: _num(_initial?.upliftPct));
  late final _details = TextEditingController(text: _initial?.details ?? '');
  late CalendarPlatform _platform = _initial?.platform ?? CalendarPlatform.both;
  late ShopEventType _type = _initial?.eventType ?? ShopEventType.livestream;
  late DateTime? _start = _initial?.startDate ?? widget.date;
  late DateTime? _end = _initial?.endDate ?? widget.date;
  late bool _skus = _initial?.appliesToSkus ?? false;
  late final Set<int> _skuIds = {...?_initial?.skuIds};
  late bool _showUplift = _initial?.upliftPct != null;
  Set<ShopEventError> _errors = const {};
  bool _busy = false;
  Object? _error;

  static String _num(double? v) => v == null ? '' : Formatters.number(v);

  @override
  void dispose() {
    _name.dispose();
    _discount.dispose();
    _uplift.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final first = DateTime(2020);
    final last = DateTime(2035, 12, 31);
    final current = (start ? _start : _end) ?? _start ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isBefore(first) ? first : current,
      firstDate: first,
      lastDate: last,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        _start = picked;
        // Như web: kết thúc không trước bắt đầu.
        if (_end == null || _end!.isBefore(picked)) _end = picked;
      } else {
        _end = picked;
      }
      _errors = const {};
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    final errors = ShopEventRules.validate(
      name: _name.text,
      start: _start,
      end: _end,
      discount: _discount.text,
      uplift: _showUplift ? _uplift.text : '',
      appliesToSkus: _skus,
      skuIds: [..._skuIds],
      details: _details.text,
    );
    setState(() {
      _errors = errors;
      _error = null;
    });
    if (errors.isNotEmpty) return;
    final draft = ShopEventDraft(
      name: _name.text,
      startDate: _start!,
      endDate: _end,
      platform: _platform,
      eventType: _type,
      discountPercent: ShopEventRules.number(_discount.text),
      upliftPct: _showUplift ? ShopEventRules.number(_uplift.text) : null,
      appliesToSkus: _skus,
      skuIds: [..._skuIds],
      details: _details.text,
    );
    setState(() => _busy = true);
    final l10n = context.l10n;
    try {
      final repo = ref.read(salesCalendarRepositoryProvider);
      final id = widget.editing?.id;
      if (id == null) {
        await repo.createEvent(draft);
      } else {
        await repo.updateEvent(id, draft);
      }
      if (!mounted) return;
      Navigator.pop<ShopEventSaved>(context, (
        message: id == null ? l10n.calEventSaved : l10n.calEventUpdated,
        start: draft.startDate,
      ));
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    }
  }

  String? _err(Map<ShopEventError, String> map) {
    for (final MapEntry(:key, :value) in map.entries) {
      if (_errors.contains(key)) return value;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final editing = widget.editing != null;
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: SoSpace.s16, bottom: SoSpace.s8),
      child: Text(text, style: context.textTheme.labelLarge),
    );
    final dateError = _err({
      ShopEventError.noStart: l10n.calErrNoStart,
      ShopEventError.endBeforeStart: l10n.calErrEndBeforeStart,
    });
    return SoBottomSheet(
      title: editing ? l10n.calEditTitle : l10n.calCreateTitle,
      secondary: SoButton.secondary(
        key: const Key('ev_cancel'),
        label: l10n.cancel,
        onPressed: _busy ? null : () => Navigator.pop(context),
      ),
      primary: SoButton(
        key: const Key('ev_submit'),
        label: editing ? l10n.calSaveChanges : l10n.calAddToCalendar,
        loading: _busy,
        onPressed: _save,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoTextField(
            key: const Key('ev_name'),
            label: l10n.calEventName,
            hint: l10n.calEventNameHint,
            controller: _name,
            enabled: !_busy,
            errorKey: const Key('ev_name_error'),
            errorText: _err({
              ShopEventError.noName: l10n.calErrNoName,
              ShopEventError.nameTooLong: l10n.calErrNameLong,
            }),
          ),
          label(l10n.calPlatformField),
          Wrap(
            spacing: SoSpace.s8,
            runSpacing: SoSpace.s8,
            children: [
              for (final p in CalendarPlatform.values)
                SoFilterChip(
                  key: Key('ev_platform_${p.code}'),
                  label: calPlatformLabel(l10n, p),
                  selected: _platform == p,
                  onSelected: () => setState(() => _platform = p),
                ),
            ],
          ),
          label(l10n.calEventTypeField),
          Wrap(
            spacing: SoSpace.s8,
            runSpacing: SoSpace.s8,
            children: [
              for (final t in ShopEventType.values)
                SoFilterChip(
                  key: Key('ev_type_${t.name}'),
                  label: shopEventTypeLabel(l10n, t),
                  selected: _type == t,
                  onSelected: () => setState(() => _type = t),
                ),
            ],
          ),
          const SizedBox(height: SoSpace.s16),
          SoListGroup(
            children: [
              SoListRow(
                key: const Key('ev_start'),
                icon: LucideIcons.calendarDays,
                title: l10n.calStartDate,
                subtitle: _start == null
                    ? l10n.calPickDate
                    : Formatters.date(_start),
                onTap: _busy ? null : () => _pick(true),
              ),
              SoListRow(
                key: const Key('ev_end'),
                icon: LucideIcons.calendarDays,
                title: l10n.calEndDate,
                subtitle: _end == null
                    ? l10n.calSameDay
                    : Formatters.date(_end),
                onTap: _busy ? null : () => _pick(false),
              ),
            ],
          ),
          if (dateError != null)
            Padding(
              padding: const EdgeInsets.only(top: SoSpace.s4),
              child: Text(
                key: const Key('ev_date_error'),
                dateError,
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.soColors.danger,
                ),
              ),
            ),
          const SizedBox(height: SoSpace.s16),
          SoTextField(
            key: const Key('ev_discount'),
            label: l10n.calDiscount,
            hint: '15',
            controller: _discount,
            enabled: !_busy,
            suffixText: '%',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            errorKey: const Key('ev_discount_error'),
            errorText: _err({
              ShopEventError.discountRange: l10n.calErrDiscount,
            }),
          ),
          label(l10n.calScopeField),
          Wrap(
            spacing: SoSpace.s8,
            children: [
              SoFilterChip(
                key: const Key('ev_scope_all'),
                label: l10n.calScopeAll,
                selected: !_skus,
                onSelected: () => setState(() => _skus = false),
              ),
              SoFilterChip(
                key: const Key('ev_scope_sku'),
                label: l10n.calScopeSku,
                selected: _skus,
                onSelected: () => setState(() => _skus = true),
              ),
            ],
          ),
          if (_skus) ...[
            const SizedBox(height: SoSpace.s8),
            _SkuPicker(
              selected: _skuIds,
              onToggle: (id) => setState(() {
                if (!_skuIds.remove(id)) _skuIds.add(id);
                _errors = {..._errors}..remove(ShopEventError.noSkus);
              }),
            ),
            if (_errors.contains(ShopEventError.noSkus))
              Padding(
                padding: const EdgeInsets.only(top: SoSpace.s4),
                child: Text(
                  key: const Key('ev_sku_error'),
                  l10n.calErrNoSkus,
                  style: context.textTheme.bodySmall?.copyWith(
                    color: context.soColors.danger,
                  ),
                ),
              ),
          ],
          const SizedBox(height: SoSpace.s16),
          SoTextField(
            key: const Key('ev_details'),
            label: l10n.calNotesField,
            hint: l10n.calNotesHint,
            controller: _details,
            enabled: !_busy,
            maxLines: 3,
            errorKey: const Key('ev_details_error'),
            errorText: _err({
              ShopEventError.detailsTooLong: l10n.calErrNotesLong,
            }),
          ),
          const SizedBox(height: SoSpace.s16),
          SoListGroup(
            children: [
              SoListRow(
                key: const Key('ev_uplift_toggle'),
                icon: LucideIcons.slidersHorizontal,
                title: l10n.calManualToggle,
                trailing: Icon(
                  _showUplift ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                  size: SoSize.iconSmall,
                  color: context.soColors.muted,
                ),
                onTap: () => setState(() => _showUplift = !_showUplift),
              ),
            ],
          ),
          if (_showUplift) ...[
            const SizedBox(height: SoSpace.s12),
            SoTextField(
              key: const Key('ev_uplift'),
              label: l10n.calManualLabel,
              helper: l10n.calManualHint,
              controller: _uplift,
              enabled: !_busy,
              suffixText: '%',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              errorKey: const Key('ev_uplift_error'),
              errorText: _err({
                ShopEventError.upliftRange: l10n.calUpliftInvalid,
              }),
            ),
          ],
          const SizedBox(height: SoSpace.s12),
          Text(l10n.calFormFootnote, style: context.textTheme.bodySmall),
          if (_error case final e?) ...[
            const SizedBox(height: SoSpace.s12),
            SoBanner(
              key: const Key('ev_error'),
              tone: SoBannerTone.danger,
              title: l10n.calSaveFailed,
              message: AsyncValueView.errorMessage(e),
            ),
          ],
        ],
      ),
    );
  }
}

/// SKU trong kho để chọn phạm vi (web đọc trang tồn kho đầu, 200 dòng).
class _SkuPicker extends ConsumerWidget {
  const _SkuPicker({required this.selected, required this.onToggle});

  final Set<int> selected;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final async = ref.watch(inventoryListProvider);
    return switch (async) {
      AsyncValue(:final value?) when value.isEmpty => Text(
        l10n.calNoSkus,
        style: context.textTheme.bodySmall,
      ),
      AsyncValue(:final value?) => SoListGroup(
        key: const Key('ev_skus'),
        children: [
          for (final s in value)
            SoListRow(
              key: Key('ev_sku_${s.skuId}'),
              title: s.skuCode,
              subtitle: [s.productName, ?s.variantName].join(' · '),
              trailing: Icon(
                selected.contains(s.skuId)
                    ? LucideIcons.squareCheck
                    : LucideIcons.square,
                size: SoSize.iconSmall,
                color: selected.contains(s.skuId)
                    ? context.soColors.brand
                    : context.soColors.muted,
              ),
              onTap: () => onToggle(s.skuId),
            ),
        ],
      ),
      AsyncError(:final error) => SoBanner(
        tone: SoBannerTone.warning,
        title: l10n.calSkusLoadFailed,
        message: AsyncValueView.errorMessage(error),
        actionLabel: l10n.retry,
        onAction: () => ref.invalidate(inventoryListProvider),
      ),
      _ => const SoListGroup(children: [SoSkeletonList(count: 2)]),
    };
  }
}

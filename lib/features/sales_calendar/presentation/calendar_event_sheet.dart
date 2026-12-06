import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../auth/presentation/auth_controller.dart' show currentRoleProvider;
import '../../order_hub/presentation/hub_actions.dart' show confirmHubAction;
import '../domain/sales_calendar.dart';
import 'calendar_ui.dart';
import 'sales_calendar_providers.dart';

/// Kết quả sheet chi tiết: câu báo khi lịch cần tải lại (đã lưu, đã bỏ
/// chọn, đã xóa), hoặc [edit] khi người dùng bấm Chỉnh sửa.
typedef CalendarSheetResult = ({String? message, bool edit});

/// Chi tiết một sự kiện (web: hộp thoại khi chạm sự kiện). `null` khi chỉ
/// xem rồi đóng.
Future<CalendarSheetResult?> showCalendarEventSheet(
  BuildContext context,
  CalendarEvent event,
) => showSoBottomSheet<CalendarSheetResult>(
  context: context,
  builder: (_) => _EventSheet(event: event),
);

class _EventSheet extends ConsumerStatefulWidget {
  const _EventSheet({required this.event});

  final CalendarEvent event;

  @override
  ConsumerState<_EventSheet> createState() => _EventSheetState();
}

class _EventSheetState extends ConsumerState<_EventSheet> {
  late final _uplift = TextEditingController(
    text: switch (widget.event.expectedUpliftPct) {
      final v? => Formatters.number(v),
      null => '',
    },
  );
  bool _showManual = false;
  bool _busy = false;
  UpliftError? _upliftError;
  Object? _error;

  CalendarEvent get _e => widget.event;

  @override
  void dispose() {
    _uplift.dispose();
    super.dispose();
  }

  /// Gọi BE rồi đóng sheet với câu báo; lỗi thì hiện trong sheet.
  Future<void> _run(Future<void> Function() call, String done) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await call();
      if (mounted) {
        Navigator.pop<CalendarSheetResult>(context, (
          message: done,
          edit: false,
        ));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    }
  }

  /// Tham gia / Không tham gia, giữ mức ghi đè đang có (như web).
  Future<void> _decide(CalendarDecision d, {double? uplift, bool keep = true}) {
    final repo = ref.read(salesCalendarRepositoryProvider);
    return _run(
      () => repo.setDecision(
        _e.templateKey!,
        decision: d,
        upliftPct: keep ? _e.expectedUpliftPct : uplift,
        notes: _e.details,
      ),
      context.l10n.calDecisionSaved,
    );
  }

  Future<void> _clear() => _run(
    () => ref
        .read(salesCalendarRepositoryProvider)
        .clearDecision(_e.templateKey!),
    context.l10n.calDecisionCleared,
  );

  Future<void> _delete() async {
    final l10n = context.l10n;
    final ok = await confirmHubAction(
      context,
      title: l10n.calDeleteConfirmTitle(_e.name),
      message: l10n.calDeleteConfirmBody,
      confirmLabel: l10n.calDeleteEvent,
      danger: true,
    );
    if (!ok || !mounted) return;
    await _run(
      () => ref.read(salesCalendarRepositoryProvider).deleteEvent(_e.id!),
      l10n.calEventDeleted,
    );
  }

  Future<void> _saveCustom() async {
    final (value, err) = CalendarRules.parseUplift(_uplift.text);
    setState(() => _upliftError = err);
    if (err != null) return;
    await _decide(
      _e.decision ?? CalendarDecision.join,
      uplift: value,
      keep: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final e = _e;
    final editable = CalendarRules.editable(e);
    return SoBottomSheet(
      title: e.name,
      secondary: editable
          ? SoButton.secondary(
              key: const Key('cal_delete'),
              label: l10n.calDeleteEvent,
              icon: LucideIcons.trash2,
              onPressed: _busy ? null : _delete,
            )
          : null,
      primary: editable
          ? SoButton(
              key: const Key('cal_edit'),
              label: l10n.calEditEvent,
              icon: LucideIcons.pencil,
              onPressed: _busy
                  ? null
                  : () => Navigator.pop<CalendarSheetResult>(context, (
                      message: null,
                      edit: true,
                    )),
            )
          : SoButton.secondary(
              key: const Key('cal_sheet_close'),
              label: l10n.close,
              onPressed: _busy ? null : () => Navigator.pop(context),
            ),
      child: Column(
        key: Key('cal_sheet_${e.eventKey}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${calPlatformLabel(l10n, e.platform)} · '
            '${calDateRange(e.startDate, e.endDate)}',
            style: context.textTheme.bodyMedium,
          ),
          ..._details(context),
          if (CalendarRules.readOnly(e)) ...[
            const SizedBox(height: SoSpace.s12),
            SoBanner(
              key: const Key('cal_live_note'),
              tone: SoBannerTone.info,
              title: l10n.calLive,
              message: l10n.calLiveReadonly,
            ),
          ],
          if (CalendarRules.showsForecast(e)) ...[
            _Forecast(event: e),
            const SizedBox(height: SoSpace.s8),
            Align(
              alignment: Alignment.centerLeft,
              child: SoButton.secondary(
                key: const Key('cal_view_forecast'),
                label: l10n.calViewForecast,
                icon: LucideIcons.chartLine,
                size: SoButtonSize.small,
                onPressed: _busy
                    ? null
                    : () {
                        final router = GoRouter.of(context);
                        Navigator.pop(context);
                        router.push(Routes.merchantAi);
                      },
              ),
            ),
          ],
          if (CalendarRules.showsImpact(e)) _Impact(event: e),
          if (CalendarRules.canDecide(e)) ..._decision(context),
          if (e.source == CalendarSource.platform) ...[
            const SizedBox(height: SoSpace.s12),
            Text(
              [
                l10n.calPlatformRefNote,
                if (e.templateKey != null) l10n.calJoinHint,
              ].join(' '),
              style: context.textTheme.bodySmall,
            ),
          ],
          if (_error case final err?) ...[
            const SizedBox(height: SoSpace.s12),
            SoBanner(
              key: const Key('cal_sheet_error'),
              tone: SoBannerTone.danger,
              title: CalendarRules.editable(e)
                  ? l10n.calDeleteFailed
                  : l10n.calDecisionFailed,
              message: AsyncValueView.errorMessage(err),
            ),
          ],
        ],
      ),
    );
  }

  /// Loại, giảm giá, phạm vi, ghi chú (web "Thông tin bổ sung").
  List<Widget> _details(BuildContext context) {
    final l10n = context.l10n;
    final e = _e;
    final rows = [
      if (e.eventType case final t?) (l10n.calDetailType, t),
      if (e.discountPercent case final d?)
        (l10n.calDetailDiscount, Formatters.percentValue(d)),
      if (e.appliesToSkus)
        (l10n.calDetailScope, l10n.calSelectedSkus(e.skuIds.length)),
      if (e.details case final n?) (l10n.calNotes, n),
    ];
    if (rows.isEmpty) return const [];
    return [
      const SizedBox(height: SoSpace.s12),
      for (final (label, value) in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: SoSpace.s4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(label, style: context.textTheme.bodySmall)),
              const SizedBox(width: SoSpace.s12),
              Flexible(
                flex: 2,
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: context.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
    ];
  }

  /// Tham gia / Không tham gia / Bỏ chọn + ghi đè mức tăng (nâng cao).
  List<Widget> _decision(BuildContext context) {
    final l10n = context.l10n;
    final e = _e;
    final d = e.decision;
    final manual = e.expectedUpliftPct;
    final auto = e.prediction?.predictedUpliftPct;
    return [
      Padding(
        padding: const EdgeInsets.only(top: SoSpace.group, bottom: SoSpace.s8),
        child: Text(l10n.calPlan, style: context.soText.title3),
      ),
      Row(
        children: [
          Expanded(
            child: d == CalendarDecision.join
                ? SoButton(
                    key: const Key('cal_join'),
                    label: l10n.calJoin,
                    icon: LucideIcons.check,
                    loading: _busy,
                    onPressed: () => _decide(CalendarDecision.join),
                  )
                : SoButton.secondary(
                    key: const Key('cal_join'),
                    label: l10n.calJoin,
                    onPressed: _busy
                        ? null
                        : () => _decide(CalendarDecision.join),
                  ),
          ),
          const SizedBox(width: SoSpace.s8),
          Expanded(
            child: d == CalendarDecision.skip
                ? SoButton(
                    key: const Key('cal_skip'),
                    label: l10n.calSkip,
                    icon: LucideIcons.x,
                    loading: _busy,
                    onPressed: () => _decide(CalendarDecision.skip),
                  )
                : SoButton.secondary(
                    key: const Key('cal_skip'),
                    label: l10n.calSkip,
                    onPressed: _busy
                        ? null
                        : () => _decide(CalendarDecision.skip),
                  ),
          ),
        ],
      ),
      if (d != null)
        Align(
          alignment: Alignment.centerLeft,
          child: SoButton.ghost(
            key: const Key('cal_clear'),
            label: l10n.calClearDecision,
            size: SoButtonSize.small,
            onPressed: _busy ? null : _clear,
          ),
        ),
      const SizedBox(height: SoSpace.s8),
      SoListGroup(
        children: [
          SoListRow(
            key: const Key('cal_manual_toggle'),
            icon: LucideIcons.slidersHorizontal,
            title: l10n.calManualToggle,
            subtitle: manual == null
                ? null
                : l10n.calManualCurrent(calUplift(manual)),
            trailing: Icon(
              _showManual ? LucideIcons.chevronUp : LucideIcons.chevronDown,
              size: SoSize.iconSmall,
              color: context.soColors.muted,
            ),
            onTap: () => setState(() => _showManual = !_showManual),
          ),
        ],
      ),
      if (_showManual) ...[
        const SizedBox(height: SoSpace.s12),
        SoTextField(
          key: const Key('cal_manual_uplift'),
          label: l10n.calManualLabel,
          hint: auto == null
              ? l10n.calManualHint
              : l10n.calManualAuto(calUplift(auto)),
          helper: l10n.calManualHint,
          controller: _uplift,
          enabled: !_busy,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          errorKey: const Key('cal_manual_error'),
          errorText: _upliftError == null ? null : l10n.calUpliftInvalid,
        ),
        const SizedBox(height: SoSpace.s8),
        Wrap(
          spacing: SoSpace.s8,
          runSpacing: SoSpace.s8,
          children: [
            SoButton.secondary(
              key: const Key('cal_manual_save'),
              label: l10n.calSaveCustom,
              size: SoButtonSize.small,
              onPressed: _busy ? null : _saveCustom,
            ),
            if (manual != null)
              SoButton.ghost(
                key: const Key('cal_manual_reset'),
                label: l10n.calResetAuto,
                size: SoButtonSize.small,
                onPressed: _busy
                    ? null
                    : () => _decide(
                        d ?? CalendarDecision.join,
                        uplift: null,
                        keep: false,
                      ),
              ),
          ],
        ),
      ],
    ];
  }
}

/// Dự báo nhu cầu: mức tăng đang dùng, độ tin cậy (khi tự động), cơ sở dự
/// báo, nhu cầu ngày thường → dự kiến.
class _Forecast extends StatelessWidget {
  const _Forecast({required this.event});

  final CalendarEvent event;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = event.prediction;
    final pct = CalendarRules.effectiveUplift(event);
    final manual = event.expectedUpliftPct != null;
    final basis = switch (p) {
      _ when manual && p != null => l10n.calManualOverride(
        calUplift(p.predictedUpliftPct),
      ),
      UpliftPrediction(basis: ForecastBasis.sameType) => l10n.calBasisSameType(
        p.sampleEventCount,
        p.sampleEventNames.isEmpty ? '' : ' (${p.sampleEventNames.join(', ')})',
      ),
      UpliftPrediction(basis: ForecastBasis.peakProfile) => l10n.calBasisPeak,
      _ => l10n.calBasisBenchmark,
    };
    return Container(
      key: const Key('cal_forecast'),
      margin: const EdgeInsets.only(top: SoSpace.s12),
      padding: SoSpace.card,
      decoration: SoShape.card(context.soColors),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: SoSpace.s8,
            runSpacing: SoSpace.s4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                manual ? l10n.calForecastCustom : l10n.calForecast,
                style: context.textTheme.labelLarge,
              ),
              const SoAiLabel(),
              if (!manual)
                SoStatusTag(
                  label: switch (p?.confidence) {
                    ForecastConfidence.high => l10n.calConfidenceHigh,
                    ForecastConfidence.medium => l10n.calConfidenceMedium,
                    _ => l10n.calConfidenceLow,
                  },
                  status: switch (p?.confidence) {
                    ForecastConfidence.high => SoStatus.success,
                    ForecastConfidence.medium => SoStatus.warning,
                    _ => SoStatus.neutral,
                  },
                ),
            ],
          ),
          const SizedBox(height: SoSpace.s8),
          Text.rich(
            key: const Key('cal_forecast_value'),
            TextSpan(
              children: [
                TextSpan(
                  text: pct == null ? l10n.calForecastNoData : calUplift(pct),
                  style: pct == null
                      ? context.textTheme.bodyMedium
                      : context.soText.metricSm,
                ),
                if (pct != null)
                  TextSpan(
                    text: '  ${l10n.calForecastUnit}',
                    style: context.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          const SizedBox(height: SoSpace.s4),
          Text(basis, style: context.textTheme.bodySmall),
          if (p?.baselineDailyUnits case final base?)
            Text(
              l10n.calBaselineVsEstimated(
                Formatters.number(base),
                Formatters.number(p!.estimatedDailyUnits ?? base),
              ),
              style: context.textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

/// Hiệu quả thực tế (sự kiện đã qua / đang diễn ra) so với ngày thường.
/// Manager không thấy số tiền: chỉ đơn, sản phẩm và % tăng.
class _Impact extends ConsumerWidget {
  const _Impact({required this.event});

  final CalendarEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final admin = ref.watch(currentRoleProvider) == UserRole.tenantAdmin;
    final async = ref.watch(calendarImpactProvider(event.eventKey));
    Widget metric(String label, String value, {Color? color}) => Padding(
      padding: const EdgeInsets.only(top: SoSpace.s8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: context.textTheme.bodySmall)),
          const SizedBox(width: SoSpace.s12),
          Text(value, style: context.soText.money.copyWith(color: color)),
        ],
      ),
    );
    final c = context.soColors;
    return Container(
      key: const Key('cal_impact'),
      margin: const EdgeInsets.only(top: SoSpace.s12),
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.calImpactTitle, style: context.textTheme.labelLarge),
          switch (async) {
            AsyncValue(:final value?) when !value.available => Padding(
              padding: const EdgeInsets.only(top: SoSpace.s8),
              child: Text(
                key: const Key('cal_impact_none'),
                l10n.calImpactNoBaseline,
                style: context.textTheme.bodySmall,
              ),
            ),
            AsyncValue(:final value?) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (admin)
                  metric(
                    l10n.calEventRevenue,
                    Formatters.vnd(value.eventRevenue),
                  ),
                metric(
                  l10n.calValidOrders,
                  l10n.calValidOrdersValue(value.eventOrders, value.eventUnits),
                ),
                if (admin)
                  metric(
                    l10n.calVsNormal,
                    Formatters.percentValue(
                      value.revenueUpliftPct,
                      signed: true,
                    ),
                    color: (value.revenueUpliftPct ?? 0) >= 0
                        ? c.success
                        : c.danger,
                  )
                else
                  metric(
                    l10n.calOrdersVsNormal,
                    Formatters.percentValue(
                      value.ordersUpliftPct,
                      signed: true,
                    ),
                    color: (value.ordersUpliftPct ?? 0) >= 0
                        ? c.success
                        : c.danger,
                  ),
                if (admin) ...[
                  const SizedBox(height: SoSpace.s8),
                  Text(
                    l10n.calDailyCompare(
                      Formatters.vnd(value.eventDailyRevenue),
                      value.baselineDays,
                      Formatters.vnd(value.baselineDailyRevenue),
                      value.partialBaseline
                          ? ' ${l10n.calPartialBaseline}'
                          : '',
                    ),
                    style: context.textTheme.bodySmall,
                  ),
                ],
                if (value.topSkus.isNotEmpty) ...[
                  const SizedBox(height: SoSpace.s12),
                  Text(l10n.calTopSkus, style: context.textTheme.bodySmall),
                  for (final s in value.topSkus)
                    Padding(
                      padding: const EdgeInsets.only(top: SoSpace.s4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              [?s.skuCode, ?s.name].join(' · '),
                              style: context.textTheme.bodyMedium,
                            ),
                          ),
                          const SizedBox(width: SoSpace.s12),
                          Text(
                            l10n.calSkuUnits(s.units),
                            style: context.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
            AsyncError(:final error) => Padding(
              padding: const EdgeInsets.only(top: SoSpace.s8),
              child: SoBanner(
                key: const Key('cal_impact_error'),
                tone: SoBannerTone.warning,
                title: l10n.calImpactFailed,
                message: AsyncValueView.errorMessage(error),
                actionLabel: l10n.retry,
                onAction: () =>
                    ref.invalidate(calendarImpactProvider(event.eventKey)),
              ),
            ),
            _ => Padding(
              padding: const EdgeInsets.only(top: SoSpace.s8),
              child: Text(
                l10n.calImpactLoading,
                style: context.textTheme.bodySmall,
              ),
            ),
          },
        ],
      ),
    );
  }
}

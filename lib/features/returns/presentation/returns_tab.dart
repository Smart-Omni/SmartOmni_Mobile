import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/shopee_return.dart';
import '../domain/warehouse_return.dart';
import 'inspection_sheet.dart';
import 'returns_providers.dart';
import 'returns_ui.dart';

/// Chip giai đoạn của tab Trả hàng (số đếm trên các yêu cầu đã tải).
List<Widget> returnStageChips(
  BuildContext context,
  ReturnsListState list, {
  required ReturnStage selected,
  required DateTime now,
  required ValueChanged<ReturnStage> onSelected,
}) {
  final l10n = context.l10n;
  final counts = ReturnRules.counts(list.returns, now);
  return [
    for (final s in ReturnStage.values)
      SoFilterChip(
        key: Key('ret_stage_${s.name}'),
        label: returnStageLabel(l10n, s),
        count: list.loading ? null : counts[s],
        selected: selected == s,
        onSelected: () => onSelected(s),
      ),
  ];
}

/// Thân tab "Trả hàng & hoàn tiền" của M-20 (như web `ReturnHubDemo`, phần
/// Shopee): lọc trạng thái ở máy chủ, chip giai đoạn + tìm trên các yêu cầu
/// đã tải, sắp hạn gần nhất trước.
List<Widget> returnsSlivers(
  BuildContext context,
  WidgetRef ref, {
  required ReturnStage stage,
  required String query,
  required DateTime now,
  required VoidCallback onResetFilters,
  required ValueChanged<String?> onStatusChanged,
}) {
  final l10n = context.l10n;
  final list = ref.watch(returnsListProvider);
  final mock = !ref.watch(returnsUseRemoteProvider);
  final visible = ReturnRules.visible(
    list.returns,
    stage: stage,
    query: query,
    now: now,
  );
  const side = EdgeInsets.symmetric(horizontal: SoSpace.screen);
  final warehouse = ref.watch(warehouseReturnsProvider);
  final byReturn = ref.watch(warehouseByReturnProvider);
  final unmatched = list.loading || warehouse.value == null
      ? const <WarehouseReturn>[]
      : WarehouseRules.unmatched(
          warehouse.value!,
          list.returns.map((r) => r.returnSn),
        );
  return [
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(
        SoSpace.screen,
        SoSpace.s8,
        SoSpace.screen,
        SoSpace.s8,
      ),
      sliver: SliverList.list(
        children: [
          if (mock) ...[
            SoMockBanner(
              key: const Key('ret_mock_banner'),
              message: l10n.retMockNote,
            ),
            const SizedBox(height: SoSpace.s12),
          ],
          Row(
            children: [
              Expanded(
                child: Text(
                  list.loading || list.error != null
                      ? l10n.retShopeeOnly
                      : '${l10n.retCount(list.total ?? list.returns.length)} · '
                            '${l10n.retShopeeOnly}',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: context.soColors.ink2,
                  ),
                ),
              ),
              const SizedBox(width: SoSpace.s12),
              SoButton.secondary(
                key: const Key('ret_status_filter'),
                label: list.status == null
                    ? l10n.retFilterStatus
                    : returnRawStatusLabel(l10n, list.status!),
                icon: LucideIcons.listFilter,
                size: SoButtonSize.small,
                onPressed: () async {
                  final picked = await _pickStatus(context, list.status);
                  if (picked == null) return;
                  onStatusChanged(picked.value);
                },
              ),
            ],
          ),
          if (warehouse case AsyncError(:final error)) ...[
            const SizedBox(height: SoSpace.s8),
            SoBanner(
              key: const Key('ret_warehouse_error'),
              tone: SoBannerTone.warning,
              title: l10n.retWarehouseLoadFailed,
              message: AsyncValueView.errorMessage(error),
              actionLabel: l10n.retry,
              onAction: () => ref.invalidate(warehouseReturnsProvider),
            ),
          ],
        ],
      ),
    ),
    if (list.loading)
      const SliverPadding(
        padding: side,
        sliver: SliverToBoxAdapter(
          child: SoListGroup(children: [SoSkeletonList(count: 5)]),
        ),
      )
    else if (list.error case final error?)
      SliverPadding(
        padding: side,
        sliver: SliverToBoxAdapter(
          child: SoEmptyState.error(
            key: const Key('ret_error'),
            title: l10n.retLoadFailed,
            message: AsyncValueView.errorMessage(error),
            actionLabel: l10n.retry,
            onAction: () => ref.read(returnsListProvider.notifier).refresh(),
          ),
        ),
      )
    else if (visible.isEmpty)
      SliverPadding(
        padding: side,
        sliver: SliverToBoxAdapter(
          child: list.returns.isEmpty && list.status == null
              ? SoEmptyState(
                  key: const Key('ret_empty'),
                  icon: LucideIcons.undo2,
                  title: l10n.retEmpty,
                  message: l10n.retEmptyHint,
                )
              : SoEmptyState(
                  key: const Key('ret_no_match'),
                  icon: LucideIcons.searchX,
                  title: l10n.retNoMatch,
                  message: l10n.ordersNoMatchHint,
                  actionLabel: l10n.hubResetFilters,
                  onAction: onResetFilters,
                ),
        ),
      )
    else
      SliverPadding(
        padding: side,
        sliver: DecoratedSliver(
          decoration: SoShape.card(context.soColors),
          sliver: SliverList.separated(
            key: const Key('ret_list'),
            itemCount: visible.length,
            separatorBuilder: (_, _) => const Divider(indent: SoSpace.s16),
            itemBuilder: (context, i) {
              final r = visible[i];
              return ReturnRow(
                key: Key('ret_row_${r.returnSn}'),
                item: r,
                now: now,
                inspection: switch (byReturn?[r.returnSn]) {
                  final w? => inspectionLabel(context, w),
                  null => null,
                },
                onTap: () => context.push(Routes.merchantReturn, extra: r),
              );
            },
          ),
        ),
      ),
    if (!list.loading && list.error == null && list.returns.isNotEmpty)
      const SliverPadding(
        padding: EdgeInsets.fromLTRB(
          SoSpace.screen,
          SoSpace.s12,
          SoSpace.screen,
          0,
        ),
        sliver: SliverToBoxAdapter(child: _ReturnsFooter()),
      ),
    if (unmatched.isNotEmpty)
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(
          SoSpace.screen,
          SoSpace.group,
          SoSpace.screen,
          0,
        ),
        sliver: SliverToBoxAdapter(child: _Unmatched(records: unmatched)),
      ),
  ];
}

/// Kiện chờ kiểm hàng không có yêu cầu trong các yêu cầu đã tải (web
/// "Đơn hoàn kho chưa khớp yêu cầu"), để vẫn kiểm được.
class _Unmatched extends ConsumerWidget {
  const _Unmatched({required this.records});

  final List<WarehouseReturn> records;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      key: const Key('ret_unmatched'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.retUnmatchedTitle, style: context.soText.title3),
        const SizedBox(height: SoSpace.s4),
        Text(l10n.retUnmatchedHint, style: context.textTheme.bodySmall),
        const SizedBox(height: SoSpace.s8),
        SoListGroup(
          children: [
            for (final r in records)
              SoListRow(
                key: Key('ret_unmatched_${r.id}'),
                icon: LucideIcons.packageCheck,
                title: r.externalReturnId ?? '#${r.id}',
                subtitle: l10n.retUnmatchedRow(
                  r.platformOrderId ?? r.orderId?.toString() ?? '—',
                  r.status ?? '—',
                ),
                trailing: Text(
                  l10n.retInspect,
                  style: context.textTheme.bodyMedium,
                ),
                onTap: () async {
                  final saved = await showInspectionSheet(context, r.id);
                  if (!saved || !context.mounted) return;
                  showSoToast(context, l10n.retInspectionSaved);
                  ref.invalidate(warehouseReturnsProvider);
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// Sheet chọn trạng thái Shopee. Trả `(value: null)` cho "Tất cả", `null`
/// khi đóng không chọn.
Future<({String? value})?> _pickStatus(BuildContext context, String? current) =>
    showSoBottomSheet<({String? value})>(
      context: context,
      builder: (sheet) {
        final l10n = sheet.l10n;
        Widget option(String? value, String label) => SoListRow(
          key: Key('ret_status_${value ?? 'all'}'),
          title: label,
          trailing: Icon(
            value == current ? LucideIcons.circleCheck : LucideIcons.circle,
            size: SoSize.iconSmall,
            color: value == current
                ? sheet.soColors.brand
                : sheet.soColors.muted,
          ),
          onTap: () => Navigator.pop(sheet, (value: value)),
        );
        return SoBottomSheet(
          title: l10n.retFilterTitle,
          child: SoListGroup(
            children: [
              option(null, l10n.retFilterAll),
              for (final s in shopeeReturnStatuses)
                option(s, returnRawStatusLabel(l10n, s)),
            ],
          ),
        );
      },
    );

/// Cuối danh sách: đang tải thêm / lỗi (Thử lại) / Tải thêm / "Đã tải N".
class _ReturnsFooter extends ConsumerWidget {
  const _ReturnsFooter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = ref.watch(returnsListProvider);
    void more() => ref.read(returnsListProvider.notifier).loadMore();
    if (s.loadingMore) {
      return const SoListGroup(children: [SoSkeletonList(count: 1)]);
    }
    if (s.moreError != null || s.more) {
      return Center(
        child: SoButton.ghost(
          key: Key(s.moreError != null ? 'ret_more_retry' : 'ret_load_more'),
          label: s.moreError != null ? l10n.retry : l10n.hubLoadMore,
          onPressed: more,
        ),
      );
    }
    return Text(
      l10n.retLoaded(s.returns.length),
      textAlign: TextAlign.center,
      style: context.textTheme.bodySmall,
    );
  }
}

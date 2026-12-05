import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../account/presentation/account_widgets.dart';
import '../domain/catalog.dart';
import 'catalog_providers.dart';
import 'sync_sheet.dart';

extension ImportRunStatusUi on ImportRunStatus {
  String label(AppLocalizations l10n) => switch (this) {
    ImportRunStatus.running => l10n.importStatusRunning,
    ImportRunStatus.completed => l10n.importStatusCompleted,
    ImportRunStatus.completedWithErrors => l10n.importStatusWithErrors,
    ImportRunStatus.stoppedSkuLimit => l10n.importStatusSkuLimit,
    ImportRunStatus.failed => l10n.importStatusFailed,
    ImportRunStatus.unknown => l10n.importStatusUnknown,
  };

  SoStatus get soStatus => switch (this) {
    ImportRunStatus.running => SoStatus.info,
    ImportRunStatus.completed => SoStatus.success,
    ImportRunStatus.completedWithErrors ||
    ImportRunStatus.stoppedSkuLimit => SoStatus.warning,
    ImportRunStatus.failed => SoStatus.danger,
    ImportRunStatus.unknown => SoStatus.neutral,
  };
}

Widget _statusTag(BuildContext context, ImportRunStatus s) =>
    SoStatusTag(label: s.label(context.l10n), status: s.soStatus);

/// Lịch sử đồng bộ (mở từ M-30): các lần đồng bộ Shopee + TikTok Shop, mới
/// nhất trước. Chạm một lần để xem lỗi và các mục chưa thành công.
class ImportRunsScreen extends ConsumerWidget {
  const ImportRunsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(importRunsProvider);
    final mock = !ref.watch(catalogUseRemoteProvider);
    final lastTiktok = ref.watch(lastTiktokSyncProvider);
    return SoScaffold(
      scrollable: !async.isLoading || async.hasValue,
      onRefresh: async.hasValue
          ? () => ref.refresh(importRunsProvider.future)
          : null,
      appBar: SoAppBar(title: context.l10n.productsHistory),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              // BE không ghi `auto-import` TikTok vào lịch sử.
              Text(
                context.l10n.importRunsTiktokNote,
                key: const Key('runs_tiktok_note'),
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.soColors.ink2,
                ),
              ),
              const SizedBox(height: SoSpace.s16),
              if (mock) ...[
                SoMockBanner(message: context.l10n.importRunsMockNote),
                const SizedBox(height: SoSpace.s16),
              ],
              if (lastTiktok != null) ...[
                _LastTiktokCard(last: lastTiktok),
                const SizedBox(height: SoSpace.s16),
              ],
              switch (async) {
                AsyncValue(value: final runs?)
                    when runs.isEmpty && lastTiktok != null =>
                  const SizedBox.shrink(),
                AsyncValue(value: final runs?) when runs.isEmpty =>
                  SoEmptyState(
                    icon: LucideIcons.history,
                    title: context.l10n.importRunsEmpty,
                    message: context.l10n.importRunsEmptyHint,
                    actionLabel: context.l10n.importRunsSyncNow,
                    onAction: () => showSyncSheet(context),
                  ),
                AsyncValue(value: final runs?) => _RunList(runs: runs),
                AsyncError(:final error) => SoEmptyState.error(
                  title: context.l10n.importRunsLoadFailed,
                  message: AsyncValueView.errorMessage(error),
                  onAction: () => ref.invalidate(importRunsProvider),
                ),
                _ => const SoListGroup(children: [SoSkeletonList(count: 4)]),
              },
            ],
          ),
        ),
      ],
    );
  }
}

/// Lần đồng bộ TikTok vừa chạy trong phiên (không có trong `import-runs`):
/// "TikTok Shop · vừa xong" + số nhập / liên kết / bỏ qua. Không chạm được.
class _LastTiktokCard extends StatelessWidget {
  const _LastTiktokCard({required this.last});

  final LastTiktokSync last;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final r = last.report;
    final when = DateTime.now().difference(last.at) < const Duration(minutes: 1)
        ? context.l10n.importRunsJustNow
        : Formatters.dateTime(last.at);
    return Container(
      key: const Key('run_tiktok_last'),
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: SoSpace.s8,
            runSpacing: SoSpace.s4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const SoChannelTag(platform: Platform.tiktokShop),
              if (r.hitSkuLimit)
                _statusTag(context, ImportRunStatus.stoppedSkuLimit),
            ],
          ),
          const SizedBox(height: SoSpace.s4),
          Text(
            '${Platform.tiktokShop.label} · $when',
            style: context.textTheme.titleMedium,
          ),
          const SizedBox(height: 2),
          Text(
            context.l10n.syncTiktokResult(
              r.importedCount,
              r.linkedExistingCount,
              r.skippedCount,
            ),
            style: context.textTheme.bodySmall?.copyWith(color: c.ink2),
          ),
        ],
      ),
    );
  }
}

class _RunList extends StatelessWidget {
  const _RunList({required this.runs});

  final List<ImportRun> runs;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: SoShape.card(context.soColors),
      child: Column(
        children: [
          for (final (i, run) in runs.indexed) ...[
            if (i > 0) const Divider(indent: SoSpace.s16),
            _RunRow(run: run),
          ],
        ],
      ),
    );
  }
}

/// Hàng: sàn + trạng thái | giờ bắt đầu | số mới · cập nhật · lỗi.
class _RunRow extends StatelessWidget {
  const _RunRow({required this.run});

  final ImportRun run;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final k = run.counters;
    return Material(
      color: c.surface,
      child: InkWell(
        key: Key('run_${run.platform.name}_${run.runId}'),
        onTap: () =>
            context.push(Routes.merchantSyncRun(run.platform.name, run.runId)),
        child: Padding(
          padding: SoSpace.card,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: SoSpace.s8,
                      runSpacing: SoSpace.s4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SoChannelTag(platform: run.platform),
                        _statusTag(context, run.status),
                      ],
                    ),
                    const SizedBox(height: SoSpace.s4),
                    Text(
                      Formatters.dateTime(run.startedAt),
                      style: context.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.importRunSummary(
                        k.productsCreated,
                        k.productsUpdated,
                        k.productsFailed,
                      ),
                      style: context.textTheme.bodySmall?.copyWith(
                        color: c.ink2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: SoSpace.s4),
              Icon(
                LucideIcons.chevronRight,
                size: SoSize.iconSmall,
                color: c.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chi tiết một lần đồng bộ: thời gian, bộ đếm, lỗi chung và các mục chưa
/// thành công (BE cắt bớt thì ghi "và N mục khác").
class ImportRunDetailScreen extends ConsumerWidget {
  const ImportRunDetailScreen({
    super.key,
    required this.platform,
    required this.runId,
  });

  final Platform? platform;
  final int runId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(importRunsProvider);
    final run = async.value
        ?.where((r) => r.platform == platform && r.runId == runId)
        .firstOrNull;
    return SoScaffold(
      scrollable: !async.isLoading || async.hasValue,
      appBar: SoAppBar(
        title: context.l10n.importRunDetailTitle,
        subtitle: [?platform?.label, '#$runId'].join(' · '),
      ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (run != null)
                _RunDetail(run: run)
              else if (async.hasError)
                SoEmptyState.error(
                  title: context.l10n.importRunsLoadFailed,
                  message: AsyncValueView.errorMessage(async.error!),
                  onAction: () => ref.invalidate(importRunsProvider),
                )
              else if (async.hasValue)
                SoEmptyState(
                  icon: LucideIcons.searchX,
                  title: context.l10n.importRunNotFound,
                )
              else
                const SoListGroup(children: [SoSkeletonList(count: 3)]),
            ],
          ),
        ),
      ],
    );
  }
}

class _RunDetail extends StatelessWidget {
  const _RunDetail({required this.run});

  final ImportRun run;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final l10n = context.l10n;
    final k = run.counters;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: SoSpace.card,
          decoration: SoShape.card(c),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: SoSpace.s8,
                runSpacing: SoSpace.s4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SoChannelTag(platform: run.platform),
                  _statusTag(context, run.status),
                ],
              ),
              const SizedBox(height: SoSpace.s12),
              _Line(l10n.importRunStarted, Formatters.dateTime(run.startedAt)),
              _Line(
                l10n.importRunFinished,
                Formatters.dateTime(run.finishedAt),
              ),
              if (run.skuLimit != null)
                _Line(l10n.importSkuLimitLabel, '${run.skuLimit}'),
            ],
          ),
        ),
        if (run.hitSkuLimit) ...[
          const SizedBox(height: SoSpace.cardGap),
          SoBanner(tone: SoBannerTone.warning, title: l10n.syncSkuLimit),
        ],
        if (run.errorMessage != null) ...[
          const SizedBox(height: SoSpace.cardGap),
          SoBanner(
            key: const Key('run_error'),
            tone: SoBannerTone.danger,
            title: l10n.importRunError,
            message: run.errorMessage,
          ),
        ],
        GroupTitle(l10n.importCounterProducts),
        _Counters(
          rows: [
            (l10n.importSeen, k.productsSeen),
            (l10n.importCreated, k.productsCreated),
            (l10n.importUpdated, k.productsUpdated),
            (l10n.importSkipped, k.productsSkipped),
            (l10n.importFailedCount, k.productsFailed),
          ],
        ),
        const GroupTitle('SKU'),
        _Counters(
          rows: [
            (l10n.importCreated, k.skusCreated),
            (l10n.importLinked, k.skusLinked),
            (l10n.importConflicted, k.skusConflicted),
            (l10n.importUnmatched, k.skusUnmatched),
          ],
        ),
        GroupTitle(l10n.importItemsTitle),
        if (run.items.isEmpty)
          Text(
            l10n.importItemsNone,
            style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
          )
        else
          Container(
            decoration: SoShape.card(c),
            child: Column(
              children: [
                for (final (i, item) in run.items.indexed) ...[
                  if (i > 0) const Divider(indent: SoSpace.s16),
                  _ItemRow(item: item),
                ],
              ],
            ),
          ),
        if (run.itemsOmitted > 0) ...[
          const SizedBox(height: SoSpace.s8),
          Text(
            l10n.importItemsOmitted(run.itemsOmitted),
            key: const Key('run_items_omitted'),
            style: context.textTheme.bodySmall?.copyWith(color: c.ink2),
          ),
        ],
      ],
    );
  }
}

/// Dòng "nhãn ........ giá trị".
class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: SoSpace.s4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.soColors.ink2,
            ),
          ),
        ),
        Text(value, style: context.textTheme.bodyMedium),
      ],
    ),
  );
}

/// Thẻ bộ đếm: mỗi dòng một chỉ số, số căn phải.
class _Counters extends StatelessWidget {
  const _Counters({required this.rows});

  final List<(String, int)> rows;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(
      SoSpace.s16,
      SoSpace.s8,
      SoSpace.s16,
      SoSpace.s12,
    ),
    decoration: SoShape.card(context.soColors),
    child: Column(
      children: [
        for (final (label, n) in rows) _Line(label, Formatters.number(n)),
      ],
    ),
  );
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});

  final ImportItem item;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final ids = [
      if (item.externalProductId != null)
        context.l10n.importItemProduct(item.externalProductId!),
      if (item.externalSkuId != null)
        context.l10n.importItemSku(item.externalSkuId!),
    ].join(' · ');
    return Padding(
      padding: SoSpace.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.outcome.isNotEmpty) ...[
            Row(children: [Flexible(child: SoCodeTag(item.outcome))]),
            const SizedBox(height: SoSpace.s4),
          ],
          if (item.message != null)
            Text(item.message!, style: context.textTheme.bodyMedium),
          if (ids.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(ids, style: context.soText.code.copyWith(color: c.muted)),
          ],
        ],
      ),
    );
  }
}

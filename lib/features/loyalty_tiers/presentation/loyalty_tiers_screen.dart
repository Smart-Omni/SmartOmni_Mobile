import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../l10n/l10n.dart';
import '../domain/loyalty_tiers.dart';
import 'loyalty_tier_providers.dart';

/// T-30 Mốc hạng theo sàn (chỉ Tenant Admin), thay màn "Phát voucher" cũ.
/// Mỗi shop đang kết nối một thẻ: danh sách mốc (tên, điểm, % giảm; TikTok
/// thêm lô mã), "Dùng gợi ý", "Thêm mốc", "Lưu". Kiểm tra trước khi lưu theo
/// [validateTiers] (cùng quy tắc BE).
class LoyaltyTiersScreen extends ConsumerWidget {
  const LoyaltyTiersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(tierSetupsProvider);
    final setups = async.value;
    final remote = ref.watch(loyaltyTiersUseRemoteProvider);
    final c = context.soColors;

    return SoScaffold(
      appBar: const SoAppBar(title: 'Mốc hạng theo sàn'),
      scrollable: setups != null || async.hasError,
      onRefresh: setups == null
          ? null
          : () async {
              ref
                ..invalidate(tierSetupsProvider)
                ..invalidate(tiktokBatchesProvider);
              await ref.read(tierSetupsProvider.future);
            },
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: setups != null
              ? SliverList.list(
                  children: [
                    if (!remote) ...[
                      const SoMockBanner(
                        message: 'Mốc hạng và lô mã là dữ liệu mẫu.',
                      ),
                      const SizedBox(height: SoSpace.s16),
                    ],
                    Text(
                      'Khách tích điểm chung một ví. Mỗi sàn có mốc và % '
                      'voucher riêng; khách đạt mốc bấm "Nhận voucher", mỗi '
                      'mốc một lần, không trừ điểm.',
                      style: context.textTheme.bodyMedium?.copyWith(
                        color: c.ink2,
                      ),
                    ),
                    const SizedBox(height: SoSpace.s16),
                    if (setups.isEmpty)
                      SoEmptyState(
                        key: const Key('tiers_no_shop'),
                        title: 'Chưa có sàn nào đang kết nối',
                        message:
                            'Kết nối Shopee hoặc TikTok Shop để đặt mốc hạng.',
                        icon: LucideIcons.link,
                        actionLabel: 'Kết nối sàn',
                        onAction: () =>
                            context.push(Routes.merchantMarketplace),
                      )
                    else
                      for (final (i, s) in setups.indexed) ...[
                        if (i > 0) const SizedBox(height: SoSpace.cardGap),
                        _ShopTiersEditor(
                          key: ValueKey('tiers_${s.connectionId}'),
                          setup: s,
                        ),
                      ],
                  ],
                )
              : async.hasError
              ? SliverToBoxAdapter(
                  child: SoEmptyState.error(
                    title: 'Không tải được mốc hạng',
                    message: async.error is ApiException
                        ? (async.error! as ApiException).message
                        : null,
                    onAction: () => ref.invalidate(tierSetupsProvider),
                  ),
                )
              : const SliverToBoxAdapter(
                  child: SoSkeleton(height: 320, radius: SoRadius.lg),
                ),
        ),
      ],
    );
  }
}

/// Một dòng mốc đang sửa: giữ controller để chữ không mất khi dựng lại.
class _Row {
  _Row(TierDraft d)
    : campaignId = d.campaignId,
      name = TextEditingController(text: d.name),
      points = TextEditingController(text: d.points),
      percent = TextEditingController(text: d.percent),
      batchTitle = d.batchTitle;

  final int? campaignId;
  final TextEditingController name;
  final TextEditingController points;
  final TextEditingController percent;
  String? batchTitle;

  TierDraft get draft => TierDraft(
    campaignId: campaignId,
    name: name.text,
    points: points.text,
    percent: percent.text,
    batchTitle: batchTitle,
  );

  void dispose() {
    name.dispose();
    points.dispose();
    percent.dispose();
  }
}

class _ShopTiersEditor extends ConsumerStatefulWidget {
  const _ShopTiersEditor({super.key, required this.setup});

  final TierSetup setup;

  @override
  ConsumerState<_ShopTiersEditor> createState() => _ShopTiersEditorState();
}

class _ShopTiersEditorState extends ConsumerState<_ShopTiersEditor> {
  late List<_Row> _rows = _fromSetup(widget.setup);
  TierValidation? _validation;
  String? _saveError;
  bool _busy = false;

  TierSetup get _setup => widget.setup;
  bool get _tiktok => _setup.platform == Platform.tiktokShop;
  String get _p => _setup.platform.name;

  static List<_Row> _fromSetup(TierSetup s) => [
    for (final t in s.tiers) _Row(TierDraft.of(t)),
  ];

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  void _replaceRows(List<TierDraft> drafts) {
    final old = _rows;
    setState(() {
      _rows = [for (final d in drafts) _Row(d)];
      _validation = null;
      _saveError = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final r in old) {
        r.dispose();
      }
    });
  }

  void _suggest() => _replaceRows(
    applySuggestion(
      _setup,
      batches: ref.read(tiktokBatchesProvider).value ?? const [],
    ),
  );

  void _add() => setState(() {
    _rows = [..._rows, _Row(const TierDraft())];
    _validation = null;
  });

  void _remove(int i) {
    final row = _rows[i];
    setState(() {
      _rows = [..._rows]..removeAt(i);
      _validation = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
  }

  Future<void> _pickBatch(int i) async {
    final picked = await showSoBottomSheet<String>(
      context: context,
      builder: (_) => _BatchSheet(selected: _rows[i].batchTitle),
    );
    if (picked != null && mounted) {
      setState(() {
        _rows[i].batchTitle = picked;
        _validation = null;
      });
    }
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final v = validateTiers(
      [for (final r in _rows) r.draft],
      _setup.platform,
      batches: _tiktok ? ref.read(tiktokBatchesProvider).value : null,
    );
    setState(() {
      _validation = v;
      _saveError = null;
    });
    if (!v.ok) return;
    setState(() => _busy = true);
    try {
      final saved = await ref
          .read(loyaltyTierRepositoryProvider)
          .save(_setup, v.tiers);
      if (!mounted) return;
      _replaceRows([for (final t in saved.tiers) TierDraft.of(t)]);
      showSoToast(context, 'Đã lưu mốc ${_setup.platform.label}');
      ref.invalidate(tierSetupsProvider);
    } on TierSaveFailure catch (e) {
      if (!mounted) return;
      setState(
        () => _saveError = switch (e.kind) {
          TierSaveFailureKind.batch => l10n.tierSaveErrBatch,
          TierSaveFailureKind.notConnected => l10n.tierSaveErrNotConnected,
          TierSaveFailureKind.invalid => l10n.tierSaveErrGeneric,
        },
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saveError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _error(int i, Set<TierIssueKind> kinds) {
    final issue = _validation?.issue(i, kinds);
    if (issue == null) return null;
    final l10n = context.l10n;
    final pct = _rows[i].draft.percentValue;
    return switch (issue.kind) {
      TierIssueKind.name => l10n.tierErrName,
      TierIssueKind.nameDuplicate => l10n.tierErrNameDup,
      TierIssueKind.points => l10n.tierErrPoints,
      TierIssueKind.pointsDuplicate => l10n.tierErrPointsDup,
      TierIssueKind.percent => l10n.tierErrPercent,
      TierIssueKind.percentWhole => l10n.tierErrPercentWhole,
      TierIssueKind.batch => l10n.tierErrBatch,
      TierIssueKind.batchDuplicate => l10n.tierErrBatchDup,
      TierIssueKind.batchPercent => l10n.tierErrBatchPercent(
        Formatters.number(issue.batchPercent),
        Formatters.number(pct),
      ),
      TierIssueKind.batchEmpty => l10n.tierErrBatchEmpty,
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final small = context.textTheme.bodySmall;
    // Tải sẵn lô mã cho "Dùng gợi ý" và kiểm tra trước khi lưu.
    if (_tiktok) ref.watch(tiktokBatchesProvider);

    return Container(
      key: Key('tiers_card_$_p'),
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoChannelTag(platform: _setup.platform),
          if (_setup.shopName != null)
            Text(_setup.shopName!, style: context.textTheme.titleMedium),
          const SizedBox(height: SoSpace.s8),
          Text(
            _tiktok
                ? 'TikTok không cho tạo mã qua API: mỗi mốc phát mã từ một lô '
                      'mã đã tạo trên Seller Center. Chọn lô có % giảm đúng '
                      'bằng % của mốc; số mã và hạn dùng lấy theo lô.'
                : 'SmartOmni tạo voucher Shopee dùng một lần cho khách, giảm '
                      'theo % (số nguyên).',
            key: Key('tiers_note_$_p'),
            style: small?.copyWith(color: c.ink2),
          ),
          if (_validation?.countInvalid ?? false) ...[
            const SizedBox(height: SoSpace.s8),
            Text(
              context.l10n.tierErrCount,
              key: Key('tiers_count_error_$_p'),
              style: small?.copyWith(color: c.danger),
            ),
          ],
          if (_rows.isEmpty) ...[
            const SizedBox(height: SoSpace.s12),
            Text(
              'Chưa có mốc. Bấm "Dùng gợi ý" để điền Gold 500 / 10%, '
              'Platinum 1000 / 20%, Diamond 1500 / 30%.',
              key: Key('tiers_empty_$_p'),
              style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
            ),
          ],
          for (final (i, r) in _rows.indexed) ...[
            const SizedBox(height: SoSpace.s12),
            if (i > 0) const Divider(height: 1),
            if (i > 0) const SizedBox(height: SoSpace.s12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SoTextField(
                    key: Key('tier_name_${_p}_$i'),
                    label: 'Tên mốc',
                    controller: r.name,
                    errorText: _error(i, const {
                      TierIssueKind.name,
                      TierIssueKind.nameDuplicate,
                    }),
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(maxTierNameLength),
                    ],
                  ),
                ),
                IconButton(
                  key: Key('tier_remove_${_p}_$i'),
                  tooltip: 'Bỏ mốc',
                  onPressed: _busy ? null : () => _remove(i),
                  icon: Icon(LucideIcons.trash2, color: c.ink2),
                ),
              ],
            ),
            const SizedBox(height: SoSpace.s8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SoTextField(
                    key: Key('tier_points_${_p}_$i'),
                    label: 'Điểm',
                    controller: r.points,
                    keyboardType: TextInputType.number,
                    mono: true,
                    errorText: _error(i, const {
                      TierIssueKind.points,
                      TierIssueKind.pointsDuplicate,
                    }),
                  ),
                ),
                const SizedBox(width: SoSpace.s12),
                Expanded(
                  child: SoTextField(
                    key: Key('tier_percent_${_p}_$i'),
                    label: '% giảm',
                    controller: r.percent,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    mono: true,
                    suffixText: '%',
                    errorText: _error(i, const {
                      TierIssueKind.percent,
                      TierIssueKind.percentWhole,
                    }),
                  ),
                ),
              ],
            ),
            if (_tiktok) ...[
              const SizedBox(height: SoSpace.s8),
              Align(
                alignment: Alignment.centerLeft,
                child: SoButton.secondary(
                  key: Key('tier_batch_${_p}_$i'),
                  label: r.batchTitle == null
                      ? 'Chọn lô mã'
                      : 'Lô mã: ${r.batchTitle}',
                  icon: LucideIcons.ticket,
                  size: SoButtonSize.small,
                  onPressed: _busy ? null : () => _pickBatch(i),
                ),
              ),
              if (_error(i, const {
                    TierIssueKind.batch,
                    TierIssueKind.batchDuplicate,
                    TierIssueKind.batchPercent,
                    TierIssueKind.batchEmpty,
                  })
                  case final err?) ...[
                const SizedBox(height: SoSpace.s4),
                Text(
                  err,
                  key: Key('tier_batch_error_${_p}_$i'),
                  style: small?.copyWith(color: c.danger),
                ),
              ],
            ],
          ],
          if (_saveError != null) ...[
            const SizedBox(height: SoSpace.s16),
            SoBanner(
              key: Key('tiers_save_error_$_p'),
              tone: SoBannerTone.danger,
              title: 'Chưa lưu được',
              message: _saveError,
            ),
          ],
          const SizedBox(height: SoSpace.s16),
          Wrap(
            spacing: SoSpace.s8,
            runSpacing: SoSpace.s8,
            children: [
              SoButton.secondary(
                key: Key('tiers_suggest_$_p'),
                label: 'Dùng gợi ý',
                icon: LucideIcons.wandSparkles,
                size: SoButtonSize.small,
                onPressed: _busy ? null : _suggest,
              ),
              SoButton.secondary(
                key: Key('tiers_add_$_p'),
                label: 'Thêm mốc',
                icon: LucideIcons.plus,
                size: SoButtonSize.small,
                onPressed: _busy || _rows.length >= maxTiers ? null : _add,
              ),
            ],
          ),
          const SizedBox(height: SoSpace.s12),
          SoButton(
            key: Key('tiers_save_$_p'),
            label: 'Lưu mốc ${_setup.platform.label}',
            loading: _busy,
            expand: true,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

/// Chọn lô mã TikTok cho một mốc: tiêu đề, mức giảm, số mã còn lại.
class _BatchSheet extends ConsumerWidget {
  const _BatchSheet({this.selected});

  final String? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(tiktokBatchesProvider);
    final batches = async.value;
    final c = context.soColors;
    return SoBottomSheet(
      key: const Key('batch_sheet'),
      title: 'Chọn lô mã TikTok',
      child: switch (batches) {
        null when async.hasError => SoEmptyState.error(
          title: 'Không tải được lô mã',
          onAction: () => ref.invalidate(tiktokBatchesProvider),
        ),
        null => const SoSkeletonList(count: 3),
        [] => Text(
          'Chưa có lô mã nào đang chạy. Tạo lô mã trên TikTok Seller Center '
          'rồi quay lại.',
          key: const Key('batch_empty'),
          style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
        ),
        final list => SoListGroup(
          children: [
            for (final (i, b) in list.indexed)
              SoListRow(
                key: Key('batch_$i'),
                title: b.title,
                subtitle: [
                  b.isPercent
                      ? 'Giảm ${Formatters.percentValue(b.discountValue)}'
                      : 'Giảm ${Formatters.vnd(b.discountValue)} (không dùng '
                            'được cho mốc %)',
                  'còn ${Formatters.number(b.freeCodes)} mã',
                ].join(' · '),
                trailing: b.title == selected
                    ? Icon(LucideIcons.check, color: c.brand)
                    : null,
                enabled: b.isPercent,
                onTap: () => Navigator.pop(context, b.title),
              ),
          ],
        ),
      },
    );
  }
}

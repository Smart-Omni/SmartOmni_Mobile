import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/support.dart';
import 'support_providers.dart';

extension TicketStatusUi on TicketStatus {
  SoStatus get soStatus => switch (this) {
    TicketStatus.open => SoStatus.warning,
    TicketStatus.inProgress => SoStatus.info,
    TicketStatus.resolved => SoStatus.success,
    TicketStatus.unknown => SoStatus.neutral,
  };
}

/// Nhãn trạng thái + "Quá hạn" + "Bảo mật" của một ticket.
List<Widget> _ticketTags(BuildContext context, SupportTicket t) => [
  SoStatusTag(label: t.status.label, status: t.status.soStatus),
  if (t.overdue)
    SoStatusTag(
      key: Key('ticket_overdue_${t.id}'),
      label: context.l10n.supportOverdue,
      status: SoStatus.danger,
    ),
  if (t.securityRelated)
    SoStatusTag(
      label: context.l10n.supportSecurityTag,
      status: SoStatus.neutral,
    ),
];

/// T-50 Yêu cầu hỗ trợ (Tenant Admin và Manager): ticket của cửa hàng, lọc
/// trạng thái trên BE (Tất cả / Mở / Đang xử lý / Đã xong), cuộn vô hạn,
/// kéo để tải lại. Chạm ticket mở chi tiết. Thanh dưới: Tạo yêu cầu.
class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends ConsumerState<SupportScreen> {
  /// Còn cách đáy chừng này thì tải trang sau.
  static const _loadMoreExtent = 600.0;

  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  SupportListNotifier get _list => ref.read(supportListProvider.notifier);

  void _maybeLoadMore() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter < _loadMoreExtent) _list.loadMore();
  }

  Future<void> _create() async {
    final created = await showSoBottomSheet<SupportTicket>(
      context: context,
      builder: (_) => const _CreateTicketSheet(),
    );
    if (created == null || !mounted) return;
    // Về "Tất cả" để thấy ngay ticket mới ở đầu.
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (ref.read(supportListProvider).filter == null) {
      unawaited(_list.refresh());
    } else {
      unawaited(_list.setFilter(null));
    }
    showSoToast(context, context.l10n.supportSent);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(supportListProvider);
    // Trang đầu không đủ dài để cuộn: tự tải tiếp.
    ref.listen(supportListProvider, (_, next) {
      if (next.hasMore && !next.loadingMore) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _maybeLoadMore();
        });
      }
    });
    final mock = !ref.watch(supportUseRemoteProvider);
    final l10n = context.l10n;

    return SoScaffold(
      controller: _scroll,
      onRefresh: state.loading ? null : _list.refresh,
      scrollable: !state.loading || state.items.isNotEmpty,
      appBar: SoAppBar(
        title: l10n.moreSupport,
        bottom: SoChipBar(
          chips: [
            for (final (filter, label) in [
              (null, l10n.supportFilterAll),
              (TicketStatus.open, l10n.ticketStatusOpen),
              (TicketStatus.inProgress, l10n.ticketStatusInProgress),
              (TicketStatus.resolved, l10n.supportFilterResolved),
            ])
              SoFilterChip(
                key: Key('ticket_filter_${filter?.name ?? 'all'}'),
                label: label,
                selected: state.filter == filter,
                onSelected: () => _list.setFilter(filter),
              ),
          ],
        ),
      ),
      bottomBar: SoActionBar(
        primary: SoButton(
          key: const Key('ticket_create'),
          label: l10n.supportCreate,
          icon: LucideIcons.plus,
          onPressed: _create,
        ),
      ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (mock) ...[
                SoMockBanner(message: l10n.supportMockNote),
                const SizedBox(height: SoSpace.s16),
              ],
              if (state.loading)
                const SoListGroup(children: [SoSkeletonList(count: 3)])
              else if (state.error case final error?)
                SoEmptyState.error(
                  key: const Key('ticket_error'),
                  title: l10n.supportLoadFailed,
                  message: AsyncValueView.errorMessage(error),
                  onAction: _list.refresh,
                )
              else if (state.items.isEmpty)
                SoEmptyState(
                  key: const Key('ticket_empty'),
                  icon: LucideIcons.lifeBuoy,
                  title: state.filter == null
                      ? l10n.supportEmpty
                      : l10n.supportEmptyFiltered,
                  message: l10n.supportEmptyHint,
                )
              else
                SoListGroup(
                  children: [
                    for (final t in state.items) _TicketRow(ticket: t),
                  ],
                ),
              _ListFooter(state: state),
            ],
          ),
        ),
      ],
    );
  }
}

/// Hàng: nhãn trạng thái (+ Quá hạn, Bảo mật), tiêu đề, "#mã · Ưu tiên ·
/// ngày tạo". Chạm mở chi tiết.
class _TicketRow extends StatelessWidget {
  const _TicketRow({required this.ticket});

  final SupportTicket ticket;

  @override
  Widget build(BuildContext context) {
    final t = ticket;
    final c = context.soColors;
    final text = context.textTheme;
    return Material(
      color: c.surface,
      child: InkWell(
        key: Key('ticket_${t.id}'),
        onTap: () => context.push(Routes.merchantSupportTicket(t.id), extra: t),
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
                      children: _ticketTags(context, t),
                    ),
                    const SizedBox(height: SoSpace.s8),
                    Text(
                      t.subject,
                      style: text.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.supportRowMeta(
                        t.code,
                        t.priority.label,
                        Formatters.dateTime(t.createdAt),
                      ),
                      key: Key('ticket_meta_${t.id}'),
                      style: text.bodySmall?.copyWith(color: c.ink2),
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

class _ListFooter extends ConsumerWidget {
  const _ListFooter({required this.state});

  final SupportListState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.loadingMore) {
      return const Padding(
        padding: EdgeInsets.only(top: SoSpace.s12),
        child: SoListGroup(children: [SoSkeletonList(count: 1)]),
      );
    }
    if (state.moreError == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: SoSpace.s12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.supportLoadMoreFailed,
              style: context.textTheme.bodySmall?.copyWith(
                color: context.soColors.ink2,
              ),
            ),
          ),
          SoButton.secondary(
            key: const Key('ticket_load_more_retry'),
            label: context.l10n.retry,
            size: SoButtonSize.small,
            onPressed: ref.read(supportListProvider.notifier).loadMore,
          ),
        ],
      ),
    );
  }
}

/// Chi tiết ticket (chỉ xem): mô tả, độ ưu tiên, hạn xử lý, ghi chú xử lý.
/// BE không có API lấy một ticket: lấy từ hàng vừa chạm, hoặc danh sách đã
/// tải.
class SupportTicketScreen extends ConsumerWidget {
  const SupportTicketScreen({super.key, required this.id, this.ticket});

  final int id;
  final SupportTicket? ticket;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final c = context.soColors;
    final t =
        ticket ??
        ref.watch(
          supportListProvider.select(
            (s) => s.items.where((t) => t.id == id).firstOrNull,
          ),
        );
    return SoScaffold(
      appBar: SoAppBar(
        title: l10n.supportDetailTitle,
        subtitle: '#$id',
        subtitleIsCode: true,
      ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: t == null
                ? [
                    SoEmptyState(
                      icon: LucideIcons.lifeBuoy,
                      title: l10n.supportNotFound,
                    ),
                  ]
                : [
                    Container(
                      padding: SoSpace.card,
                      decoration: SoShape.card(c),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: SoSpace.s8,
                            runSpacing: SoSpace.s4,
                            children: _ticketTags(context, t),
                          ),
                          const SizedBox(height: SoSpace.s8),
                          Text(t.subject, style: context.textTheme.titleLarge),
                          const SizedBox(height: SoSpace.s8),
                          Text(
                            t.description,
                            key: const Key('ticket_description_text'),
                            style: context.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: SoSpace.s16),
                    Container(
                      padding: SoSpace.card,
                      decoration: SoShape.card(c),
                      child: Column(
                        children: [
                          _Field(
                            label: l10n.supportPriority,
                            value: t.priority.label,
                          ),
                          _Field(
                            key: const Key('ticket_sla'),
                            label: l10n.supportSlaDue,
                            value: Formatters.dateTime(t.slaDueAt),
                            danger: t.overdue,
                          ),
                          _Field(
                            label: l10n.supportCreatedAt,
                            value: Formatters.dateTime(t.createdAt),
                          ),
                          if (t.resolvedAt != null)
                            _Field(
                              label: l10n.supportResolvedAt,
                              value: Formatters.dateTime(t.resolvedAt),
                            ),
                          if (t.securityRelated)
                            _Field(
                              label: l10n.supportSecurityField,
                              value: l10n.yes,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: SoSpace.group),
                    Text(
                      l10n.supportResolutionNote,
                      style: context.textTheme.titleMedium,
                    ),
                    const SizedBox(height: SoSpace.s8),
                    Container(
                      key: const Key('ticket_resolution'),
                      width: double.infinity,
                      padding: SoSpace.card,
                      decoration: SoShape.card(c),
                      child: Text(
                        t.resolutionNote ?? l10n.supportNoResolution,
                        style: context.textTheme.bodyMedium?.copyWith(
                          color: t.resolutionNote == null ? c.ink2 : c.ink,
                        ),
                      ),
                    ),
                  ],
          ),
        ),
      ],
    );
  }
}

/// Dòng "nhãn ……… giá trị" trong thẻ chi tiết.
class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.label,
    required this.value,
    this.danger = false,
  });

  final String label;
  final String value;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: SoSpace.s4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
            ),
          ),
          const SizedBox(width: SoSpace.s12),
          Flexible(
            child: Text(
              danger ? context.l10n.supportOverdueValue(value) : value,
              textAlign: TextAlign.end,
              style: context.textTheme.bodyMedium?.copyWith(
                color: danger ? c.danger : c.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sheet "Tạo yêu cầu": tiêu đề, mô tả nhiều dòng, độ ưu tiên (mặc định
/// Trung bình), công tắc "Liên quan bảo mật".
class _CreateTicketSheet extends ConsumerStatefulWidget {
  const _CreateTicketSheet();

  @override
  ConsumerState<_CreateTicketSheet> createState() => _CreateTicketSheetState();
}

class _CreateTicketSheetState extends ConsumerState<_CreateTicketSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  var _priority = TicketPriority.medium;
  var _security = false;
  bool _busy = false;
  Object? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final ticket = await ref
          .read(supportRepositoryProvider)
          .create(
            NewTicket(
              subject: _title.text,
              description: _description.text,
              priority: _priority,
              securityRelated: _security,
            ),
          );
      if (mounted) Navigator.pop(context, ticket);
    } catch (e) {
      // Giữ nguyên chữ đã nhập để gửi lại.
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Form(
      key: _formKey,
      child: SoBottomSheet(
        title: l10n.supportCreateTitle,
        secondary: SoButton.secondary(
          key: const Key('ticket_cancel'),
          label: l10n.cancel,
          onPressed: _busy ? null : () => Navigator.pop(context),
        ),
        primary: SoButton(
          key: const Key('ticket_submit'),
          label: l10n.supportSend,
          loading: _busy,
          onPressed: _submit,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error case final error?) ...[
              SoBanner(
                key: const Key('ticket_submit_error'),
                tone: SoBannerTone.danger,
                title: l10n.supportSendFailed,
                message: AsyncValueView.errorMessage(error),
              ),
              const SizedBox(height: SoSpace.s16),
            ],
            SoTextField(
              key: const Key('ticket_title'),
              label: l10n.supportTitleField,
              hint: l10n.supportTitleHint,
              controller: _title,
              textInputAction: TextInputAction.next,
              inputFormatters: [
                LengthLimitingTextInputFormatter(ticketTitleMax),
              ],
              validator: validateTicketTitle,
            ),
            const SizedBox(height: SoSpace.s16),
            SoTextField(
              key: const Key('ticket_description'),
              label: l10n.productDescription,
              hint: l10n.supportDescriptionHint,
              controller: _description,
              maxLines: 4,
              keyboardType: TextInputType.multiline,
              inputFormatters: [
                LengthLimitingTextInputFormatter(ticketDescriptionMax),
              ],
              validator: validateTicketDescription,
            ),
            const SizedBox(height: SoSpace.s16),
            Text(l10n.supportPriority, style: context.textTheme.titleSmall),
            const SizedBox(height: SoSpace.s8),
            Wrap(
              spacing: SoSpace.s8,
              runSpacing: SoSpace.s8,
              children: [
                for (final p in TicketPriority.values)
                  SoFilterChip(
                    key: Key('ticket_priority_${p.name}'),
                    label: p.label,
                    selected: _priority == p,
                    onSelected: _busy
                        ? null
                        : () => setState(() => _priority = p),
                  ),
              ],
            ),
            const SizedBox(height: SoSpace.s8),
            Text(
              l10n.supportPriorityHint,
              style: context.textTheme.bodySmall?.copyWith(
                color: context.soColors.ink2,
              ),
            ),
            const SizedBox(height: SoSpace.s12),
            MergeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.supportSecurityField,
                          style: context.textTheme.bodyLarge,
                        ),
                        Text(
                          l10n.supportSecurityHint,
                          style: context.textTheme.bodySmall?.copyWith(
                            color: context.soColors.ink2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: SoSpace.s8),
                  Switch(
                    key: const Key('ticket_security'),
                    value: _security,
                    onChanged: _busy
                        ? null
                        : (v) => setState(() => _security = v),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

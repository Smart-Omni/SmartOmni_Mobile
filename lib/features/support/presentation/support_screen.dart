import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/formatters.dart';
import '../domain/support.dart';
import 'support_providers.dart';
import '../../../l10n/l10n.dart';

/// T-50 Yêu cầu hỗ trợ (chỉ Tenant Admin, chặn ở `resolveRedirect`).
///
/// Segmented "Chưa xong / Đã giải quyết" có số đếm; hàng ticket là khối tĩnh
/// (chưa có màn chi tiết). Thanh dưới: Tạo yêu cầu (tiêu đề + mô tả); gửi xong
/// chuyển về tab "Chưa xong", ticket mới ở đầu.
class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends ConsumerState<SupportScreen> {
  final _scroll = ScrollController();
  bool _showDone = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final created = await showSoBottomSheet<SupportTicket>(
      context: context,
      builder: (_) => const _CreateTicketSheet(),
    );
    if (created == null || !mounted) return;
    setState(() => _showDone = false);
    if (_scroll.hasClients) _scroll.jumpTo(0);
    showSoToast(context, context.l10n.supportSent(created.code));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(supportTicketsProvider);
    final tickets = async.value;
    final (open, done) = splitTickets(tickets ?? const []);

    return SoScaffold(
      controller: _scroll,
      scrollable: tickets != null || async.hasError,
      appBar: SoAppBar(title: context.l10n.moreSupport),
      bottomBar: SoActionBar(
        primary: SoButton(
          key: const Key('ticket_create'),
          label: context.l10n.supportCreate,
          icon: LucideIcons.plus,
          onPressed: _create,
        ),
      ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              SoMockBanner(message: context.l10n.supportMockNote),
              const SizedBox(height: SoSpace.s16),
              SoSegmented<bool>(
                key: const Key('ticket_tabs'),
                selected: _showDone,
                onChanged: (v) => setState(() => _showDone = v),
                segments: [
                  SoSegment(
                    value: false,
                    label: tickets == null
                        ? context.l10n.supportOpen
                        : context.l10n.supportOpenCount(open.length),
                  ),
                  SoSegment(
                    value: true,
                    label: tickets == null
                        ? context.l10n.inboxResolved
                        : context.l10n.supportResolvedCount(done.length),
                  ),
                ],
              ),
              const SizedBox(height: SoSpace.s16),
              if (tickets != null)
                _List(tickets: _showDone ? done : open, done: _showDone)
              else if (async.hasError && !async.isLoading)
                SoEmptyState.error(
                  key: const Key('ticket_error'),
                  title: context.l10n.supportLoadFailed,
                  message: context.l10n.errCheckConnection,
                  onAction: () => ref.invalidate(supportTicketsProvider),
                )
              else
                const SoSkeletonList(count: 3),
            ],
          ),
        ),
      ],
    );
  }
}

class _List extends StatelessWidget {
  const _List({required this.tickets, required this.done});

  final List<SupportTicket> tickets;
  final bool done;

  @override
  Widget build(BuildContext context) {
    if (tickets.isEmpty) {
      return SoEmptyState(
        key: const Key('ticket_empty'),
        icon: LucideIcons.lifeBuoy,
        title: done
            ? context.l10n.supportNoResolved
            : context.l10n.supportNoOpen,
        message: done ? null : context.l10n.supportEmptyHint,
      );
    }
    return SoListGroup(
      children: [for (final t in tickets) _TicketRow(ticket: t)],
    );
  }
}

/// Khối tĩnh (không bấm được): mã + thời gian + nhãn, tiêu đề, trả lời cuối.
class _TicketRow extends StatelessWidget {
  const _TicketRow({required this.ticket});

  final SupportTicket ticket;

  @override
  Widget build(BuildContext context) {
    final t = ticket;
    final c = context.soColors;
    final text = context.textTheme;
    final reply = t.lastReply;
    final status = switch (t.status) {
      TicketStatus.open => SoStatus.warning,
      TicketStatus.inProgress => SoStatus.info,
      TicketStatus.resolved => SoStatus.success,
    };
    return Container(
      key: Key('ticket_${t.id}'),
      color: c.surface,
      padding: SoSpace.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SoCodeTag(t.code),
              const SizedBox(width: SoSpace.s8),
              Expanded(
                child: Text(
                  Formatters.dateTime(t.updatedAt),
                  style: text.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: SoSpace.s8),
              SoStatusTag(label: t.status.label, status: status),
            ],
          ),
          const SizedBox(height: SoSpace.s8),
          Text(
            t.title,
            style: text.titleMedium,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: SoSpace.s4),
          Text.rich(
            reply == null
                ? TextSpan(text: context.l10n.supportNoReply)
                : TextSpan(
                    children: [
                      TextSpan(
                        text: reply.author == ReplyAuthor.support
                            ? context.l10n.supportReplyPrefix
                            : context.l10n.youPrefix,
                        style: TextStyle(
                          color: c.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      TextSpan(text: reply.text),
                    ],
                  ),
            key: Key('ticket_reply_${t.id}'),
            style: text.bodyMedium?.copyWith(color: c.ink2),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Sheet "Tạo yêu cầu": tiêu đề (≤ 120) + mô tả (≤ 2.000).
class _CreateTicketSheet extends ConsumerStatefulWidget {
  const _CreateTicketSheet();

  @override
  ConsumerState<_CreateTicketSheet> createState() => _CreateTicketSheetState();
}

class _CreateTicketSheetState extends ConsumerState<_CreateTicketSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _failed = false);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final ticket = await ref
          .read(supportRepositoryProvider)
          .create(
            title: _title.text.trim(),
            description: _description.text.trim(),
          );
      ref.invalidate(supportTicketsProvider);
      if (mounted) Navigator.pop(context, ticket);
    } catch (_) {
      // Giữ nguyên chữ đã nhập để gửi lại.
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: SoBottomSheet(
        title: context.l10n.supportCreateTitle,
        secondary: SoButton.secondary(
          key: const Key('ticket_cancel'),
          label: context.l10n.cancel,
          onPressed: _busy ? null : () => Navigator.pop(context),
        ),
        primary: SoButton(
          key: const Key('ticket_submit'),
          label: context.l10n.supportSend,
          loading: _busy,
          onPressed: _submit,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_failed) ...[
              SoBanner(
                key: const Key('ticket_submit_error'),
                tone: SoBannerTone.danger,
                title: context.l10n.supportSendFailed,
                message: context.l10n.errCheckConnection,
              ),
              const SizedBox(height: SoSpace.s16),
            ],
            SoTextField(
              key: const Key('ticket_title'),
              label: context.l10n.supportTitleField,
              hint: context.l10n.supportTitleHint,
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
              label: context.l10n.productDescription,
              hint: context.l10n.supportDescriptionHint,
              controller: _description,
              maxLines: 4,
              keyboardType: TextInputType.multiline,
              inputFormatters: [
                LengthLimitingTextInputFormatter(ticketDescriptionMax),
              ],
              validator: validateTicketDescription,
            ),
          ],
        ),
      ),
    );
  }
}

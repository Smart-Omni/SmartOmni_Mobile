import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../orders/domain/order.dart';
import '../../orders/presentation/order_ui.dart';
import '../../orders/presentation/orders_providers.dart';
import '../domain/inbox.dart';
import 'attach_order_sheet.dart';
import 'inbox_providers.dart';
import '../../../l10n/l10n.dart';

/// M-61 Hội thoại (DESIGN.md mục 8b), bản khiếu nại và bản thường: banner
/// hạn phản hồi (khiếu nại), thẻ đơn liên quan, tin nhắn, ô soạn kính.
/// Không có trả lời nhanh; AI không soạn hay gửi thay.
class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen({super.key, required this.conversationId});

  final int conversationId;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen> {
  final _scroll = ScrollController();
  final _input = TextEditingController();

  /// Tin vừa gửi chưa được sàn xác nhận: đang gửi, hoặc chưa rõ (lỗi / quá
  /// [sendTimeout]).
  final List<Message> _pending = [];
  int _localId = -1;
  bool _resolving = false;

  int get _id => widget.conversationId;
  bool get _sending => _pending.any((m) => m.status == MessageStatus.sending);

  @override
  void initState() {
    super.initState();
    unawaited(_markRead());
  }

  @override
  void dispose() {
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  Future<void> _markRead() async {
    try {
      await ref.read(inboxRepositoryProvider).markRead(_id);
      ref.invalidate(conversationsProvider);
    } catch (_) {
      // Không đánh dấu được thì để lần mở sau; màn vẫn tự báo lỗi tải.
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    final draft = Message(
      id: _localId--,
      fromCustomer: false,
      text: text,
      sentAt: ref.read(clockProvider)(),
      status: MessageStatus.sending,
    );
    setState(() {
      _pending.add(draft);
      _input.clear();
    });
    _scrollToEnd();
    try {
      await ref
          .read(inboxRepositoryProvider)
          .sendMessage(_id, text)
          .timeout(sendTimeout);
      ref
        ..invalidate(conversationsProvider)
        ..invalidate(messagesProvider(_id));
      await ref.read(messagesProvider(_id).future);
      if (!mounted) return;
      setState(() => _pending.remove(draft));
      _scrollToEnd();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        final i = _pending.indexOf(draft);
        if (i >= 0) {
          _pending[i] = draft.copyWith(status: MessageStatus.unknown);
        }
      });
    }
  }

  Future<void> _resolve() async {
    setState(() => _resolving = true);
    try {
      await ref.read(inboxRepositoryProvider).resolve(_id);
      ref
        ..invalidate(conversationProvider(_id))
        ..invalidate(conversationsProvider);
      if (mounted) showSoToast(context, context.l10n.inboxMarkedResolved);
    } catch (e) {
      if (mounted) showSoToast(context, AsyncValueView.errorMessage(e));
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  Future<void> _attach(Conversation conv) async {
    final order = await showAttachOrderSheet(context, conv);
    if (order == null || !mounted) return;
    ref.invalidate(conversationProvider(_id));
    showSoToast(context, context.l10n.inboxOrderLinked(order.platformOrderId));
  }

  @override
  Widget build(BuildContext context) {
    final convAsync = ref.watch(conversationProvider(_id));
    final msgAsync = ref.watch(messagesProvider(_id));
    final conv = convAsync.value;
    final now = ref.watch(clockProvider)();

    ref.listen(messagesProvider(_id), (prev, next) {
      if (prev?.hasValue != true && next.hasValue) _scrollToEnd();
    });

    return SoScaffold(
      controller: _scroll,
      scrollable: convAsync.hasValue || convAsync.hasError,
      appBar: SoAppBar(
        title: conv?.customerName ?? context.l10n.inboxConversation,
        channel: conv?.platform,
        actions: [
          if (conv != null && !conv.resolved)
            TextButton(
              key: const Key('conversation_resolve'),
              onPressed: _resolving ? null : _resolve,
              child: Text(context.l10n.inboxResolved),
            ),
          const SizedBox(width: SoSpace.s8),
        ],
      ),
      bottomBar: conv == null
          ? null
          : SoChatComposer(
              controller: _input,
              sending: _sending,
              onSend: _send,
              onPhoto: () => showSoToast(context, context.l10n.inboxPhotoSoon),
            ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: switch (convAsync) {
            AsyncData(value: final conv) => SliverList.list(
              children: [
                SoMockBanner(message: context.l10n.inboxMockNote),
                const SizedBox(height: SoSpace.s16),
                if (conv.showsDeadline) ...[
                  SoBanner(
                    key: const Key('conversation_deadline'),
                    tone: SoBannerTone.danger,
                    title: responseDueLabel(conv.responseDueAt!, now: now),
                    message: context.l10n.inboxComplaintLocked,
                  ),
                  const SizedBox(height: SoSpace.cardGap),
                ],
                _RelatedOrder(
                  orderId: conv.orderId,
                  onAttach: () => _attach(conv),
                ),
                const SizedBox(height: SoSpace.group),
                switch (msgAsync) {
                  AsyncData(:final value) => _MessageList(
                    messages: [...value, ..._pending],
                    now: now,
                  ),
                  AsyncError(:final error) => SoEmptyState.error(
                    title: context.l10n.inboxMessagesLoadFailed,
                    message: AsyncValueView.errorMessage(error),
                    onAction: () => ref.invalidate(messagesProvider(_id)),
                  ),
                  _ => const _MessagesSkeleton(),
                },
              ],
            ),
            AsyncError(:final error) => SliverToBoxAdapter(
              child: SoEmptyState.error(
                title: context.l10n.inboxConversationLoadFailed,
                message: AsyncValueView.errorMessage(error),
                onAction: () => ref.invalidate(conversationProvider(_id)),
              ),
            ),
            _ => const SliverToBoxAdapter(child: _MessagesSkeleton()),
          },
        ),
      ],
    );
  }
}

/// Thẻ đơn liên quan (mã, trạng thái, sản phẩm) + "Đổi"; chưa gắn đơn thì
/// thẻ viền nét đứt + "Tìm đơn".
class _RelatedOrder extends ConsumerWidget {
  const _RelatedOrder({required this.orderId, required this.onAttach});

  final int? orderId;

  /// Mở sheet gắn đơn ("Đổi" / "Tìm đơn").
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (orderId == null) return _NoOrderCard(onAttach: onAttach);
    final async = ref.watch(inboxOrdersProvider);
    return switch (async) {
      AsyncData(:final value) => switch (value.items.where(
        (o) => o.id == orderId,
      )) {
        final found when found.isNotEmpty => _OrderCard(
          order: found.first,
          onAttach: onAttach,
        ),
        _ => _NoOrderCard(onAttach: onAttach),
      },
      AsyncError() => _NoOrderCard(onAttach: onAttach),
      _ => const SoListGroup(children: [SoSkeletonList(count: 1)]),
    };
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order, required this.onAttach});

  final Order order;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.soColors;
    // Đơn ở đây là đơn mẫu. Khi M-21 đã gọi BE thật, không mở M-21 từ đây:
    // "Chuẩn bị hàng" sẽ gửi id đơn mẫu lên BE.
    final canOpen = !ref.watch(ordersUseRemoteProvider);
    return Container(
      key: const Key('conversation_order'),
      clipBehavior: Clip.antiAlias,
      decoration: SoShape.card(c),
      child: Material(
        color: c.surface,
        child: InkWell(
          onTap: canOpen
              ? () => context.push(Routes.merchantOrderDetail, extra: order)
              : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              SoSpace.s16,
              SoSpace.s12,
              SoSpace.s4,
              SoSpace.s12,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.inboxRelatedOrder,
                        style: context.textTheme.bodySmall,
                      ),
                      const SizedBox(height: SoSpace.s4),
                      Row(
                        children: [
                          Flexible(child: SoCodeTag(order.platformOrderId)),
                          const SizedBox(width: SoSpace.s8),
                          SoStatusTag(
                            label: order.status.label,
                            status: order.status.soStatus,
                          ),
                        ],
                      ),
                      const SizedBox(height: SoSpace.s8),
                      Text(
                        order.productSummary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  key: const Key('conversation_change_order'),
                  onPressed: onAttach,
                  child: Text(context.l10n.inboxChange),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoOrderCard extends StatelessWidget {
  const _NoOrderCard({required this.onAttach});

  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return CustomPaint(
      key: const Key('conversation_no_order'),
      painter: _DashedBorderPainter(color: c.fillStrong),
      child: Padding(
        padding: SoSpace.card,
        child: Row(
          children: [
            Icon(LucideIcons.receiptText, color: c.ink2),
            const SizedBox(width: SoSpace.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.inboxNoOrder,
                    style: context.textTheme.titleMedium,
                  ),
                  Text(
                    context.l10n.inboxNoOrderHint,
                    style: context.textTheme.bodySmall?.copyWith(color: c.ink2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: SoSpace.s12),
            SoButton.secondary(
              key: const Key('conversation_find_order'),
              label: context.l10n.ordersSearch,
              size: SoButtonSize.small,
              onPressed: onAttach,
            ),
          ],
        ),
      ),
    );
  }
}

/// Viền nét đứt 1.5px bo `lg` cho thẻ "Chưa gắn đơn".
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color});

  final Color color;

  static const double _dash = 6;
  static const double _gap = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.75),
          const Radius.circular(SoRadius.lg),
        ),
      );
    for (final ui.PathMetric metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += _dash + _gap) {
        canvas.drawPath(metric.extractPath(d, d + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => old.color != color;
}

class _MessageList extends StatelessWidget {
  const _MessageList({required this.messages, required this.now});

  final List<Message> messages;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('conversation_messages'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, m) in messages.indexed) ...[
          if (i > 0) const SizedBox(height: SoSpace.s12),
          _Bubble(key: Key('message_${m.id}'), message: m, now: now),
        ],
      ],
    );
  }
}

/// Bong bóng tin: khách bên trái (thẻ trắng), shop bên phải (brand). Dưới
/// bong bóng: người gửi · giờ · trạng thái.
class _Bubble extends StatelessWidget {
  const _Bubble({super.key, required this.message, required this.now});

  final Message message;
  final DateTime now;

  String _time(DateTime at) {
    final day = inboxTimeLabel(at, now: now);
    final hm = Formatters.time(at);
    return day == hm ? hm : '$day $hm';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final m = message;
    final mine = !m.fromCustomer;
    final unsupported = m.text == null;
    final meta = mine
        ? [
            m.senderName ?? context.l10n.you,
            if (m.status != MessageStatus.sending) _time(m.sentAt),
            switch (m.status) {
              MessageStatus.sending => context.l10n.inboxSending,
              MessageStatus.sent => context.l10n.inboxSent,
              MessageStatus.unknown => null,
            },
          ].nonNulls.join(' · ')
        : _time(m.sentAt);

    return SoChatBubble(
      mine: mine,
      tone: unsupported ? SoChatTone.muted : SoChatTone.normal,
      below: [
        Text(
          meta,
          key: Key('message_meta_${m.id}'),
          style: context.textTheme.bodySmall?.copyWith(color: c.muted),
        ),
        if (m.status == MessageStatus.unknown)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.triangleAlert, size: 14, color: c.warning),
              const SizedBox(width: SoSpace.s4),
              Flexible(
                child: Text(
                  context.l10n.inboxUnknownSent,
                  key: Key('message_unknown_${m.id}'),
                  textAlign: TextAlign.end,
                  style: context.textTheme.bodySmall?.copyWith(
                    color: c.warning,
                  ),
                ),
              ),
            ],
          ),
      ],
      child: unsupported
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.fileX),
                const SizedBox(width: SoSpace.s8),
                Flexible(
                  child: Text(
                    context.l10n.inboxUnsupported,
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: c.ink2,
                    ),
                  ),
                ),
              ],
            )
          : Text(m.text!),
    );
  }
}

class _MessagesSkeleton extends StatelessWidget {
  const _MessagesSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: SoSkeleton(width: 220, height: 48, radius: SoRadius.lg),
        ),
        SizedBox(height: SoSpace.s12),
        Align(
          alignment: Alignment.centerRight,
          child: SoSkeleton(width: 180, height: 48, radius: SoRadius.lg),
        ),
        SizedBox(height: SoSpace.s12),
        Align(
          alignment: Alignment.centerLeft,
          child: SoSkeleton(width: 240, height: 48, radius: SoRadius.lg),
        ),
      ],
    );
  }
}

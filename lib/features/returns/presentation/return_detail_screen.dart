import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../order_hub/presentation/hub_actions.dart' show confirmHubAction;
import '../../order_hub/presentation/hub_ui.dart' show HubToneStatus;
import '../domain/shopee_return.dart';
import '../domain/warehouse_return.dart';
import 'dispute_sheet.dart';
import 'inspection_sheet.dart';
import 'return_actions.dart';
import 'returns_providers.dart';
import 'returns_ui.dart';

/// M-23 Chi tiết yêu cầu trả hàng Shopee (web: hộp thoại chi tiết của
/// `ReturnHubDemo`). Yêu cầu truyền từ danh sách; màn đọc lại
/// `GET returns/{returnSn}` để có bản mới nhất, lỗi thì vẫn hiện dữ liệu từ
/// danh sách kèm banner + Thử lại.
///
/// Thao tác theo trạng thái như web: Chấp nhận hoàn tiền, Đề xuất hoàn một
/// phần, Khiếu nại (kèm ảnh). Mỗi lúc một thao tác; xong thì báo và tải lại danh sách + chi tiết.
class ReturnDetailScreen extends ConsumerStatefulWidget {
  const ReturnDetailScreen({super.key, required this.item});

  final ShopeeReturn item;

  @override
  ConsumerState<ReturnDetailScreen> createState() => _ReturnDetailScreenState();
}

enum _Action { accept, offer, dispute }

class _ReturnDetailScreenState extends ConsumerState<ReturnDetailScreen> {
  _Action? _busy;

  /// Sheet đang mở: khóa nút, không quay loading.
  bool _asking = false;

  bool get _locked => _busy != null || _asking;

  Future<void> _reload() async {
    ref.invalidate(returnDetailProvider(widget.item.returnSn));
    await ref.read(returnsListProvider.notifier).refresh();
  }

  Future<T> _ask<T>(Future<T> Function() open) async {
    setState(() => _asking = true);
    try {
      return await open();
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  /// Chạy [body] (đã xác nhận), báo kết quả hoặc lỗi, rồi tải lại.
  Future<void> _run(
    _Action action,
    Future<String> Function() body, {
    required String rejected,
  }) async {
    if (_busy != null) return;
    setState(() => _busy = action);
    try {
      final message = await body();
      if (mounted) showSoToast(context, message);
      await _reload();
    } catch (e) {
      if (mounted) showSoToast(context, returnActionError(e, rejected));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _accept(ShopeeReturn r) async {
    if (_locked) return;
    final l10n = context.l10n;
    final ok = await _ask(
      () => confirmHubAction(
        context,
        title: l10n.retAccept,
        message: l10n.retAcceptMessage(
          r.returnSn,
          Formatters.vnd(r.refundAmount),
        ),
        confirmLabel: l10n.retAccept,
      ),
    );
    if (!ok || !mounted) return;
    await _run(_Action.accept, () async {
      await ref.read(returnsRepositoryProvider).confirm(r.returnSn);
      return l10n.retAccepted(r.returnSn);
    }, rejected: l10n.retActionRejected);
  }

  /// Sheet tự gửi và báo lỗi tại chỗ; xong thì báo + tải lại.
  Future<void> _offer(ShopeeReturn r) async {
    if (_locked) return;
    final l10n = context.l10n;
    final amount = await _ask(() => showOfferSheet(context, r));
    if (amount == null || !mounted) return;
    await _run(
      _Action.offer,
      () async => l10n.retOfferSent(Formatters.vnd(amount), r.returnSn),
      rejected: l10n.retOfferRejected,
    );
  }

  /// Sheet tự gửi (ảnh → convert-image → dispute → upload-proof) và báo lỗi
  /// tại chỗ; xong thì báo + tải lại.
  Future<void> _dispute(ShopeeReturn r) async {
    if (_locked) return;
    final l10n = context.l10n;
    final result = await _ask(() => showDisputeSheet(context, r));
    if (result == null || !mounted) return;
    ref.invalidate(returnProofProvider(r.returnSn));
    await _run(
      _Action.dispute,
      () async => result.proofSaved
          ? l10n.retDisputeSent(r.returnSn)
          : '${l10n.retDisputeSent(r.returnSn)} ${l10n.retProofNotSaved}',
      rejected: l10n.retDisputeRejected,
    );
  }

  ShopeeReturn _current(AsyncValue<ShopeeReturn> fresh) {
    final listed =
        ref
            .watch(returnsListProvider)
            .returns
            .where((r) => r.returnSn == widget.item.returnSn)
            .firstOrNull ??
        widget.item;
    return switch (fresh) {
      AsyncData(:final value) => listed.refreshedWith(value),
      _ => listed,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sn = widget.item.returnSn;
    final fresh = ref.watch(returnDetailProvider(sn));
    final r = _current(fresh);
    final now = ref.watch(clockProvider)();
    final mock = !ref.watch(returnsUseRemoteProvider);
    return SoScaffold(
      appBar: SoAppBar(title: l10n.retDetailTitle, subtitle: sn),
      onRefresh: () async => ref.invalidate(returnDetailProvider(sn)),
      bottomBar: _actionBar(context, r, now),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (mock) ...[
                SoMockBanner(message: l10n.retMockNote),
                const SizedBox(height: SoSpace.s16),
              ],
              if (fresh case AsyncError(:final error)) ...[
                SoBanner(
                  key: const Key('ret_detail_error'),
                  tone: SoBannerTone.warning,
                  title: l10n.hubDetailStale,
                  message: AsyncValueView.errorMessage(error),
                  actionLabel: l10n.retry,
                  onAction: () => ref.invalidate(returnDetailProvider(sn)),
                ),
                const SizedBox(height: SoSpace.s16),
              ],
              ReturnHeaderCard(item: r, now: now),
              _GroupTitle(l10n.retReasonTitle),
              _ReasonCard(item: r),
              _GroupTitle(l10n.retItems),
              _ItemsCard(item: r),
              _GroupTitle(l10n.retBuyerEvidence),
              _Evidence(
                urls: r.buyerProofImages,
                empty: l10n.retNoBuyerProof,
                keyPrefix: 'ret_buyer_proof',
              ),
              if (r.sellerProofImages.isNotEmpty) ...[
                _GroupTitle(l10n.retSellerEvidence),
                _Evidence(
                  urls: r.sellerProofImages,
                  keyPrefix: 'ret_seller_proof',
                ),
              ] else if (ReturnRules.meta(r, now).stage == ReturnStage.dispute)
                _SubmittedProof(returnSn: sn),
              if (!r.refundOnly) ...[
                _GroupTitle(l10n.retWarehouseTitle),
                _WarehouseCard(returnSn: sn),
              ],
              if (_moreActions(context, r, now) case final more?) ...[
                _GroupTitle(l10n.retMoreActions),
                more,
              ],
              _GroupTitle(l10n.retHistory),
              _Card(child: SoTimeline(steps: returnTimeline(l10n, r))),
            ],
          ),
        ),
      ],
    );
  }

  Widget _disputeButton(BuildContext context, ShopeeReturn r) => SoButton(
    key: const Key('ret_dispute'),
    label: context.l10n.retDispute,
    loading: _busy == _Action.dispute,
    onPressed: _locked ? null : () => _dispute(r),
  );

  /// Khiếu nại nằm ở "Thao tác khác" khi thanh dưới đã có Chấp nhận / Đề
  /// xuất; còn lại nó là nút chính của thanh dưới.
  Widget? _moreActions(BuildContext context, ShopeeReturn r, DateTime now) {
    final meta = ReturnRules.meta(r, now);
    if (!meta.canDispute || !(meta.canConfirm || meta.canOffer)) return null;
    return SoListGroup(
      children: [
        SoListRow(
          key: const Key('ret_dispute'),
          icon: LucideIcons.scale,
          title: context.l10n.retDispute,
          subtitle: switch (ReturnRules.due(r, now)) {
            final due? when due.dispute => returnDueLabel(context.l10n, due),
            _ => null,
          },
          enabled: !_locked,
          onTap: () => _dispute(r),
        ),
      ],
    );
  }

  /// Chấp nhận hoàn tiền (chính) + Đề xuất hoàn một phần (phụ); chỉ khiếu
  /// nại được thì Khiếu nại là nút chính.
  Widget? _actionBar(BuildContext context, ShopeeReturn r, DateTime now) {
    final l10n = context.l10n;
    final meta = ReturnRules.meta(r, now);
    final accept = meta.canConfirm
        ? SoButton(
            key: const Key('ret_accept'),
            label: l10n.retAccept,
            loading: _busy == _Action.accept,
            onPressed: _locked ? null : () => _accept(r),
          )
        : null;
    final offer = meta.canOffer
        ? SoButton.secondary(
            key: const Key('ret_offer'),
            label: l10n.retOffer,
            loading: _busy == _Action.offer,
            onPressed: _locked ? null : () => _offer(r),
          )
        : null;
    if (accept == null && offer == null) {
      return meta.canDispute
          ? SoActionBar(primary: _disputeButton(context, r))
          : null;
    }
    return SoActionBar(
      stacked: accept != null && offer != null,
      primary: accept ?? offer,
      secondary: accept != null ? offer : null,
    );
  }
}

/// Lịch sử dựng từ các mốc của yêu cầu (web `buildReturnTimeline`).
List<SoTimelineStep> returnTimeline(AppLocalizations l10n, ShopeeReturn r) {
  final reason = r.reason.isEmpty ? 'RETURN' : r.reason;
  final at = Formatters.dateTime(r.updatedAt ?? r.createdAt);
  final steps = <SoTimelineStep>[
    SoTimelineStep(
      title: r.refundOnly
          ? l10n.retTimelineOpenedRefund(reason)
          : l10n.retTimelineOpenedReturn(reason),
      subtitle: Formatters.dateTime(r.createdAt),
      state: SoStepState.done,
    ),
    if (r.trackingNumber != null && !r.refundOnly)
      SoTimelineStep(
        title: l10n.retTrackingLine(r.trackingNumber!),
        subtitle: at,
        state: SoStepState.done,
      ),
    if (r.reverseDeliveredAt != null)
      SoTimelineStep(
        title: l10n.retTimelineDelivered,
        subtitle: Formatters.dateTime(r.reverseDeliveredAt),
        state: SoStepState.done,
      ),
    if (r.offerPending && r.offerAmount != null)
      SoTimelineStep(
        title: l10n.retTimelineOffer(Formatters.vnd(r.offerAmount)),
        subtitle: at,
        state: SoStepState.done,
      ),
    if (r.rawStatus == 'SELLER_DISPUTE' ||
        r.compensationStatus == 'COMPENSATION_REQUESTED')
      SoTimelineStep(
        title: l10n.retTimelineDispute,
        subtitle: at,
        state: SoStepState.done,
      ),
    if (r.rulingNotes case final notes?)
      SoTimelineStep(title: notes, subtitle: at, state: SoStepState.done),
  ];
  // Mốc cuối là trạng thái hiện tại.
  return [
    for (final (i, s) in steps.indexed)
      i == steps.length - 1
          ? SoTimelineStep(
              title: s.title,
              subtitle: s.subtitle,
              state: SoStepState.current,
            )
          : s,
  ];
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: SoSpace.group, bottom: SoSpace.s8),
    child: Text(title, style: context.soText.title3),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: SoSpace.card,
    decoration: SoShape.card(context.soColors),
    child: child,
  );
}

/// Mã hoàn, trạng thái, hạn, loại, đơn, người mua, số tiền hoàn.
class ReturnHeaderCard extends StatelessWidget {
  const ReturnHeaderCard({super.key, required this.item, required this.now});

  final ShopeeReturn item;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final r = item;
    final meta = ReturnRules.meta(r, now);
    final due = ReturnRules.due(r, now);
    final small = context.textTheme.bodySmall;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: SoSpace.s8,
            runSpacing: SoSpace.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SoCodeTag(r.returnSn),
              SoStatusTag(
                key: const Key('ret_status'),
                label: returnStatusLabel(l10n, r, now),
                status: meta.tone.soStatus,
              ),
              if (due != null)
                ReturnDueTag(key: const Key('ret_due'), due: due),
            ],
          ),
          const SizedBox(height: SoSpace.s12),
          Text(
            r.refundOnly ? l10n.retRefundOnly : l10n.retReturnRefund,
            style: context.textTheme.bodyMedium,
          ),
          const SizedBox(height: SoSpace.s4),
          Text(l10n.retOrderLine(r.orderSn), style: small),
          if (r.buyerUsername case final buyer?)
            Text(l10n.retBuyerLine(buyer), style: small),
          Text(
            l10n.retCreatedAt(Formatters.dateTime(r.createdAt)),
            style: small,
          ),
          if (due != null)
            Text(
              l10n.retDueAt(Formatters.dateTime(due.deadline)),
              style: small,
            ),
          if (r.trackingNumber != null && !r.refundOnly)
            Text(l10n.retTrackingLine(r.trackingNumber!), style: small),
          const SizedBox(height: SoSpace.s12),
          Text(
            l10n.retRefundAmount,
            style: small?.copyWith(color: context.soColors.ink2),
          ),
          const SizedBox(height: SoSpace.s4),
          Text(
            Formatters.vnd(r.refundAmount),
            key: const Key('ret_refund_amount'),
            style: context.soText.metric,
          ),
          if (r.reverseShippingFee > 0) ...[
            const SizedBox(height: SoSpace.s4),
            Text(
              l10n.retReturnShipping(Formatters.vnd(r.reverseShippingFee)),
              style: small,
            ),
          ],
          if (r.offerPending && r.offerAmount != null) ...[
            const SizedBox(height: SoSpace.s12),
            SoBanner(
              key: const Key('ret_offer_pending'),
              tone: SoBannerTone.info,
              title: l10n.retOfferPending(Formatters.vnd(r.offerAmount)),
              message: r.offerReason,
            ),
          ],
        ],
      ),
    );
  }
}

class _ReasonCard extends StatelessWidget {
  const _ReasonCard({required this.item});

  final ShopeeReturn item;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final r = item;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(returnReasonText(r), style: context.textTheme.bodyMedium),
          if (r.textReason.isNotEmpty && r.reason.isNotEmpty) ...[
            const SizedBox(height: SoSpace.s4),
            Text(
              [r.reason, if (r.isNfrExempt) l10n.retNfrExempt].join(' · '),
              style: context.textTheme.bodySmall,
            ),
          ],
          if (r.rulingNotes case final notes?) ...[
            const SizedBox(height: SoSpace.s12),
            Text(l10n.retRuling, style: context.textTheme.bodySmall),
            const SizedBox(height: 2),
            Text(notes, style: context.textTheme.bodyMedium),
          ],
        ],
      ),
    );
  }
}

class _ItemsCard extends StatelessWidget {
  const _ItemsCard({required this.item});

  final ShopeeReturn item;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final items = item.items;
    if (items.isEmpty) {
      return _Card(
        child: Text(l10n.hubNoItems, style: context.textTheme.bodySmall),
      );
    }
    return Container(
      decoration: SoShape.card(context.soColors),
      child: Column(
        children: [
          for (final (i, it) in items.indexed) ...[
            if (i > 0) const Divider(indent: SoSpace.s16),
            Padding(
              padding: SoSpace.card,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(it.name, style: context.textTheme.bodyMedium),
                        const SizedBox(height: SoSpace.s4),
                        Text(
                          [?it.variant, it.sku].join(' · '),
                          style: context.textTheme.bodySmall,
                        ),
                        Text(
                          '${it.quantity} × ${Formatters.vnd(it.price)}',
                          style: context.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: SoSpace.s12),
                  Text(
                    l10n.retRefundShort(Formatters.vnd(it.refundAmount)),
                    style: context.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Ảnh bằng chứng: mỗi ảnh một dòng, chạm để mở (như web: liên kết).
class _Evidence extends StatelessWidget {
  const _Evidence({required this.urls, required this.keyPrefix, this.empty});

  final List<String> urls;
  final String keyPrefix;
  final String? empty;

  Future<void> _open(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    final ok =
        uri != null &&
        await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        ).catchError((_) => false);
    if (!ok && context.mounted) {
      showSoToast(context, context.l10n.retOpenLinkFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) {
      return _Card(
        child: Text(empty ?? '', style: context.textTheme.bodySmall),
      );
    }
    return SoListGroup(
      children: [
        for (final (i, url) in urls.indexed)
          SoListRow(
            key: Key('${keyPrefix}_$i'),
            icon: LucideIcons.image,
            title: context.l10n.retProofImage(i + 1),
            trailing: const Icon(
              LucideIcons.externalLink,
              size: SoSize.iconSmall,
            ),
            onTap: () => _open(context, url),
          ),
      ],
    );
  }
}

/// Bằng chứng shop đã gửi (`GET …/returns/{returnSn}/proof`) khi đang khiếu
/// nại mà chi tiết chưa có ảnh của người bán. Lỗi / rỗng thì không hiện gì.
class _SubmittedProof extends ConsumerWidget {
  const _SubmittedProof({required this.returnSn});

  final String returnSn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final urls = ref.watch(returnProofProvider(returnSn)).value ?? const [];
    if (urls.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const Key('ret_submitted_proof'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GroupTitle(context.l10n.retSubmittedProof),
        _Evidence(urls: urls, keyPrefix: 'ret_submitted_proof'),
      ],
    );
  }
}

/// Kiểm hàng tại kho của yêu cầu (bản ghi `/api/v1/returns` cùng mã hoàn):
/// nhãn kết quả + "Kiểm hàng" (còn chờ) / "Xem biên bản kiểm".
class _WarehouseCard extends ConsumerWidget {
  const _WarehouseCard({required this.returnSn});

  final String returnSn;

  Future<void> _open(BuildContext context, WidgetRef ref, int id) async {
    final saved = await showInspectionSheet(context, id);
    if (!saved || !context.mounted) return;
    showSoToast(context, context.l10n.retInspectionSaved);
    ref
      ..invalidate(warehouseReturnsProvider)
      ..invalidate(warehouseReturnProvider(id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = ref.watch(warehouseReturnsProvider);
    if (all case AsyncError(:final error)) {
      return SoBanner(
        key: const Key('ret_warehouse_error'),
        tone: SoBannerTone.warning,
        title: l10n.retWarehouseLoadFailed,
        message: AsyncValueView.errorMessage(error),
        actionLabel: l10n.retry,
        onAction: () => ref.invalidate(warehouseReturnsProvider),
      );
    }
    final map = ref.watch(warehouseByReturnProvider);
    if (map == null) {
      return const SoListGroup(children: [SoSkeletonList(count: 1)]);
    }
    final record = map[returnSn];
    if (record == null) {
      return _Card(
        child: Text(
          key: const Key('ret_warehouse_none'),
          l10n.retWarehouseNone,
          style: context.textTheme.bodySmall,
        ),
      );
    }
    final pending = WarehouseRules.pending(record);
    return SoListGroup(
      children: [
        SoListRow(
          key: const Key('ret_inspect'),
          icon: LucideIcons.packageCheck,
          title: pending ? l10n.retInspect : l10n.retViewInspection,
          subtitle: [
            inspectionLabel(context, record),
            if (record.restocked) l10n.retRestocked,
          ].join(' · '),
          onTap: () => _open(context, ref, record.id),
        ),
      ],
    );
  }
}

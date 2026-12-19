import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../order_hub/presentation/hub_actions.dart';
import '../domain/invitation.dart';
import 'invitations_section.dart' show invitationStatusLabel;
import 'staff_providers.dart';

SoStatus _tone(InvitationStatus s) => switch (s) {
  InvitationStatus.pending => SoStatus.warning,
  InvitationStatus.accepted => SoStatus.success,
  InvitationStatus.declined => SoStatus.danger,
  _ => SoStatus.neutral,
};

/// A-06 Lời mời của bạn (web `/merchant/invitations`): Manager đã đăng ký
/// nhưng chưa thuộc cửa hàng nào chỉ ở màn này. Chấp nhận → BE trả phiên mới
/// mang cửa hàng → vào khu Merchant. Từ chối (hỏi lại). Không có lời mời:
/// nhờ chủ cửa hàng mời tới email đang đăng nhập, Tải lại, Đăng xuất.
class MyInvitationsScreen extends ConsumerStatefulWidget {
  const MyInvitationsScreen({super.key});

  @override
  ConsumerState<MyInvitationsScreen> createState() =>
      _MyInvitationsScreenState();
}

class _MyInvitationsScreenState extends ConsumerState<MyInvitationsScreen> {
  int? _busyId;

  Future<void> _accept(ManagerInvitation inv) async {
    final current = ref.read(currentSessionProvider);
    if (_busyId != null || current == null) return;
    setState(() => _busyId = inv.id);
    final l10n = context.l10n;
    try {
      final session = await ref
          .read(myInvitationRepositoryProvider)
          .accept(inv.id, current: current);
      // Phiên mới có cửa hàng: router tự rời A-06 vào khu Merchant.
      await ref.read(authControllerProvider.notifier).signIn(session);
      if (mounted) showSoToast(context, l10n.myInvJoined(inv.shopLabel));
    } catch (e) {
      if (mounted) {
        setState(() => _busyId = null);
        showSoToast(context, AsyncValueView.errorMessage(e));
        ref.invalidate(myInvitationListProvider);
      }
    }
  }

  /// Như web 15/12: Manager nhận lời mời trên web rồi quay lại app. Xin
  /// phiên mới; đã có cửa hàng thì router tự vào trang chủ Manager.
  Future<void> _acceptedOnWeb() async {
    final current = ref.read(currentSessionProvider);
    if (_busyId != null || current == null) return;
    setState(() => _busyId = _webBusy);
    final l10n = context.l10n;
    final auth = ref.read(authControllerProvider.notifier);
    try {
      final session = await ref
          .read(myInvitationRepositoryProvider)
          .refreshSession(current: current);
      if (session == null) {
        await auth.logout(reason: l10n.authSessionExpiredRelogin);
        return;
      }
      if (session.tenantId != null) {
        await auth.signIn(session);
        if (mounted) showSoToast(context, l10n.myInvWebJoined);
        return;
      }
      if (mounted) showSoToast(context, l10n.myInvWebNotYet);
      ref.invalidate(myInvitationListProvider);
    } catch (e) {
      if (mounted) showSoToast(context, AsyncValueView.errorMessage(e));
    }
    if (mounted) setState(() => _busyId = null);
  }

  /// [_busyId] khi đang xử lý nút "Tôi đã nhận lời mời trên web".
  static const _webBusy = -1;

  Future<void> _decline(ManagerInvitation inv) async {
    if (_busyId != null) return;
    final l10n = context.l10n;
    final ok = await confirmHubAction(
      context,
      title: l10n.myInvDeclineTitle,
      message: l10n.myInvDeclineMessage(inv.shopLabel),
      confirmLabel: l10n.myInvDecline,
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busyId = inv.id);
    try {
      await ref.read(myInvitationRepositoryProvider).decline(inv.id);
      if (mounted) showSoToast(context, l10n.myInvDeclined);
    } catch (e) {
      if (mounted) showSoToast(context, AsyncValueView.errorMessage(e));
    } finally {
      if (mounted) setState(() => _busyId = null);
      ref.invalidate(myInvitationListProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final email = ref.watch(currentSessionProvider)?.email ?? '';
    final async = ref.watch(myInvitationListProvider);
    final now = ref.watch(clockProvider)();
    void reload() => ref.invalidate(myInvitationListProvider);
    return SoScaffold(
      onRefresh: () => ref.refresh(myInvitationListProvider.future),
      appBar: SoAppBar(title: l10n.myInvTitle),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (!ref.watch(staffUseRemoteProvider)) ...[
                SoMockBanner(
                  key: const Key('myinv_mock_banner'),
                  message: l10n.myInvMockNote,
                ),
                const SizedBox(height: SoSpace.s12),
              ],
              switch (async) {
                AsyncValue(:final value?) when !async.isLoading =>
                  value.isEmpty
                      ? SoEmptyState(
                          key: const Key('myinv_empty'),
                          icon: LucideIcons.mailOpen,
                          title: l10n.myInvEmptyTitle,
                          message: l10n.myInvEmptyBody(email),
                          actionLabel: l10n.myInvReload,
                          onAction: reload,
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              l10n.myInvIntro(email),
                              style: context.textTheme.bodyMedium,
                            ),
                            for (final inv in value) ...[
                              const SizedBox(height: SoSpace.s12),
                              _InvitationCard(
                                invitation: inv,
                                now: now,
                                busy: _busyId == inv.id,
                                enabled: _busyId == null,
                                onAccept: () => _accept(inv),
                                onDecline: () => _decline(inv),
                              ),
                            ],
                          ],
                        ),
                AsyncError(:final error) when !async.isLoading =>
                  SoEmptyState.error(
                    key: const Key('myinv_error'),
                    title: l10n.myInvLoadFailed,
                    message: AsyncValueView.errorMessage(error),
                    actionLabel: l10n.retry,
                    onAction: reload,
                  ),
                _ => const SoSkeletonList(count: 2),
              },
              const SizedBox(height: SoSpace.s24),
              SoButton.secondary(
                key: const Key('myinv_accepted_web'),
                label: l10n.myInvAcceptedOnWeb,
                icon: LucideIcons.refreshCw,
                expand: true,
                loading: _busyId == _webBusy,
                onPressed: _busyId != null ? null : _acceptedOnWeb,
              ),
              const SizedBox(height: SoSpace.s8),
              SoButton.ghost(
                key: const Key('myinv_logout'),
                label: l10n.logout,
                icon: LucideIcons.logOut,
                expand: true,
                onPressed: _busyId != null
                    ? null
                    : () => ref.read(authControllerProvider.notifier).logout(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InvitationCard extends StatelessWidget {
  const _InvitationCard({
    required this.invitation,
    required this.now,
    required this.busy,
    required this.enabled,
    required this.onAccept,
    required this.onDecline,
  });

  final ManagerInvitation invitation;
  final DateTime now;
  final bool busy;
  final bool enabled;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final inv = invitation;
    final status = InvitationRules.shown(inv, now);
    final pending = InvitationRules.isPending(inv, now);
    final small = context.textTheme.bodySmall;
    return Container(
      key: Key('myinv_${inv.id}'),
      padding: SoSpace.card,
      decoration: SoShape.card(context.soColors),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  inv.shopLabel,
                  style: context.textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: SoSpace.s8),
              SoStatusTag(
                label: invitationStatusLabel(l10n, status),
                status: _tone(status),
              ),
            ],
          ),
          const SizedBox(height: SoSpace.s4),
          // BE chỉ trả id người mời; người mời luôn là chủ cửa hàng.
          Text(l10n.myInvFromOwner, style: context.textTheme.bodyMedium),
          if (inv.subdomain case final code?)
            Text(l10n.myInvShopCode(code), style: small),
          if (inv.expiresAt case final at?)
            Text(l10n.myInvExpires(Formatters.dateTime(at)), style: small),
          if (pending) ...[
            const SizedBox(height: SoSpace.s12),
            Row(
              children: [
                Expanded(
                  child: SoButton.secondary(
                    key: Key('myinv_decline_${inv.id}'),
                    label: l10n.myInvDecline,
                    size: SoButtonSize.small,
                    onPressed: enabled ? onDecline : null,
                  ),
                ),
                const SizedBox(width: SoSpace.s8),
                Expanded(
                  child: SoButton(
                    key: Key('myinv_accept_${inv.id}'),
                    label: l10n.myInvAccept,
                    size: SoButtonSize.small,
                    loading: busy,
                    onPressed: enabled ? onAccept : null,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../account/presentation/account_widgets.dart';
import '../domain/invitation.dart';
import 'staff_providers.dart';

String invitationStatusLabel(AppLocalizations l10n, InvitationStatus s) =>
    switch (s) {
      InvitationStatus.pending => l10n.inviteStatusPending,
      InvitationStatus.accepted => l10n.inviteStatusAccepted,
      InvitationStatus.cancelled => l10n.inviteStatusCancelled,
      InvitationStatus.declined => l10n.inviteStatusDeclined,
      InvitationStatus.expired => l10n.inviteStatusExpired,
      InvitationStatus.unknown => l10n.inviteStatusUnknown,
    };

SoStatus _tone(InvitationStatus s) => switch (s) {
  InvitationStatus.pending => SoStatus.warning,
  InvitationStatus.accepted => SoStatus.success,
  InvitationStatus.declined => SoStatus.danger,
  _ => SoStatus.neutral,
};

/// Phần "Lời mời" của T-20 (web `ApiInvitations`, `manage`): ô email + Gửi
/// lời mời, danh sách lời mời đã gửi (còn chờ lên đầu), chạm lời mời còn chờ
/// để thu hồi.
class InvitationsSection extends ConsumerStatefulWidget {
  const InvitationsSection({super.key});

  @override
  ConsumerState<InvitationsSection> createState() => _InvitationsSectionState();
}

class _InvitationsSectionState extends ConsumerState<InvitationsSection> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final l10n = context.l10n;
    try {
      await ref.read(invitationRepositoryProvider).send(_email.text);
      _email.clear();
      ref.invalidate(invitationListProvider);
      if (mounted) showSoToast(context, l10n.inviteSent);
    } catch (e) {
      if (mounted) setState(() => _error = AsyncValueView.errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(ManagerInvitation inv) async {
    if (_busy) return;
    final ok = await showSoBottomSheet<bool>(
      context: context,
      builder: (sheet) => SoBottomSheet(
        title: sheet.l10n.inviteRevokeTitle,
        secondary: SoButton.secondary(
          key: const Key('invite_revoke_cancel'),
          label: sheet.l10n.cancel,
          onPressed: () => Navigator.pop(sheet, false),
        ),
        primary: SoButton.danger(
          key: const Key('invite_revoke_confirm'),
          label: sheet.l10n.inviteRevoke,
          onPressed: () => Navigator.pop(sheet, true),
        ),
        child: Text(
          sheet.l10n.inviteRevokeMessage(inv.email),
          style: sheet.textTheme.bodyMedium,
        ),
      ),
    );
    if (!(ok ?? false) || !mounted) return;
    setState(() => _busy = true);
    final l10n = context.l10n;
    try {
      await ref.read(invitationRepositoryProvider).revoke(inv.id);
      ref.invalidate(invitationListProvider);
      if (mounted) showSoToast(context, l10n.inviteRevoked(inv.email));
    } catch (e) {
      if (mounted) {
        showSoToast(
          context,
          l10n.inviteRevokeFailed(AsyncValueView.errorMessage(e)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(invitationListProvider);
    final now = ref.watch(clockProvider)();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Form(
          key: _formKey,
          child: Container(
            padding: SoSpace.card,
            decoration: SoShape.card(context.soColors),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.inviteSendTitle, style: context.soText.title3),
                const SizedBox(height: SoSpace.s4),
                Text(l10n.inviteEmailHint, style: context.textTheme.bodySmall),
                const SizedBox(height: SoSpace.s12),
                SoTextField(
                  key: const Key('invite_email'),
                  label: l10n.inviteEmailLabel,
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.send,
                  autofillHints: const [AutofillHints.email],
                  validator: Validators.email,
                  onSubmitted: (_) => _send(),
                ),
                if (_error case final e?) ...[
                  const SizedBox(height: SoSpace.s12),
                  SoBanner(
                    key: const Key('invite_error'),
                    tone: SoBannerTone.danger,
                    title: l10n.inviteSendFailed,
                    message: e,
                  ),
                ],
                const SizedBox(height: SoSpace.s12),
                SoButton(
                  key: const Key('invite_send'),
                  label: l10n.inviteSendTitle,
                  icon: LucideIcons.send,
                  loading: _busy,
                  onPressed: _send,
                ),
              ],
            ),
          ),
        ),
        switch (async) {
          AsyncValue(:final value?) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GroupTitle(l10n.inviteSentCount(value.length)),
              if (value.isEmpty)
                Text(
                  key: const Key('invite_empty'),
                  l10n.inviteEmpty,
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: context.soColors.ink2,
                  ),
                )
              else
                SoListGroup(
                  key: const Key('invite_list'),
                  children: [
                    for (final inv in value)
                      _InvitationRow(
                        invitation: inv,
                        now: now,
                        onRevoke: _busy ? null : () => _revoke(inv),
                      ),
                  ],
                ),
            ],
          ),
          AsyncError(:final error) => Padding(
            padding: const EdgeInsets.only(top: SoSpace.group),
            child: SoEmptyState.error(
              key: const Key('invite_load_error'),
              title: l10n.inviteLoadFailed,
              message: AsyncValueView.errorMessage(error),
              actionLabel: l10n.retry,
              onAction: () => ref.invalidate(invitationListProvider),
            ),
          ),
          _ => const Padding(
            padding: EdgeInsets.only(top: SoSpace.group),
            child: SoSkeletonList(count: 3),
          ),
        },
      ],
    );
  }
}

class _InvitationRow extends StatelessWidget {
  const _InvitationRow({
    required this.invitation,
    required this.now,
    required this.onRevoke,
  });

  final ManagerInvitation invitation;
  final DateTime now;
  final VoidCallback? onRevoke;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final inv = invitation;
    final status = InvitationRules.shown(inv, now);
    final revocable = InvitationRules.canRevoke(inv, now);
    return SoListRow(
      key: Key('invite_${inv.id}'),
      title: inv.email,
      subtitle: inv.expiresAt == null
          ? null
          : l10n.inviteExpires(Formatters.dateTime(inv.expiresAt)),
      onTap: revocable ? onRevoke : null,
      trailing: SoStatusTag(
        label: invitationStatusLabel(l10n, status),
        status: _tone(status),
      ),
    );
  }
}

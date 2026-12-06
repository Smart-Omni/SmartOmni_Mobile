import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/network/api_exception.dart';
import '../../account/presentation/account_widgets.dart';
import '../domain/staff.dart';
import 'invitations_section.dart';
import 'staff_providers.dart';
import '../../../l10n/l10n.dart';

/// T-20 Quản lý nhân viên (chỉ Tenant Admin, chặn ở `resolveRedirect`).
///
/// Hai phần: **Nhân viên**: chủ cửa hàng ("Bạn") đứng đầu, không bấm được;
/// chạm một nhân viên để khóa / mở khóa qua sheet xác nhận. **Lời mời** (như
/// web `ApiInvitations`): gửi lời mời tới email tài khoản Quản lý, trạng
/// thái, thu hồi lời mời còn chờ. Web đã bỏ "tạo nhân viên bằng mật khẩu
/// tạm" cho chủ cửa hàng nên app cũng ẩn. Chưa có phân quyền con (F-T3).
class StaffScreen extends ConsumerStatefulWidget {
  const StaffScreen({super.key});

  @override
  ConsumerState<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends ConsumerState<StaffScreen> {
  /// Đang gửi khóa / mở khóa: chặn chạm thêm cho tới khi xong.
  bool _busy = false;
  _Part _part = _Part.members;

  Future<void> _toggle(StaffMember m) async {
    if (_busy) return;
    final lock = m.active;
    final ok = await showSoBottomSheet<bool>(
      context: context,
      builder: (sheetContext) => SoBottomSheet(
        title: lock
            ? sheetContext.l10n.staffLockTitle(m.displayName)
            : sheetContext.l10n.staffUnlockTitle(m.displayName),
        secondary: SoButton.secondary(
          key: const Key('staff_toggle_cancel'),
          label: sheetContext.l10n.cancel,
          onPressed: () => Navigator.pop(sheetContext, false),
        ),
        primary: lock
            ? SoButton.danger(
                key: const Key('staff_toggle_confirm'),
                label: sheetContext.l10n.staffLock,
                onPressed: () => Navigator.pop(sheetContext, true),
              )
            : SoButton(
                key: const Key('staff_toggle_confirm'),
                label: sheetContext.l10n.staffUnlock,
                onPressed: () => Navigator.pop(sheetContext, true),
              ),
        child: Text(
          lock
              ? sheetContext.l10n.staffLockMessage(m.email)
              : sheetContext.l10n.staffUnlockMessage(m.email),
          style: sheetContext.textTheme.bodyMedium,
        ),
      ),
    );
    if (!(ok ?? false) || !mounted) return;

    setState(() => _busy = true);
    try {
      await ref.read(staffRepositoryProvider).setActive(m.id, active: !lock);
      ref.invalidate(staffListProvider);
      if (mounted) {
        showSoToast(
          context,
          lock
              ? context.l10n.staffLocked(m.displayName)
              : context.l10n.staffUnlocked(m.displayName),
        );
      }
    } catch (e) {
      if (mounted) {
        final reason = e is ApiException
            ? e.message
            : context.l10n.errCheckConnection;
        showSoToast(
          context,
          lock
              ? context.l10n.staffLockFailed(reason)
              : context.l10n.staffUnlockFailed(reason),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(staffListProvider);
    final staff = async.value;

    final invitations = _part == _Part.invitations;

    return SoScaffold(
      onRefresh: () => invitations
          ? ref.refresh(invitationListProvider.future)
          : ref.refresh(staffListProvider.future),
      appBar: SoAppBar(title: context.l10n.roleStaff),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (!ref.watch(staffUseRemoteProvider)) ...[
                SoMockBanner(message: context.l10n.staffMockNote),
                const SizedBox(height: SoSpace.s16),
              ],
              SoSegmented<_Part>(
                key: const Key('staff_part'),
                segments: [
                  SoSegment(
                    value: _Part.members,
                    label: context.l10n.staffPartMembers,
                  ),
                  SoSegment(
                    value: _Part.invitations,
                    label: context.l10n.staffPartInvitations,
                  ),
                ],
                selected: _part,
                onChanged: (p) => setState(() => _part = p),
              ),
              const SizedBox(height: SoSpace.s16),
              if (invitations)
                const InvitationsSection()
              else if (staff != null)
                _Body(members: staff, onTap: _busy ? null : _toggle)
              else if (async.hasError && !async.isLoading)
                SoEmptyState.error(
                  key: const Key('staff_error'),
                  title: context.l10n.staffLoadFailed,
                  message: context.l10n.errCheckConnection,
                  onAction: () => ref.invalidate(staffListProvider),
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

class _Body extends StatelessWidget {
  const _Body({required this.members, required this.onTap});

  final List<StaffMember> members;
  final ValueChanged<StaffMember>? onTap;

  @override
  Widget build(BuildContext context) {
    final owners = members.where((m) => m.isOwner);
    final staff = members.where(canToggleStaff).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (owners.isNotEmpty)
          SoListGroup(children: [for (final m in owners) _StaffRow(member: m)]),
        GroupTitle(context.l10n.staffCount(staff.length)),
        if (staff.isEmpty)
          Text(
            key: const Key('staff_empty'),
            context.l10n.staffEmpty,
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.soColors.ink2,
            ),
          )
        else
          SoListGroup(
            children: [
              for (final m in staff)
                _StaffRow(
                  member: m,
                  onTap: onTap == null ? null : () => onTap!(m),
                ),
            ],
          ),
      ],
    );
  }
}

/// Tên (hoặc email nếu chưa có tên) + email + nhãn trạng thái. Hàng chủ cửa
/// hàng: nhãn "Bạn", không mũi tên, không bấm được.
class _StaffRow extends StatelessWidget {
  const _StaffRow({required this.member, this.onTap});

  final StaffMember member;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final m = member;
    final c = context.soColors;
    final tag = m.isOwner
        ? SoStatusTag(label: context.l10n.you, status: SoStatus.brand)
        : m.active
        ? SoStatusTag(label: context.l10n.staffActive, status: SoStatus.success)
        : SoStatusTag(
            label: context.l10n.staffLockedStatus,
            status: SoStatus.neutral,
          );
    return SoListRow(
      key: Key('staff_${m.id}'),
      title: m.displayName,
      subtitle: m.name == null ? null : m.email,
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          tag,
          if (canToggleStaff(m)) ...[
            const SizedBox(width: SoSpace.s8),
            Icon(
              LucideIcons.chevronRight,
              size: SoSize.iconSmall,
              color: c.muted,
            ),
          ],
        ],
      ),
    );
  }
}

enum _Part { members, invitations }

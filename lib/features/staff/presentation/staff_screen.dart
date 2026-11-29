import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/validators.dart';
import '../../account/presentation/account_widgets.dart';
import '../domain/staff.dart';
import 'staff_providers.dart';
import '../../../l10n/l10n.dart';

/// T-20 Quản lý nhân viên (chỉ Tenant Admin, chặn ở `resolveRedirect`).
///
/// Chủ cửa hàng ("Bạn") đứng đầu, không bấm được. Chạm một nhân viên để khóa
/// / mở khóa qua sheet xác nhận. Thanh dưới: Thêm nhân viên (họ tên + email +
/// mật khẩu tạm). Chưa có phân quyền con (USER_FLOWS F-T3).
class StaffScreen extends ConsumerStatefulWidget {
  const StaffScreen({super.key});

  @override
  ConsumerState<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends ConsumerState<StaffScreen> {
  /// Đang gửi khóa / mở khóa: chặn chạm thêm cho tới khi xong.
  bool _busy = false;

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

  Future<void> _add() async {
    final added = await showSoBottomSheet<StaffMember>(
      context: context,
      builder: (_) => const _AddStaffSheet(),
    );
    if (added != null && mounted) {
      showSoToast(context, context.l10n.staffAdded(added.email));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(staffListProvider);
    final staff = async.value;

    return SoScaffold(
      scrollable: staff != null || async.hasError,
      appBar: SoAppBar(title: context.l10n.roleStaff),
      bottomBar: SoActionBar(
        primary: SoButton(
          key: const Key('staff_add'),
          label: context.l10n.staffAdd,
          icon: LucideIcons.userPlus,
          onPressed: staff == null ? null : _add,
        ),
      ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (!ref.watch(staffUseRemoteProvider)) ...[
                SoMockBanner(message: context.l10n.staffMockNote),
                const SizedBox(height: SoSpace.s16),
              ],
              if (staff != null)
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

/// Sheet "Thêm nhân viên": họ tên (≤ 100 ký tự) + email + mật khẩu tạm
/// (6–100 ký tự).
class _AddStaffSheet extends ConsumerStatefulWidget {
  const _AddStaffSheet();

  @override
  ConsumerState<_AddStaffSheet> createState() => _AddStaffSheetState();
}

class _AddStaffSheetState extends ConsumerState<_AddStaffSheet> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _emailError;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _emailError = null;
      _error = null;
    });
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final added = await ref
          .read(staffRepositoryProvider)
          .add(
            name: _name.text,
            email: _email.text.trim(),
            password: _password.text,
          );
      ref.invalidate(staffListProvider);
      if (mounted) Navigator.pop(context, added);
    } on DuplicateStaffEmailException {
      if (mounted) {
        setState(() => _emailError = context.l10n.staffEmailTaken);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : context.l10n.errCheckConnection,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: SoBottomSheet(
        title: context.l10n.staffAdd,
        secondary: SoButton.secondary(
          key: const Key('staff_add_cancel'),
          label: context.l10n.cancel,
          onPressed: _busy ? null : () => Navigator.pop(context),
        ),
        primary: SoButton(
          key: const Key('staff_add_submit'),
          label: context.l10n.staffAdd,
          loading: _busy,
          onPressed: _submit,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              SoBanner(
                key: const Key('staff_add_error'),
                tone: SoBannerTone.danger,
                title: context.l10n.staffAddFailed,
                message: _error,
              ),
              const SizedBox(height: SoSpace.s16),
            ],
            SoTextField(
              key: const Key('staff_name'),
              label: context.l10n.registerFullName,
              controller: _name,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              inputFormatters: [LengthLimitingTextInputFormatter(100)],
              validator: (v) =>
                  Validators.required(v, field: context.l10n.registerFullName),
            ),
            const SizedBox(height: SoSpace.s16),
            SoTextField(
              key: const Key('staff_email'),
              label: 'Email',
              controller: _email,
              errorText: _emailError,
              onChanged: (_) {
                if (_emailError != null) setState(() => _emailError = null);
              },
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              validator: Validators.email,
            ),
            const SizedBox(height: SoSpace.s16),
            SoTextField(
              key: const Key('staff_password'),
              label: context.l10n.staffTempPassword,
              helper: context.l10n.staffTempPasswordHelp,
              controller: _password,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              validator: Validators.newPassword,
              suffix: IconButton(
                key: const Key('staff_password_toggle'),
                tooltip: _obscure
                    ? context.l10n.passwordShow
                    : context.l10n.passwordHide,
                icon: Icon(
                  _obscure ? LucideIcons.eye : LucideIcons.eyeOff,
                  color: context.soColors.ink2,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            const SizedBox(height: SoSpace.s16),
            SoBanner(
              tone: SoBannerTone.info,
              title: context.l10n.staffSendCredentials,
              message: context.l10n.staffSendCredentialsHelp,
            ),
          ],
        ),
      ),
    );
  }
}

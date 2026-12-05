import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/design/design.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../domain/account_repository.dart';
import 'account_providers.dart';
import 'account_widgets.dart';
import 'change_password_sheet.dart';

/// A-40 Hồ sơ cá nhân (mọi role): email chỉ đọc, họ tên, SĐT, link ảnh đại
/// diện (xem trước), nút Lưu; mục Đổi mật khẩu. BE không có API tải ảnh lên
/// nên ảnh đại diện là link.
class PersonalProfileScreen extends ConsumerStatefulWidget {
  const PersonalProfileScreen({super.key});

  @override
  ConsumerState<PersonalProfileScreen> createState() =>
      _PersonalProfileScreenState();
}

class _PersonalProfileScreenState extends ConsumerState<PersonalProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _avatar = TextEditingController();
  final _email = TextEditingController();
  bool _filled = false;
  bool _saving = false;
  bool _submitted = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _avatar.dispose();
    _email.dispose();
    super.dispose();
  }

  /// Điền form một lần khi hồ sơ tải xong (tải lại sau khi lưu không ghi đè
  /// chữ đang gõ).
  void _fill(AccountProfile p) {
    if (_filled) return;
    _filled = true;
    _email.text = p.email;
    _name.text = p.fullName ?? '';
    _phone.text = p.phone ?? '';
    _avatar.text = p.avatar ?? '';
  }

  Future<void> _save() async {
    setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final l10n = context.l10n;
    try {
      await ref
          .read(accountRepositoryProvider)
          .updateProfile(
            ProfileUpdate(
              fullName: _name.text,
              phone: _phone.text,
              avatar: _avatar.text,
            ),
          );
      ref.invalidate(accountProfileProvider);
      if (mounted) showSoToast(context, l10n.profileSaved);
    } catch (e) {
      if (mounted) showSoToast(context, AsyncValueView.errorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final async = ref.watch(accountProfileProvider);
    final profile = async.value;
    if (profile != null) _fill(profile);

    final Widget body;
    if (!_filled && async.hasError) {
      body = SoEmptyState.error(
        title: l10n.profileLoadFailed,
        actionLabel: l10n.retry,
        onAction: () => ref.invalidate(accountProfileProvider),
      );
    } else if (!_filled) {
      body = const SoListGroup(children: [SoSkeletonList(count: 3)]);
    } else {
      body = _form(context, profile?.email ?? '');
    }

    return SoScaffold(
      appBar: SoAppBar(title: l10n.profileTitle),
      bottomBar: _filled
          ? SoActionBar(
              primary: SoButton(
                key: const Key('profile_save'),
                label: l10n.save,
                loading: _saving,
                onPressed: _save,
              ),
            )
          : null,
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(children: [body]),
        ),
      ],
    );
  }

  Widget _form(BuildContext context, String email) {
    final l10n = context.l10n;
    return Form(
      key: _formKey,
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Xem trước ảnh theo link đang gõ; link lỗi thì hiện chữ cái đầu.
          ListenableBuilder(
            listenable: Listenable.merge([_name, _avatar]),
            builder: (context, _) => Row(
              children: [
                ProfileAvatar(
                  key: const Key('profile_avatar_preview'),
                  name: _name.text.trim().isEmpty ? email : _name.text,
                  url: _avatar.text,
                  size: 64,
                ),
                const SizedBox(width: SoSpace.s16),
                Expanded(
                  child: Text(
                    l10n.profileAvatarHint,
                    style: context.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: SoSpace.s24),
          SoTextField(
            key: const Key('profile_email'),
            label: l10n.email,
            controller: _email,
            enabled: false,
            helper: l10n.profileEmailReadOnly,
          ),
          const SizedBox(height: SoSpace.s16),
          SoTextField(
            key: const Key('profile_full_name'),
            label: l10n.profileFullName,
            controller: _name,
            autofillHints: const [AutofillHints.name],
            textInputAction: TextInputAction.next,
            inputFormatters: [
              LengthLimitingTextInputFormatter(ProfileRules.maxFullName),
            ],
            validator: (v) => Validators.maxLength(v, ProfileRules.maxFullName),
          ),
          const SizedBox(height: SoSpace.s16),
          SoTextField(
            key: const Key('profile_phone'),
            label: l10n.profilePhone,
            controller: _phone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            textInputAction: TextInputAction.next,
            inputFormatters: [
              LengthLimitingTextInputFormatter(ProfileRules.maxPhone),
            ],
            validator: (v) => Validators.maxLength(v, ProfileRules.maxPhone),
          ),
          const SizedBox(height: SoSpace.s16),
          SoTextField(
            key: const Key('profile_avatar'),
            label: l10n.profileAvatarUrl,
            hint: 'https://',
            controller: _avatar,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            validator: (v) =>
                Validators.optionalHttpUrl(v, max: ProfileRules.maxAvatar),
          ),
          GroupTitle(l10n.profileSecurity),
          SoListGroup(
            children: [
              SoListRow(
                key: const Key('profile_change_password'),
                icon: LucideIcons.lock,
                title: l10n.changePassword,
                onTap: () => showChangePasswordSheet(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

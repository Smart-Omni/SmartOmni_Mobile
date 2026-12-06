import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/design.dart';
import '../../../l10n/l10n.dart';
import '../../marketplace/presentation/marketplace_oauth.dart';

/// Trang đăng ký tài khoản Quản lý trên web (mở bằng trình duyệt ngoài).
final webManagerRegisterUrl = Uri.parse(
  'https://smartomni.ap.vn/auth/register/manager',
);

/// Link nhỏ "Bạn được mời làm Quản lý? Tạo tài khoản" (A-00, A-02). App
/// không tạo tài khoản Quản lý: người được mời đăng ký trên web, rồi đăng
/// nhập app để chấp nhận lời mời ở A-06.
class ManagerSignupLink extends ConsumerWidget {
  const ManagerSignupLink({super.key, required this.buttonKey});

  final Key buttonKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    Future<void> open() async {
      final ok = await ref.read(urlOpenerProvider)(webManagerRegisterUrl);
      if (!ok && context.mounted) showSoToast(context, l10n.linkOpenFailed);
    }

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          l10n.managerInvitedQuestion,
          style: context.textTheme.bodySmall?.copyWith(
            color: context.soColors.ink2,
          ),
        ),
        TextButton(
          key: buttonKey,
          onPressed: open,
          child: Text(l10n.managerCreateAccount),
        ),
      ],
    );
  }
}

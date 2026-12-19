import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/design.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../account/presentation/account_providers.dart';
import '../../auth/data/auth_mock_repository.dart';
import '../../auth/domain/registration.dart';
import '../../auth/presentation/auth_controller.dart';
import 'loyalty_providers.dart';

/// Khóa nút "Gửi lại mã" trong khoảng này sau mỗi lần gửi.
const emailCodeResendAfter = Duration(seconds: 60);

/// Mở sheet "Xác minh email". Xác minh xong thì tải lại hồ sơ điểm (ẩn thẻ
/// cảnh báo, mở khóa claim / đổi voucher) và báo "Đã xác minh email".
/// Trả `true` khi đã xác minh.
Future<bool> showEmailVerifySheet(BuildContext context) async {
  final container = ProviderScope.containerOf(context);
  final done = await showSoBottomSheet<bool>(
    context: context,
    builder: (_) => const EmailVerifySheet(),
  );
  if (done != true) return false;
  container.invalidate(loyaltySummaryProvider);
  if (context.mounted) showSoToast(context, context.l10n.emailVerifyDone);
  return true;
}

/// Bước 1: hiện email đang dùng, nút "Gửi mã". Bước 2: ô nhập 6 số,
/// "Xác nhận", "Gửi lại mã" khóa [emailCodeResendAfter]. Lỗi (sai mã, hết
/// hạn, gửi quá nhanh) hiện đúng câu của BE.
class EmailVerifySheet extends ConsumerStatefulWidget {
  const EmailVerifySheet({super.key});

  @override
  ConsumerState<EmailVerifySheet> createState() => _EmailVerifySheetState();
}

class _EmailVerifySheetState extends ConsumerState<EmailVerifySheet> {
  final _codeCtrl = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _error;
  int _secondsLeft = 0;
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _startCountdown() {
    _ticker?.cancel();
    _secondsLeft = emailCodeResendAfter.inSeconds;
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(loyaltyRepositoryProvider).sendEmailCode();
      if (!mounted) return;
      setState(() {
        _sent = true;
        _codeCtrl.clear();
        _startCountdown();
      });
    } catch (e) {
      if (mounted) setState(() => _error = AsyncValueView.errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    if (_busy || !OtpRules.isComplete(_codeCtrl.text)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(loyaltyRepositoryProvider).confirmEmail(_codeCtrl.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = AsyncValueView.errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final l10n = context.l10n;
    final email =
        ref.watch(accountProfileProvider).value?.email ??
        ref.watch(currentSessionProvider)?.email ??
        '';
    final remote = ref.watch(loyaltyUseRemoteProvider);
    final complete = OtpRules.isComplete(_codeCtrl.text);

    return SoBottomSheet(
      title: l10n.otpTitle,
      secondary: SoButton.secondary(
        label: l10n.cancel,
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
      ),
      primary: _sent
          ? SoButton(
              key: const Key('email_verify_confirm'),
              label: l10n.emailVerifyConfirm,
              loading: _busy,
              onPressed: complete ? _confirm : null,
            )
          : SoButton(
              key: const Key('email_verify_send'),
              label: l10n.emailVerifySend,
              loading: _busy,
              onPressed: _send,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!remote) ...[
            SoMockBanner(message: l10n.otpMockHint(MockAccounts.otp)),
            const SizedBox(height: SoSpace.s16),
          ],
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: _sent ? l10n.otpSentToPrefix : l10n.emailVerifyIntro,
                ),
                TextSpan(
                  text: email,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const TextSpan(text: '.'),
              ],
            ),
            key: const Key('email_verify_email'),
            style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
          ),
          if (!_sent) ...[
            const SizedBox(height: SoSpace.s8),
            Text(
              l10n.emailVerifyWhy,
              style: context.textTheme.bodySmall?.copyWith(color: c.muted),
            ),
          ],
          if (_sent) ...[
            const SizedBox(height: SoSpace.s16),
            SoTextField(
              key: const Key('email_verify_code'),
              label: l10n.otpFieldLabel,
              controller: _codeCtrl,
              mono: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(OtpRules.length),
              ],
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _confirm(),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: SoButton.ghost(
                key: const Key('email_verify_resend'),
                label: _secondsLeft > 0
                    ? l10n.otpResendIn(
                        OtpRules.countdown(Duration(seconds: _secondsLeft)),
                      )
                    : l10n.otpResend,
                size: SoButtonSize.small,
                onPressed: _busy || _secondsLeft > 0 ? null : _send,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: SoSpace.s12),
            SoBanner(
              key: const Key('email_verify_error'),
              tone: SoBannerTone.danger,
              title: l10n.emailVerifyFailed,
              message: _error,
            ),
          ],
        ],
      ),
    );
  }
}

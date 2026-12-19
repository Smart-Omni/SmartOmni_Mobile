import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/input_formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../l10n/l10n.dart';
import '../../customer_shop/presentation/shop_code_lookup.dart';
import '../../customer_shop/presentation/shop_join.dart';
import '../domain/registration.dart';
import 'auth_controller.dart';
import 'register_otp_screen.dart';

/// A-05 Đăng ký tài khoản khách (DESIGN.md mục 8b): mã cửa hàng, thông tin
/// cá nhân, đồng ý điều khoản. Mock: gửi OTP tới email -> màn OTP. BE thật:
/// không có OTP, đăng ký xong vào thẳng app.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _shopKey = GlobalKey<ShopCodeLookupState>();
  final _shopCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscure = true;
  bool _agreed = false;
  bool _agreeError = false;

  /// "Cho cửa hàng xem email và SĐT", mặc định không tick (như web).
  bool _consent = false;
  bool _busy = false;
  String? _emailError;
  String? _shopError;

  /// Cửa hàng mở bằng link / QR: ô mã điền sẵn và khóa.
  String? get _linkedShop => ref.read(pendingShopJoinProvider);

  @override
  void initState() {
    super.initState();
    final linked = _linkedShop;
    if (linked != null) _shopCtrl.text = linked;
  }

  @override
  void dispose() {
    _shopCtrl.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final remote = ref.read(registerUseRemoteProvider);
    setState(() => _busy = true);
    try {
      // Mã cửa hàng không bắt buộc. BE thật: chỉ kiểm định dạng subdomain
      // khi có nhập, BE báo nếu sai mã. Mock: có nhập thì tra danh sách mẫu.
      final linked = _linkedShop;
      final lookup = _shopKey.currentState;
      final noShop =
          linked == null &&
          (remote ? _shopCtrl.text.trim().isEmpty : lookup!.isEmpty);
      final shop = remote || noShop || linked != null
          ? null
          : await lookup!.resolve();
      if (!mounted) return;
      final valid = _formKey.currentState!.validate();
      setState(() => _agreeError = !_agreed);
      if (!valid ||
          (!remote && !noShop && linked == null && shop == null) ||
          !_agreed) {
        return;
      }

      final email = _emailCtrl.text.trim();
      final session = await ref
          .read(registrationRepositoryProvider)
          .register(
            RegistrationRequest(
              shopCode: noShop
                  ? null
                  : linked ?? shop?.code ?? _shopCtrl.text.trim().toLowerCase(),
              fullName: _nameCtrl.text,
              email: email,
              phone: _phoneCtrl.text,
              password: _passwordCtrl.text,
            ),
          );
      if (!mounted) return;
      if (session != null) {
        // BE trả phiên luôn: vào thẳng app, router đưa tới khu khách.
        await ref.read(authControllerProvider.notifier).signIn(session);
        if (_consent) await grantSignupConsent(ref, session);
        return;
      }
      final linkedName = linked == null
          ? null
          : ref.read(shopPreviewProvider(linked)).value?.name ?? linked;
      await context.push(
        Routes.registerVerify,
        extra: RegisterOtpArgs(
          email: email,
          shopName: shop?.name ?? linkedName,
          contactConsent: _consent,
        ),
      );
    } on RegisterFailure catch (f) {
      if (!mounted) return;
      switch (f.kind) {
        case RegisterFailureKind.emailTaken:
          setState(() => _emailError = f.message);
        case RegisterFailureKind.shopNotFound:
          setState(() => _shopError = context.l10n.registerShopNotFound);
        case RegisterFailureKind.other:
          showSoToast(context, f.message);
      }
    } catch (_) {
      if (mounted) showSoToast(context, context.l10n.errCheckConnection);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _backToLogin() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.soColors;
    final remote = ref.watch(registerUseRemoteProvider);
    final linked = ref.watch(pendingShopJoinProvider);
    void clearShopError() {
      if (_shopError != null) setState(() => _shopError = null);
    }

    return Form(
      key: _formKey,
      child: SoScaffold(
        appBar: SoAppBar(title: context.l10n.registerTitle),
        bottomBar: SoActionBar(
          stacked: true,
          primary: SoButton(
            key: const Key('register_submit'),
            label: context.l10n.registerSubmit,
            loading: _busy,
            onPressed: _submit,
          ),
          secondary: SoButton.ghost(
            key: const Key('register_login'),
            label: context.l10n.registerHaveAccount,
            onPressed: _busy ? null : _backToLogin,
          ),
        ),
        slivers: [
          // Form: dựng hết các ô một lần để validate() thấy mọi ô.
          SliverPadding(
            padding: SoSpace.page,
            sliver: SliverToBoxAdapter(
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!remote) ...[
                      SoMockBanner(message: context.l10n.registerMockHint),
                      const SizedBox(height: SoSpace.s16),
                    ],
                    if (linked != null) ...[
                      _LinkedShopCard(code: linked),
                      const SizedBox(height: SoSpace.s16),
                    ] else ...[
                      Text(
                        context.l10n.registerShopCodeHelp,
                        style: context.textTheme.bodyMedium?.copyWith(
                          color: c.ink2,
                        ),
                      ),
                      const SizedBox(height: SoSpace.s16),
                    ],
                    Container(
                      padding: SoSpace.card,
                      decoration: SoShape.card(c),
                      child: linked != null
                          ? SoTextField(
                              key: const Key('register_shop_code'),
                              label: context.l10n.valShopCodeField,
                              controller: _shopCtrl,
                              mono: true,
                              enabled: false,
                              errorText: _shopError,
                              errorKey: const Key('register_shop_error'),
                            )
                          : remote
                          ? SoTextField(
                              key: const Key('register_shop_code'),
                              label: context.l10n.registerShopCodeOptional,
                              controller: _shopCtrl,
                              hint: context.l10n.exampleHint('shopdemo'),
                              mono: true,
                              inputFormatters: subdomainFormatters,
                              textInputAction: TextInputAction.next,
                              // Không bắt buộc: chỉ kiểm khi có nhập.
                              validator: (v) => (v ?? '').trim().isEmpty
                                  ? null
                                  : Validators.subdomain(v),
                              errorText: _shopError,
                              errorKey: const Key('register_shop_error'),
                              onChanged: (_) => clearShopError(),
                            )
                          : ShopCodeLookup(
                              key: _shopKey,
                              keyPrefix: 'register_shop',
                              optional: true,
                              errorText: _shopError,
                              onChanged: (_) => clearShopError(),
                            ),
                    ),
                    const SizedBox(height: SoSpace.cardGap),
                    Container(
                      padding: SoSpace.card,
                      decoration: SoShape.card(c),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SoTextField(
                            key: const Key('register_name'),
                            label: context.l10n.registerFullName,
                            controller: _nameCtrl,
                            hint: context.l10n.registerFullNameHint,
                            autofillHints: const [AutofillHints.name],
                            textInputAction: TextInputAction.next,
                            validator: (v) => Validators.required(
                              v,
                              field: context.l10n.registerFullName,
                            ),
                          ),
                          const SizedBox(height: SoSpace.s16),
                          SoTextField(
                            key: const Key('register_email'),
                            label: l10n.email,
                            controller: _emailCtrl,
                            hint: 'ten@email.com',
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            textInputAction: TextInputAction.next,
                            validator: Validators.email,
                            errorText: _emailError,
                            errorKey: const Key('register_email_error'),
                            onChanged: (_) {
                              if (_emailError != null) {
                                setState(() => _emailError = null);
                              }
                            },
                          ),
                          const SizedBox(height: SoSpace.s16),
                          SoTextField(
                            key: const Key('register_phone'),
                            label: context.l10n.valPhoneField,
                            controller: _phoneCtrl,
                            hint: context.l10n.exampleHint('0901234567'),
                            keyboardType: TextInputType.phone,
                            autofillHints: const [
                              AutofillHints.telephoneNumber,
                            ],
                            inputFormatters: phoneFormatters,
                            textInputAction: TextInputAction.next,
                            validator: Validators.phone,
                          ),
                          const SizedBox(height: SoSpace.s16),
                          SoTextField(
                            key: const Key('register_password'),
                            label: l10n.password,
                            controller: _passwordCtrl,
                            obscureText: _obscure,
                            helper: l10n.newPasswordHelper,
                            autofillHints: const [AutofillHints.newPassword],
                            validator: Validators.newPassword,
                            suffix: IconButton(
                              tooltip: _obscure
                                  ? l10n.showPassword
                                  : l10n.hidePassword,
                              icon: Icon(
                                _obscure ? LucideIcons.eye : LucideIcons.eyeOff,
                                color: c.ink2,
                              ),
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: SoSpace.s8),
                    _CheckRow(
                      rowKey: const Key('register_consent'),
                      label: context.l10n.registerContactConsent,
                      value: _consent,
                      onChanged: (v) => setState(() => _consent = v),
                    ),
                    _TermsRow(
                      agreed: _agreed,
                      showError: _agreeError && !_agreed,
                      onChanged: (v) => setState(() => _agreed = v),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Thẻ "Bạn sẽ tham gia" khi mở bằng link / QR: tên cửa hàng từ API
/// storefront công khai, lỗi thì hiện mã cửa hàng.
class _LinkedShopCard extends ConsumerWidget {
  const _LinkedShopCard({required this.code});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.soColors;
    final preview = ref.watch(shopPreviewProvider(code));
    final name = preview.value?.name ?? code;
    return Container(
      key: const Key('register_linked_shop'),
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: Row(
        children: [
          SoShopLogo(name: name, logoUrl: preview.value?.logoUrl),
          const SizedBox(width: SoSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.otpYouWillJoin,
                  style: context.textTheme.bodySmall?.copyWith(color: c.ink2),
                ),
                Text(
                  name,
                  key: const Key('register_linked_shop_name'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.titleMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Hàng có ô tick, chạm cả hàng để đổi.
class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.rowKey,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final Key rowKey;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return InkWell(
      key: rowKey,
      customBorder: SoShape.squircle(SoRadius.mdAll),
      onTap: () => onChanged(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: SoSize.touch),
        child: Row(
          children: [
            Checkbox(
              value: value,
              activeColor: c.brand,
              side: BorderSide(color: c.muted, width: 1.5),
              onChanged: (v) => onChanged(v ?? false),
            ),
            Expanded(child: Text(label, style: context.textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }
}

/// Ô đồng ý điều khoản: chạm cả hàng để tick. Chưa tick mà bấm "Tạo tài
/// khoản" thì báo lỗi ngay dưới.
class _TermsRow extends StatelessWidget {
  const _TermsRow({
    required this.agreed,
    required this.showError,
    required this.onChanged,
  });

  final bool agreed;
  final bool showError;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: const Key('register_terms'),
          customBorder: SoShape.squircle(SoRadius.mdAll),
          onTap: () => onChanged(!agreed),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: SoSize.touch),
            child: Row(
              children: [
                Checkbox(
                  value: agreed,
                  activeColor: c.brand,
                  side: BorderSide(
                    color: showError ? c.danger : c.muted,
                    width: 1.5,
                  ),
                  onChanged: (v) => onChanged(v ?? false),
                ),
                Expanded(
                  child: Text(
                    context.l10n.registerAgreeTerms,
                    style: context.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showError)
          Padding(
            padding: const EdgeInsets.only(left: SoSize.touch),
            child: Text(
              context.l10n.registerAgreeRequired,
              key: const Key('register_terms_error'),
              style: context.textTheme.bodySmall?.copyWith(color: c.danger),
            ),
          ),
      ],
    );
  }
}

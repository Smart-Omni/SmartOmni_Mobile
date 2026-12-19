import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/app_config.dart';
import '../../../app/router/app_router.dart';
import '../../../app/router/routes.dart';
import '../../../core/auth/session.dart';
import '../../../core/design/design.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../loyalty/presentation/email_verify_sheet.dart';
import '../../loyalty/presentation/loyalty_providers.dart';
import '../../marketplace/presentation/marketplace_oauth.dart';
import '../domain/customer_shop.dart';
import '../domain/shop_link.dart';
import 'customer_shop_providers.dart';

/// Domain gốc của link cửa hàng (host của `apiBaseUrl`, xem
/// [shopLinkDomainFor]).
final shopLinkDomainProvider = Provider<String>(
  (ref) => shopLinkDomainFor(ref.watch(appConfigProvider).apiBaseUrl),
);

/// Cửa hàng khách vừa mở bằng link / QR, chờ xử lý (đăng ký, đăng nhập hoặc
/// đổi cửa hàng). `null` = không có gì chờ. Xử lý xong thì [clear].
class PendingShopJoinNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String subdomain) => state = subdomain;

  void clear() => state = null;

  /// Link là của cửa hàng SmartOmni thì ghi nhớ và trả `true`.
  bool offerLink(String raw) {
    final sub = parseShopLink(
      raw,
      baseDomain: ref.read(shopLinkDomainProvider),
    );
    if (sub == null) return false;
    set(sub);
    return true;
  }

  /// Khách đã đăng nhập: vào cửa hàng đang chờ (`switch-shop`, BE tự tạo
  /// membership). Xóa pending **trước** khi gọi BE để không xử lý hai lần,
  /// kể cả khi lỗi (lỗi thì ném `ApiException`, giữ cửa hàng cũ). Trả
  /// `false` khi không có gì chờ.
  Future<bool> joinAsCustomer() async {
    final sub = state;
    if (sub == null) return false;
    state = null;
    final session = ref.read(currentSessionProvider);
    if (session?.subdomain?.toLowerCase() != sub) {
      await ref.read(authControllerProvider.notifier).switchShop(sub);
    }
    return true;
  }
}

/// Tên cửa hàng theo mã (API storefront công khai) cho đầu màn Đăng ký.
final shopPreviewProvider = FutureProvider.autoDispose
    .family<ShopPreview, String>(
      (ref, code) => ref.read(customerShopRepositoryProvider).previewShop(code),
    );

/// Sau khi đăng ký có tick "Cho cửa hàng xem email và SĐT": gọi
/// `PUT /loyalty/me/consent` cho cửa hàng của phiên. Lỗi thì bỏ qua (khách
/// bật lại ở C-40).
Future<void> grantSignupConsent(WidgetRef ref, Session session) async {
  final tenantId = session.tenantId;
  if (tenantId == null) return;
  try {
    await ref
        .read(loyaltyRepositoryProvider)
        .setContactConsent(tenantId: tenantId, granted: true);
  } catch (_) {}
}

final pendingShopJoinProvider =
    NotifierProvider<PendingShopJoinNotifier, String?>(
      PendingShopJoinNotifier.new,
    );

/// Nghe deep link `https://<sub>.<domain>/...` (mở app từ camera của máy)
/// cho cả app, đặt dưới `MaterialApp`. Link `smartomni://oauth` do
/// [MarketplaceOAuthListener] xử lý.
class ShopLinkListener extends ConsumerStatefulWidget {
  const ShopLinkListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ShopLinkListener> createState() => _ShopLinkListenerState();
}

class _ShopLinkListenerState extends ConsumerState<ShopLinkListener> {
  StreamSubscription<Uri>? _links;
  Uri? _last;

  @override
  void initState() {
    super.initState();
    final source = ref.read(deepLinkSourceProvider);
    _links = source.links.listen(_handle, onError: (_) {});
    unawaited(_initial(source));
  }

  Future<void> _initial(DeepLinkSource source) async {
    try {
      final uri = await source.initialLink();
      if (uri != null && mounted) _handle(uri);
    } catch (_) {}
  }

  void _handle(Uri uri) {
    if (uri.scheme != 'https' && uri.scheme != 'http') return;
    // Link đầu có thể đến cả qua `initialLink` lẫn stream.
    if (uri == _last) return;
    _last = uri;
    ref.read(pendingShopJoinProvider.notifier).offerLink(uri.toString());
  }

  @override
  void dispose() {
    _links?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Xử lý cửa hàng đang chờ ([pendingShopJoinProvider]) theo trạng thái đăng
/// nhập, đặt dưới `MaterialApp`:
///
/// - Chưa đăng nhập: mở A-05 Đăng ký (mã cửa hàng điền sẵn và khóa). Pending
///   giữ tới khi đăng ký / đăng nhập xong.
/// - Khách: vào cửa hàng (`switch-shop`), xóa pending, rồi tới C-30 Claim
///   đơn; chưa xác minh email thì mở sheet xác minh trước.
/// - Tenant Admin / Manager: hỏi "Đăng xuất để dùng tài khoản khách?", không
///   tự đăng xuất. Không đồng ý thì xóa pending.
class ShopJoinCoordinator extends ConsumerStatefulWidget {
  const ShopJoinCoordinator({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ShopJoinCoordinator> createState() =>
      _ShopJoinCoordinatorState();
}

class _ShopJoinCoordinatorState extends ConsumerState<ShopJoinCoordinator> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ref
      ..listenManual(pendingShopJoinProvider, (_, _) => _schedule())
      ..listenManual(authControllerProvider, (_, _) => _schedule());
  }

  /// Chờ khung hình xong để router đã đổi trang theo trạng thái đăng nhập.
  void _schedule() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) unawaited(_process());
  });

  BuildContext? get _navContext =>
      rootNavigatorKey.currentState?.overlay?.context;

  Future<void> _process() async {
    if (_busy || ref.read(pendingShopJoinProvider) == null) return;
    final router = ref.read(routerProvider);
    switch (ref.read(authControllerProvider)) {
      case AuthUnknown():
        return;
      case Unauthenticated():
        const stay = [Routes.register, Routes.registerVerify, Routes.login];
        final here = router.routerDelegate.currentConfiguration.uri.path;
        if (!stay.contains(here)) router.go(Routes.register);
      case Authenticated(:final session) when !session.role.isCustomer:
        _busy = true;
        try {
          await _askLogout();
        } finally {
          _busy = false;
        }
      case Authenticated():
        _busy = true;
        try {
          await _joinAsCustomer();
        } finally {
          _busy = false;
        }
    }
  }

  Future<void> _askLogout() async {
    final context = _navContext;
    if (context == null) return;
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('shop_join_logout_dialog'),
        title: Text(l10n.shopJoinLogoutTitle),
        content: Text(l10n.shopJoinLogoutMessage),
        actions: [
          TextButton(
            key: const Key('shop_join_logout_cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            key: const Key('shop_join_logout_confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.logout),
          ),
        ],
      ),
    );
    if (ok != true) {
      ref.read(pendingShopJoinProvider.notifier).clear();
      return;
    }
    // Pending giữ lại: sau khi đăng xuất, luồng "chưa đăng nhập" mở A-05.
    await ref.read(authControllerProvider.notifier).logout();
  }

  Future<void> _joinAsCustomer() async {
    final router = ref.read(routerProvider);
    try {
      await ref.read(pendingShopJoinProvider.notifier).joinAsCustomer();
    } catch (e) {
      final context = _navContext;
      if (context != null && context.mounted) {
        showSoToast(context, AsyncValueView.errorMessage(e));
      }
      return;
    }
    final tenantId = ref.read(currentSessionProvider)?.tenantId;
    var verified = true;
    if (tenantId != null) {
      try {
        verified =
            (await ref.read(loyaltyRepositoryProvider).getSummary(tenantId))
                .emailVerified;
      } catch (_) {
        // Không đọc được: vào Claim, BE vẫn chặn nếu chưa xác minh.
      }
    }
    if (!verified) {
      router.go(Routes.customerLoyalty);
      await WidgetsBinding.instance.endOfFrame;
      final context = _navContext;
      if (context == null || !context.mounted) return;
      if (!await showEmailVerifySheet(context)) return;
    }
    router.go(Routes.customerClaim);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

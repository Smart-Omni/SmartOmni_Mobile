import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/app_config.dart';
import '../../marketplace/presentation/marketplace_oauth.dart';
import '../domain/shop_link.dart';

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

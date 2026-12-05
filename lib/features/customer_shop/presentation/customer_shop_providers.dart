import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/customer_shop_mock_repository.dart';
import '../data/customer_shop_remote_repository.dart';
import '../domain/customer_shop.dart';

/// `true`: C-00 gọi BE thật (`/loyalty/me/shops`, `switch-shop`), không hiện
/// `SoMockBanner`. `false`: dữ liệu mẫu.
final customerShopUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.customerShops),
);

/// Mock: tạo lại theo tài khoản (đăng xuất rồi vào lại là tạo mới), để danh
/// sách cửa hàng không mang sang tài khoản khác trên cùng máy. Chỉ theo
/// email, không theo cả phiên: chuyển cửa hàng đổi phiên nhưng vẫn giữ các
/// cửa hàng vừa tham gia.
final customerShopRepositoryProvider = Provider<CustomerShopRepository>((ref) {
  if (ref.watch(customerShopUseRemoteProvider)) {
    return CustomerShopRemoteRepository(ref.watch(dioProvider));
  }
  final email = ref.watch(currentSessionProvider.select((s) => s?.email));
  // Tài khoản vừa đăng ký (A-05): chỉ có cửa hàng đã chọn khi đăng ký.
  final registered = ref.read(mockAccountStoreProvider).find(email);
  return CustomerShopMockRepository(
    joinedCodes: registered == null ? null : [registered.shopCode],
  );
});

/// Các cửa hàng khách đã tham gia. Tải lại khi đổi tài khoản hoặc chuyển
/// cửa hàng (điểm, membership mới).
final myShopsProvider = FutureProvider<List<CustomerShop>>((ref) {
  ref.watch(currentSessionProvider.select((s) => (s?.userId, s?.tenantId)));
  return ref.watch(customerShopRepositoryProvider).listMyShops();
});

/// Cửa hàng khách chọn ở C-00; `null` = chưa chọn (dùng cửa hàng đầu tiên).
class SelectedShopNotifier extends Notifier<int?> {
  @override
  int? build() {
    // Phiên đăng nhập mới thì bỏ lựa chọn cũ.
    ref.watch(currentSessionProvider);
    return null;
  }

  void select(int tenantId) => state = tenantId;
}

final selectedShopIdProvider = NotifierProvider<SelectedShopNotifier, int?>(
  SelectedShopNotifier.new,
);

/// Cửa hàng đang xem: cửa hàng đã chọn, hoặc cửa hàng đầu tiên trong danh
/// sách. `null` khi khách chưa tham gia cửa hàng nào. Sản phẩm, điểm,
/// voucher, claim đều đọc theo cửa hàng này.
final currentShopProvider = FutureProvider<CustomerShop?>((ref) async {
  final shops = await ref.watch(myShopsProvider.future);
  final selected = ref.watch(selectedShopIdProvider);
  return shops.where((s) => s.tenantId == selected).firstOrNull ??
      shops.firstOrNull;
});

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
    joinedCodes: registered == null ? null : [?registered.shopCode],
    store: ref.read(mockAccountStoreProvider),
    email: email,
  );
});

/// Các cửa hàng khách đã tham gia. Tải lại khi đổi tài khoản hoặc chuyển
/// cửa hàng (điểm, membership mới).
final myShopsProvider = FutureProvider<List<CustomerShop>>((ref) {
  ref.watch(currentSessionProvider.select((s) => (s?.userId, s?.tenantId)));
  return ref.watch(customerShopRepositoryProvider).listMyShops();
});

/// Cửa hàng đang xem = cửa hàng của phiên (`session.tenantId`): BE đọc tenant
/// từ JWT, nên đổi cửa hàng là đổi token (`AuthController.switchShop`), không
/// phải đổi state cục bộ. `null` khi phiên chưa gắn cửa hàng (khách mới, máy
/// mới) hoặc cửa hàng không còn trong danh sách: lúc đó các màn hiện
/// `NoShopState` và KHÔNG gọi API loyalty (BE trả 403 khi thiếu tenant).
/// Sản phẩm, điểm, voucher, claim đều đọc theo cửa hàng này.
final currentShopProvider = FutureProvider<CustomerShop?>((ref) async {
  final tenantId = ref.watch(currentSessionProvider.select((s) => s?.tenantId));
  if (tenantId == null) return null;
  final shops = await ref.watch(myShopsProvider.future);
  return shops.where((s) => s.tenantId == tenantId).firstOrNull;
});

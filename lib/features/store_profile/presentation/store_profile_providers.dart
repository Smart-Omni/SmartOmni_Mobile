import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/store_profile_repositories.dart';
import '../domain/store_profile.dart';

final storeProfileRepositoryProvider = Provider<StoreProfileRepository>((ref) {
  if (ref.watch(appConfigProvider).usesRemote(ApiFeature.storeProfile)) {
    return StoreProfileRemoteRepository(ref.watch(dioProvider));
  }
  final (tenantId, subdomain) = ref.watch(
    currentSessionProvider.select((s) => (s?.tenantId, s?.subdomain)),
  );
  return StoreProfileMockRepository(
    store: ref.watch(mockAccountStoreProvider),
    tenantId: tenantId,
    subdomain: subdomain,
  );
});

/// Hồ sơ cửa hàng cho màn "Hồ sơ cửa hàng" (chỉ Tenant Admin).
final storeProfileProvider = FutureProvider.autoDispose<StoreProfile>(
  (ref) => ref.watch(storeProfileRepositoryProvider).getProfile(),
);

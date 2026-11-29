import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/models/platform.dart';
import '../../../core/network/api_client.dart';
import '../data/loyalty_tier_repositories.dart';
import '../domain/loyalty_tiers.dart';

/// `false`: T-30 dùng dữ liệu mẫu và hiện `SoMockBanner`.
final loyaltyTiersUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.loyaltyTiers),
);

final loyaltyTierRepositoryProvider = Provider<LoyaltyTierRepository>(
  (ref) => ref.watch(loyaltyTiersUseRemoteProvider)
      ? LoyaltyTierRemoteRepository(ref.watch(dioProvider))
      : LoyaltyTierMockRepository(),
);

/// Mốc của từng shop đang kết nối.
final tierSetupsProvider = FutureProvider.autoDispose<List<TierSetup>>(
  (ref) => ref.watch(loyaltyTierRepositoryProvider).getSetups(),
);

/// Lô mã TikTok; chỉ gọi khi có shop TikTok đang kết nối.
final tiktokBatchesProvider = FutureProvider.autoDispose<List<TiktokBatch>>((
  ref,
) async {
  final setups = await ref.watch(tierSetupsProvider.future);
  if (!setups.any((s) => s.platform == Platform.tiktokShop)) return const [];
  return ref.watch(loyaltyTierRepositoryProvider).tiktokBatches();
});

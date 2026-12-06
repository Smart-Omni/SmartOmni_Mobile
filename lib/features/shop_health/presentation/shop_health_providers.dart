import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/clock.dart';
import '../data/shop_health_repositories.dart';
import '../domain/shop_health.dart';

/// `false`: M-70 là dữ liệu mẫu, màn hiện `SoMockBanner`.
final shopHealthUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.shopHealth),
);

final shopHealthRepositoryProvider = Provider<ShopHealthRepository>(
  (ref) => ref.watch(shopHealthUseRemoteProvider)
      ? ShopHealthRemoteRepository(ref.watch(dioProvider))
      : ShopHealthMockRepository(clock: ref.watch(clockProvider)),
);

final shopHealthProvider = FutureProvider.autoDispose<ShopHealth>(
  (ref) => ref.watch(shopHealthRepositoryProvider).fetch(),
);

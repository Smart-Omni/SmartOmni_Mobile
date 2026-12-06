import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/clock.dart';
import '../data/marketplace_voucher_repositories.dart';
import '../domain/marketplace_voucher.dart';

/// `false`: M-80 là dữ liệu mẫu, màn hiện `SoMockBanner`.
final vouchersUseRemoteProvider = Provider<bool>(
  (ref) =>
      ref.watch(appConfigProvider).usesRemote(ApiFeature.marketplaceVouchers),
);

final shopeeVoucherRepositoryProvider = Provider<ShopeeVoucherRepository>(
  (ref) => ref.watch(vouchersUseRemoteProvider)
      ? ShopeeVoucherRemoteRepository(ref.watch(dioProvider))
      : ShopeeVoucherMockRepository(clock: ref.watch(clockProvider)),
);

final tiktokVoucherRepositoryProvider = Provider<TiktokVoucherRepository>(
  (ref) => ref.watch(vouchersUseRemoteProvider)
      ? TiktokVoucherRemoteRepository(ref.watch(dioProvider))
      : TiktokVoucherMockRepository(clock: ref.watch(clockProvider)),
);

final shopeeVouchersProvider = FutureProvider.autoDispose
    .family<List<ShopeeVoucher>, ShopeeVoucherFilter>(
      (ref, f) => ref.watch(shopeeVoucherRepositoryProvider).list(f),
    );

final tiktokVouchersProvider = FutureProvider.autoDispose<List<TiktokVoucher>>(
  (ref) => ref.watch(tiktokVoucherRepositoryProvider).list(),
);

/// Chi tiết một voucher Shopee (`GET …/vouchers/{id}`).
final shopeeVoucherDetailProvider = FutureProvider.autoDispose
    .family<ShopeeVoucher, int>(
      (ref, id) => ref.watch(shopeeVoucherRepositoryProvider).detail(id),
    );

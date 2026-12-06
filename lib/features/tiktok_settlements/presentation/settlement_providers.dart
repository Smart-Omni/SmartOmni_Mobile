import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../data/settlement_repositories.dart';
import '../domain/settlement.dart';

/// `false`: T-70 là dữ liệu mẫu, màn hiện `SoMockBanner`.
final settlementsUseRemoteProvider = Provider<bool>(
  (ref) =>
      ref.watch(appConfigProvider).usesRemote(ApiFeature.tiktokSettlements),
);

final settlementRepositoryProvider = Provider<SettlementRepository>(
  (ref) => ref.watch(settlementsUseRemoteProvider)
      ? SettlementRemoteRepository(ref.watch(dioProvider))
      : SettlementMockRepository(),
);

/// Một trang: khoảng ngày + `pageToken` (`null` = trang đầu).
final settlementPageProvider = FutureProvider.autoDispose
    .family<SettlementPage, (SettlementRange, String?)>(
      (ref, k) =>
          ref.watch(settlementRepositoryProvider).page(k.$1, pageToken: k.$2),
    );

final tiktokEscrowProvider = FutureProvider.autoDispose
    .family<TiktokEscrow, String>(
      (ref, id) => ref.watch(settlementRepositoryProvider).escrow(id),
    );

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/clock.dart';
import '../data/voucher_request_repositories.dart';
import '../domain/voucher_request.dart';

/// `false`: M-81 là dữ liệu mẫu, màn hiện `SoMockBanner`.
final voucherRequestsUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.voucherRequests),
);

final voucherRequestRepositoryProvider = Provider<VoucherRequestRepository>(
  (ref) => ref.watch(voucherRequestsUseRemoteProvider)
      ? VoucherRequestRemoteRepository(ref.watch(dioProvider))
      : VoucherRequestMockRepository(clock: ref.watch(clockProvider)),
);

final voucherRequestsProvider =
    FutureProvider.autoDispose<List<VoucherRequest>>(
      (ref) => ref.watch(voucherRequestRepositoryProvider).list(),
    );

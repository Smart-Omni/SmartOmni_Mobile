import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../data/catalog_repositories.dart';
import '../domain/catalog_repository.dart';

/// `false`: M-30/M-31 là dữ liệu mẫu, màn hiện `SoMockBanner`.
final catalogUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.catalog),
);

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return ref.watch(catalogUseRemoteProvider)
      ? CatalogRemoteRepository(ref.watch(dioProvider))
      : CatalogMockRepository();
});

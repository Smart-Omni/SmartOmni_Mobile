import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_response.dart';
import '../../inventory/presentation/inventory_providers.dart';
import '../../orders/domain/order.dart';
import '../../orders/presentation/orders_providers.dart';
import '../data/sales_insights_repositories.dart';
import '../domain/sales_insights.dart';

final salesInsightsUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.salesInsights),
);

final salesInsightsRepositoryProvider = Provider<SalesInsightsRepository>(
  (ref) => ref.watch(salesInsightsUseRemoteProvider)
      ? SalesInsightsRemoteRepository(ref.watch(dioProvider))
      : const SalesInsightsMockRepository(),
);

/// Kỳ đang chọn ở M-10 Admin (mặc định 7 ngày như BE).
class InsightsPeriodNotifier extends Notifier<InsightsPeriod> {
  @override
  InsightsPeriod build() => InsightsPeriod.days7;

  void select(InsightsPeriod period) => state = period;
}

final insightsPeriodProvider =
    NotifierProvider<InsightsPeriodNotifier, InsightsPeriod>(
      InsightsPeriodNotifier.new,
    );

/// Doanh thu của kỳ đang chọn; đổi kỳ thì gọi lại API.
final salesInsightsProvider = FutureProvider.autoDispose<SalesInsights>(
  (ref) => ref
      .watch(salesInsightsRepositoryProvider)
      .fetch(ref.watch(insightsPeriodProvider)),
);

/// Số đơn tối đa M-10 đọc để đếm ô (BE chưa lọc theo trạng thái / ngày).
const dashboardOrdersPageSize = 100;

/// Trang đơn mới nhất cho các ô và nhóm "Đơn cần xử lý" của M-10.
final dashboardOrdersProvider = FutureProvider.autoDispose<PageResult<Order>>(
  (ref) => ref
      .watch(ordersRepositoryProvider)
      .fetchOrders(size: dashboardOrdersPageSize),
);

/// Cả màn M-10 là dữ liệu mẫu (đơn, tồn kho và doanh thu đều chưa nối BE):
/// chỉ khi đó mới hiện `SoMockBanner` (docs/API_CONTRACT.md mục 0.1).
final dashboardAllMockProvider = Provider<bool>(
  (ref) =>
      !ref.watch(ordersUseRemoteProvider) &&
      !ref.watch(inventoryUseRemoteProvider) &&
      !ref.watch(salesInsightsUseRemoteProvider),
);

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_response.dart';
import '../../../core/utils/clock.dart';
import '../../inventory/presentation/inventory_providers.dart';
import '../../order_hub/presentation/order_hub_providers.dart';
import '../../returns/presentation/returns_providers.dart';
import '../../sales_calendar/presentation/sales_calendar_providers.dart';
import '../../shop_health/presentation/shop_health_providers.dart';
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

/// Doanh thu hôm nay (00:00 giờ Việt Nam tới bây giờ) cho ô kính của M-10
/// Admin. Provider riêng: lỗi ở đây không làm hỏng các ô khác.
final todayRevenueProvider = FutureProvider.autoDispose<double?>((ref) async {
  final range = todayRangeVn(ref.watch(clockProvider)());
  final insights = await ref
      .watch(salesInsightsRepositoryProvider)
      .fetchRange(range.from, range.to);
  return insights.totalSales;
});

/// Số đơn tối đa M-10 đọc để đếm ô (BE chưa lọc theo trạng thái / ngày).
const dashboardOrdersPageSize = 100;

/// Trang đơn mới nhất cho các ô và nhóm "Đơn cần xử lý" của M-10.
final dashboardOrdersProvider = FutureProvider.autoDispose<PageResult<Order>>(
  (ref) => ref
      .watch(ordersRepositoryProvider)
      .fetchOrders(size: dashboardOrdersPageSize),
);

/// Cả màn M-10 là dữ liệu mẫu (mọi khối đều chưa nối BE): chỉ khi đó mới
/// hiện `SoMockBanner` (docs/API_CONTRACT.md mục 0.1).
final dashboardAllMockProvider = Provider<bool>(
  (ref) =>
      !ref.watch(ordersUseRemoteProvider) &&
      !ref.watch(orderHubUseRemoteProvider) &&
      !ref.watch(returnsUseRemoteProvider) &&
      !ref.watch(inventoryUseRemoteProvider) &&
      !ref.watch(salesInsightsUseRemoteProvider) &&
      !ref.watch(salesCalendarUseRemoteProvider) &&
      !ref.watch(shopHealthUseRemoteProvider),
);

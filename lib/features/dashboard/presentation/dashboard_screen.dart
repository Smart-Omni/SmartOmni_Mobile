import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/user_role.dart';
import '../../../core/design/design.dart';
import '../../account/presentation/account_providers.dart';
import '../../auth/presentation/auth_controller.dart';
import 'dashboard_blocks.dart';
import 'dashboard_providers.dart';
import '../../../l10n/l10n.dart';

/// M-10 Tổng quan của Merchant, ưu tiên việc cần làm. Từ trên xuống:
/// 1. lời chào + cửa hàng; 2. "Cần xử lý ngay" (4 ô mở đúng màn đã lọc);
/// 3. "Sắp tới" (Lịch bán hàng); 4. Tenant Admin: Doanh thu (hôm nay, kỳ
/// 7/30/90, biểu đồ 2 sàn, top 5) — Manager: top 5 bán chạy theo số
/// lượng, không có số tiền; 5. Sức khỏe gian hàng.
///
/// Mỗi khối dùng lại provider của màn gốc (PR 4–8) và tải / lỗi riêng; kéo
/// để tải lại tất cả.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(currentRoleProvider);
    final isAdmin = role == UserRole.tenantAdmin;
    final shopName = ref.watch(accountProfileProvider).value?.storeName;
    final allMock = ref.watch(dashboardAllMockProvider);

    return SoScaffold(
      appBar: SoAppBar.root(
        title: isAdmin
            ? context.l10n.dashTitleAdmin
            : context.l10n.dashTitleStaff,
        subtitle: [?shopName, ?role?.label].join(' · '),
      ),
      onRefresh: () => refreshDashboard(ref, withRevenue: isAdmin),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (allMock) ...[
                SoMockBanner(message: context.l10n.dashMockNote),
                const SizedBox(height: SoSpace.s16),
              ],
              const DashGreeting(),
              const DashActionNow(),
              const DashUpcoming(),
              if (isAdmin) const DashRevenue() else const DashTopSellers(),
              const DashHealth(),
            ],
          ),
        ),
      ],
    );
  }
}

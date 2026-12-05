import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/router/routes.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/design/design.dart';
import '../../../core/models/platform.dart';
import '../../../core/widgets/state_views.dart';
import '../../../l10n/l10n.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../marketplace/domain/marketplace_connection.dart';
import '../../marketplace/presentation/marketplace_providers.dart';
import '../domain/catalog.dart';
import 'catalog_providers.dart';

/// Mở sheet "Đồng bộ từ sàn" (thay cho "Thêm sản phẩm" tay). Cuối sheet có
/// lối vào Lịch sử đồng bộ.
Future<void> showSyncSheet(BuildContext context) => showSoBottomSheet<void>(
  context: context,
  builder: (_) => const SyncSheet(),
);

/// Logo sàn trong `assets/brand`.
String platformLogo(Platform p) => switch (p) {
  Platform.shopee => 'assets/brand/logo-shopee.png',
  Platform.tiktokShop => 'assets/brand/tiktok-shop-logo.png',
};

/// Mỗi sàn một dòng: logo, tình trạng kết nối, nút "Đồng bộ" và kết quả lần
/// vừa chạy. Sàn chưa kết nối thì mờ; Tenant Admin thấy lối sang T-10.
class SyncSheet extends ConsumerWidget {
  const SyncSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connections = ref.watch(connectionsProvider);
    final sync = ref.watch(catalogSyncProvider);
    final busy = sync.values.any((s) => s.running);
    final isAdmin = ref.watch(currentRoleProvider) == UserRole.tenantAdmin;
    return SoBottomSheet(
      title: context.l10n.syncSheetTitle,
      secondary: SoButton.secondary(
        key: const Key('sync_close'),
        label: context.l10n.close,
        onPressed: () => Navigator.of(context).pop(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.l10n.syncSheetIntro,
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.soColors.ink2,
            ),
          ),
          const SizedBox(height: SoSpace.s16),
          Container(
            decoration: SoShape.card(context.soColors),
            child: Column(
              children: [
                for (final (i, platform) in Platform.values.indexed) ...[
                  if (i > 0) const Divider(indent: SoSpace.s16),
                  _PlatformRow(
                    platform: platform,
                    // Chưa tải được kết nối (đang tải, lỗi, nhân viên không
                    // có quyền xem): để BE quyết, không chặn nút.
                    connection: connections.hasValue
                        ? connectionFor(connections.value!, platform)
                        : null,
                    known: connections.hasValue,
                    state: sync[platform],
                    busy: busy,
                    canOpenConnections: isAdmin,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: SoSpace.s12),
          SoListGroup(
            children: [
              SoListRow(
                key: const Key('sync_open_history'),
                icon: LucideIcons.history,
                title: context.l10n.productsHistory,
                onTap: () {
                  Navigator.of(context).pop();
                  context.push(Routes.merchantSyncHistory);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlatformRow extends ConsumerWidget {
  const _PlatformRow({
    required this.platform,
    required this.connection,
    required this.known,
    required this.state,
    required this.busy,
    required this.canOpenConnections,
  });

  final Platform platform;
  final MarketplaceConnection? connection;

  /// Đã biết tình trạng kết nối.
  final bool known;
  final PlatformSyncState? state;
  final bool busy;
  final bool canOpenConnections;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.soColors;
    final connected =
        !known || connection?.status == ConnectionStatus.connected;
    final running = state?.running ?? false;
    final locked = state?.locked ?? false;
    final statusText = !known
        ? null
        : switch (connection?.status) {
            ConnectionStatus.connected =>
              connection?.shopName ?? context.l10n.syncConnected,
            ConnectionStatus.error => context.l10n.syncNeedsReconnect,
            _ => context.l10n.syncNotConnected,
          };
    final result = state == null || running ? null : _Result(state: state!);

    return Padding(
      key: Key('sync_row_${platform.name}'),
      padding: SoSpace.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Opacity(
            opacity: connected ? 1 : 0.5,
            child: Row(
              children: [
                ClipRSuperellipse(
                  borderRadius: SoRadius.smAll,
                  child: Image.asset(
                    platformLogo(platform),
                    width: 36,
                    height: 36,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(width: SoSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        platform.label,
                        style: context.textTheme.titleMedium,
                      ),
                      if (statusText != null)
                        Text(
                          statusText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.bodySmall?.copyWith(
                            color: c.ink2,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: SoSpace.s8),
                SoButton(
                  key: Key('sync_${platform.name}'),
                  label: running
                      ? context.l10n.syncRunning
                      : locked
                      ? context.l10n.syncLocked
                      : context.l10n.syncAction,
                  size: SoButtonSize.small,
                  loading: running,
                  onPressed: connected && !busy && !locked
                      ? () => ref
                            .read(catalogSyncProvider.notifier)
                            .sync(platform)
                      : null,
                ),
              ],
            ),
          ),
          if (!connected && canOpenConnections)
            Padding(
              padding: const EdgeInsets.only(top: SoSpace.s4),
              child: SoButton.ghost(
                key: Key('sync_connect_${platform.name}'),
                label: context.l10n.syncOpenConnections,
                size: SoButtonSize.small,
                onPressed: () {
                  Navigator.of(context).pop();
                  context.push(Routes.merchantMarketplace);
                },
              ),
            ),
          ?result,
        ],
      ),
    );
  }
}

/// Kết quả lần đồng bộ vừa chạy: số liệu, cảnh báo giới hạn SKU, hoặc lỗi.
class _Result extends StatelessWidget {
  const _Result({required this.state});

  final PlatformSyncState state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.soColors;
    final run = state.shopeeRun;
    final report = state.tiktokReport;
    final failure = switch (state.error) {
      final Object e => AsyncValueView.errorMessage(e),
      _ when run?.status == ImportRunStatus.failed =>
        run?.errorMessage ?? l10n.syncFailed,
      _ => null,
    };
    final summary = run != null
        ? l10n.syncShopeeResult(
            run.counters.productsCreated,
            run.counters.productsUpdated,
            run.counters.productsFailed,
          )
        : report != null
        ? l10n.syncTiktokResult(
            report.importedCount,
            report.linkedExistingCount,
            report.skippedCount,
          )
        : null;
    final skuLimit =
        (run?.hitSkuLimit ?? false) || (report?.hitSkuLimit ?? false);

    return Padding(
      key: const Key('sync_result'),
      padding: const EdgeInsets.only(top: SoSpace.s12),
      child: state.stillRunning
          // Gateway cắt kết nối nhưng BE vẫn chạy: không phải lỗi.
          ? SoBanner(
              key: const Key('sync_still_running'),
              tone: SoBannerTone.info,
              title: l10n.syncStillRunningTitle,
              message: l10n.syncStillRunningMessage,
            )
          : failure != null
          ? SoBanner(
              tone: SoBannerTone.danger,
              title: l10n.syncFailed,
              message: failure,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (summary != null)
                  Text(
                    summary,
                    style: context.textTheme.bodyMedium?.copyWith(color: c.ink),
                  ),
                if (skuLimit) ...[
                  const SizedBox(height: SoSpace.s8),
                  SoBanner(
                    tone: SoBannerTone.warning,
                    title: l10n.syncSkuLimit,
                  ),
                ],
              ],
            ),
    );
  }
}

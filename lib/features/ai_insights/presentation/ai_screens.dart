import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/config/api_availability.dart';
import '../../../app/config/app_config.dart';
import '../../../core/design/design.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/formatters.dart';
import '../../account/presentation/account_providers.dart';
import '../../account/presentation/account_widgets.dart';
import '../../inventory/domain/inventory_item.dart';
import '../../inventory/presentation/inventory_providers.dart';
import '../../inventory/presentation/stock_ui.dart';
import '../data/ai_repositories.dart';
import '../domain/demand_forecast.dart';
import 'forecast_quality_card.dart';
import '../../../l10n/l10n.dart';

final aiRepositoryProvider = Provider<AiRepository>((ref) {
  return ref.watch(forecastUseRemoteProvider)
      ? AiRemoteRepository(
          ref.watch(dioProvider),
          clock: ref.watch(clockProvider),
        )
      : AiMockRepository(clock: ref.watch(clockProvider));
});

/// `false`: dự báo là dữ liệu mẫu.
final forecastUseRemoteProvider = Provider<bool>(
  (ref) => ref.watch(appConfigProvider).usesRemote(ApiFeature.aiForecast),
);

/// `true` khi dùng BE thật và `tenants/me` cho biết cửa hàng không ở gói
/// Pro: M-51 hiện ngay trạng thái "chỉ có ở gói Pro", không gọi dự báo.
/// Chưa biết gói (mock, lỗi, thiếu `planType`) thì `false`: M-51 gọi dự báo
/// và dựa vào 403 `FEATURE_NOT_AVAILABLE`.
final forecastLockedProvider = FutureProvider.autoDispose<bool>((ref) async {
  if (!ref.watch(forecastUseRemoteProvider)) return false;
  try {
    return (await ref.watch(accountProfileProvider.future)).isKnownNonPro;
  } catch (_) {
    return false;
  }
});

/// Mã BE trả kèm 403 khi gói của cửa hàng không có tính năng.
const featureNotAvailableCode = 'FEATURE_NOT_AVAILABLE';

/// Dự báo 7 ngày tới (từ hôm nay) của một SKU.
final skuForecastProvider = FutureProvider.autoDispose
    .family<List<DemandForecast>, int>((ref, skuId) async {
      final days = await ref.watch(aiRepositoryProvider).forecastForSku(skuId);
      return upcomingForecast(days, ref.watch(clockProvider)());
    });

/// M-51 Dự báo nhu cầu 7 ngày tới của một SKU (DESIGN.md mục 8b).
///
/// Vào từ M-31 thì đã có [skuId]; vào từ M-50 thì chưa, màn tự mở sheet
/// "Chọn SKU". Danh sách SKU và số "có thể bán" lấy từ tồn kho (M-40).
class SkuForecastScreen extends ConsumerStatefulWidget {
  const SkuForecastScreen({super.key, this.skuId});

  final int? skuId;

  @override
  ConsumerState<SkuForecastScreen> createState() => _SkuForecastScreenState();
}

class _SkuForecastScreenState extends ConsumerState<SkuForecastScreen> {
  late int? _skuId = widget.skuId;
  bool _autoPicked = false;

  @override
  void initState() {
    super.initState();
    if (_skuId == null) {
      // Chờ biết gói: gói không phải Pro thì không mở sheet chọn SKU.
      ref.listenManual(forecastLockedProvider, (_, next) {
        if (next case AsyncData(value: false) when !_autoPicked) {
          _autoPicked = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _pickSku();
          });
        }
      }, fireImmediately: true);
    }
  }

  Future<void> _pickSku() async {
    // Đã mở (tự động hoặc người dùng bấm): không tự mở thêm lần nữa.
    _autoPicked = true;
    final picked = await showSoBottomSheet<int>(
      context: context,
      builder: (_) => _SkuPickerSheet(selected: _skuId),
    );
    if (picked != null && mounted) setState(() => _skuId = picked);
  }

  @override
  Widget build(BuildContext context) {
    final skuId = _skuId;
    // Còn dữ liệu mẫu trên màn khi dự báo hoặc tồn kho chưa nối BE.
    final mock =
        !ref.watch(forecastUseRemoteProvider) ||
        !ref.watch(inventoryUseRemoteProvider);
    final stock = ref.watch(inventoryListProvider);
    final item = stock.value?.where((i) => i.skuId == skuId).firstOrNull;
    final locked = ref.watch(forecastLockedProvider).value;

    return SoScaffold(
      appBar: SoAppBar(
        title: context.l10n.aiForecastTitle,
        actions: [
          const Padding(
            padding: EdgeInsets.only(right: SoSpace.s12),
            child: Center(child: SoAiLabel()),
          ),
        ],
      ),
      slivers: [
        SliverPadding(
          padding: SoSpace.page,
          sliver: SliverList.list(
            children: [
              if (mock) ...[
                SoMockBanner(message: context.l10n.aiMockNote),
                const SizedBox(height: SoSpace.s16),
              ],
              if (locked ?? false)
                const _ProOnlyState()
              else ...[
                if (locked != null) ...[
                  ForecastQualityCard(
                    onRetrained: skuId == null
                        ? null
                        : () => ref.invalidate(skuForecastProvider(skuId)),
                  ),
                  const SizedBox(height: SoSpace.cardGap),
                ],
                _SkuCard(
                  skuId: skuId,
                  item: item,
                  loading: stock.isLoading && item == null,
                  onChange: _pickSku,
                ),
                // Chờ biết gói rồi mới gọi dự báo.
                if (skuId != null && locked != null)
                  _ForecastSection(
                    skuId: skuId,
                    // Tồn chưa tải xong hoặc SKU không có trong dữ liệu mẫu: "—".
                    available: item?.available,
                    onChangeSku: _pickSku,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Gói không phải Pro: không có nút (đổi SKU hay thử lại đều bị chặn như
/// nhau). [message] là message của BE khi biết qua 403.
class _ProOnlyState extends StatelessWidget {
  const _ProOnlyState({this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return SoEmptyState(
      key: const Key('forecast_pro_only'),
      icon: LucideIcons.lock,
      title: context.l10n.aiProOnlyTitle,
      message: message ?? context.l10n.aiProOnlyMessage,
    );
  }
}

/// Thẻ SKU đang xem: tên · phân loại, mã, mức tồn, nút "Đổi SKU".
class _SkuCard extends StatelessWidget {
  const _SkuCard({
    required this.skuId,
    required this.item,
    required this.loading,
    required this.onChange,
  });

  final int? skuId;
  final InventoryItem? item;
  final bool loading;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final item = this.item;
    final secondary = context.textTheme.bodyMedium?.copyWith(color: c.ink2);

    final Widget info;
    if (skuId == null) {
      info = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.aiNoSkuTitle, style: context.textTheme.titleMedium),
          const SizedBox(height: SoSpace.s4),
          Text(context.l10n.aiNoSkuMessage, style: secondary),
        ],
      );
    } else if (item != null) {
      info = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.productName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.titleMedium,
          ),
          if (item.variantName != null)
            Text(item.variantName!, style: secondary),
          const SizedBox(height: SoSpace.s8),
          Wrap(
            spacing: SoSpace.s8,
            runSpacing: SoSpace.s4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SoCodeTag(item.displayCode),
              StockLevelTag(level: item.level),
            ],
          ),
        ],
      );
    } else if (loading) {
      info = const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SoSkeleton(width: 180, height: 20),
          SizedBox(height: SoSpace.s8),
          SoSkeleton(width: 120, height: 24),
        ],
      );
    } else {
      info = Text(context.l10n.aiSkuNotFound, style: secondary);
    }

    return Container(
      key: const Key('forecast_sku_card'),
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: info),
          const SizedBox(width: SoSpace.s8),
          SoButton.ghost(
            key: const Key('forecast_change_sku'),
            label: skuId == null
                ? context.l10n.aiPickSku
                : context.l10n.aiChangeSku,
            size: SoButtonSize.small,
            onPressed: onChange,
          ),
        ],
      ),
    );
  }
}

/// Phần dưới thẻ SKU: thẻ kính số liệu + nhóm "Theo ngày", kèm các trạng
/// thái tải / rỗng / lỗi.
class _ForecastSection extends ConsumerWidget {
  const _ForecastSection({
    required this.skuId,
    required this.available,
    required this.onChangeSku,
  });

  final int skuId;
  final int? available;
  final VoidCallback onChangeSku;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(skuForecastProvider(skuId))) {
      AsyncData(:final value) when value.isEmpty => SoEmptyState(
        key: const Key('forecast_empty'),
        icon: LucideIcons.chartLine,
        title: context.l10n.aiNoForecastTitle,
        message: context.l10n.aiNoForecastMessage,
        actionLabel: context.l10n.aiChangeSku,
        onAction: onChangeSku,
      ),
      AsyncData(:final value) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: SoSpace.cardGap),
          _SummaryCard(days: value, available: available),
          if (forecastSource(value) case final source?)
            Padding(
              padding: const EdgeInsets.only(top: SoSpace.s8),
              child: Text(
                source.ml
                    ? context.l10n.fqSourceMl(switch (ref
                          .watch(forecastSummaryProvider)
                          .value) {
                        ForecastSummary(
                          :final modelVersionId,
                          :final versionNumber?,
                        )
                            when modelVersionId == source.versionId =>
                          versionNumber,
                        _ => '#${source.versionId}',
                      })
                    : context.l10n.fqSourceVelocity,
                key: const Key('forecast_source'),
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.soColors.ink2,
                ),
              ),
            ),
          GroupTitle(context.l10n.aiByDay),
          _DaysCard(days: value),
          const SizedBox(height: SoSpace.s12),
          Text(
            context.l10n.aiForecastDisclaimer,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.soColors.ink2,
            ),
          ),
        ],
      ),
      AsyncError(:final error)
          when error is ApiException && error.code == featureNotAvailableCode =>
        _ProOnlyState(message: error.message),
      AsyncError(:final error) => SoEmptyState.error(
        title: context.l10n.aiForecastLoadFailed,
        message: error is ApiException ? error.message : null,
        onAction: () => ref.invalidate(skuForecastProvider(skuId)),
      ),
      _ => const _ForecastSkeleton(),
    };
  }
}

/// Thẻ kính duy nhất của màn: dự kiến bán, nên nhập thêm, có thể bán.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.days, required this.available});

  final List<DemandForecast> days;
  final int? available;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final s = summarizeForecast(days);
    // Bản 3: dữ liệu luôn trên thẻ trắng đặc, kính chỉ cho khung.
    return Container(
      key: const Key('forecast_summary'),
      padding: SoSpace.card,
      decoration: SoShape.card(c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Metric(
                  key: const Key('forecast_predicted'),
                  label: context.l10n.aiExpectedSales(days.length),
                  value: s.predicted,
                ),
              ),
              const SizedBox(width: SoSpace.s16),
              Expanded(
                child: _Metric(
                  key: const Key('forecast_reorder'),
                  label: context.l10n.aiReorder,
                  value: s.reorder,
                  note: s.reorder == 0 ? context.l10n.aiNoReorder : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: SoSpace.s12),
          Divider(height: 1, color: c.fillStrong),
          const SizedBox(height: SoSpace.s12),
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.aiSellableNow,
                  style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
                ),
              ),
              Text(
                available == null
                    ? '—'
                    : context.l10n.unitsCount(Formatters.number(available)),
                key: const Key('forecast_available'),
                style: context.soText.money,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Nhãn footnote + số metricSm + đơn vị "cái" (+ ghi chú).
class _Metric extends StatelessWidget {
  const _Metric({
    super.key,
    required this.label,
    required this.value,
    this.note,
  });

  final String label;
  final int value;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final small = context.textTheme.bodySmall?.copyWith(color: c.ink2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: small),
        const SizedBox(height: SoSpace.s4),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: Formatters.number(value),
                style: context.soText.metricSm,
              ),
              TextSpan(
                text: context.l10n.unitsSuffix,
                style: context.textTheme.bodyMedium?.copyWith(color: c.ink2),
              ),
            ],
          ),
        ),
        if (note != null) Text(note!, style: small),
      ],
    );
  }
}

/// Nhóm "Theo ngày": mỗi ngày một hàng, thứ + ngày bên trái, số cái bên phải.
class _DaysCard extends StatelessWidget {
  const _DaysCard({required this.days});

  final List<DemandForecast> days;

  @override
  Widget build(BuildContext context) {
    return SoListGroup(
      children: [
        for (final d in days)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: SoSpace.s16,
              vertical: SoSpace.s12,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    Formatters.weekdayDate(d.forecastDate),
                    style: context.textTheme.bodyLarge,
                  ),
                ),
                Text(
                  context.l10n.unitsCount(
                    Formatters.number(d.predictedQuantity),
                  ),
                  style: context.soText.money,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Skeleton cùng hình thẻ số liệu + nhóm "Theo ngày".
class _ForecastSkeleton extends StatelessWidget {
  const _ForecastSkeleton();

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: SoSpace.cardGap),
        Container(
          padding: SoSpace.card,
          decoration: SoShape.card(c),
          child: const Row(
            children: [
              Expanded(child: SoSkeleton(height: 48)),
              SizedBox(width: SoSpace.s16),
              Expanded(child: SoSkeleton(height: 48)),
            ],
          ),
        ),
        const SizedBox(height: SoSpace.group + 26 + SoSpace.s8),
        const SoListGroup(children: [SoSkeletonList(count: 3)]),
      ],
    );
  }
}

/// Sheet "Chọn SKU": danh sách SKU (thẻ trắng trên kính dày), chạm để chọn.
class _SkuPickerSheet extends ConsumerWidget {
  const _SkuPickerSheet({required this.selected});

  final int? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SoBottomSheet(
      title: context.l10n.aiPickSku,
      child: switch (ref.watch(inventoryListProvider)) {
        AsyncData(:final value) when value.isEmpty => SoEmptyState(
          title: context.l10n.inventoryEmpty,
          message: context.l10n.aiNoSkuHint,
        ),
        AsyncData(:final value) => SoListGroup(
          children: [
            for (final item in value)
              _PickerRow(item: item, selected: item.skuId == selected),
          ],
        ),
        AsyncError() => SoEmptyState.error(
          title: context.l10n.aiSkuListFailed,
          onAction: () => reloadInventory(ref),
        ),
        _ => const SoListGroup(children: [SoSkeletonList(count: 3)]),
      },
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({required this.item, required this.selected});

  final InventoryItem item;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.soColors;
    final title = [item.productName, ?item.variantName].join(' · ');
    return Material(
      color: c.surface,
      child: InkWell(
        key: Key('pick_sku_${item.skuId}'),
        onTap: () => Navigator.pop(context, item.skuId),
        child: Semantics(
          selected: selected,
          child: Padding(
            padding: SoSpace.card,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.titleMedium,
                      ),
                      const SizedBox(height: SoSpace.s4),
                      Wrap(
                        spacing: SoSpace.s8,
                        runSpacing: SoSpace.s4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SoCodeTag(item.displayCode),
                          StockLevelTag(level: item.level),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: SoSpace.s12),
                if (selected)
                  Icon(
                    LucideIcons.check,
                    size: SoSize.iconSmall,
                    color: c.brand,
                    semanticLabel: context.l10n.aiViewing,
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        Formatters.number(item.available),
                        style: context.soText.money.copyWith(
                          color: item.level.numberColor(c),
                        ),
                      ),
                      Text(
                        context.l10n.sellable,
                        style: context.textTheme.bodySmall,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

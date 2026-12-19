import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/app/config/app_config.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/ai_insights/data/ai_repositories.dart';
import 'package:smartomni_mobile/features/ai_insights/domain/demand_forecast.dart';
import 'package:smartomni_mobile/features/ai_insights/presentation/ai_screens.dart';
import 'package:smartomni_mobile/features/inventory/domain/inventory_item.dart';
import 'package:smartomni_mobile/features/inventory/presentation/inventory_providers.dart';
import 'package:smartomni_mobile/l10n/l10n.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

/// `ForecastSummaryResponse` như BE trả.
Map<String, Object?> _summaryJson({
  bool stale = false,
  String attempt = 'ACTIVE',
  String? reason,
}) => {
  'hasActiveModel': true,
  'stale': stale,
  'staleThresholdDays': 14,
  'modelVersionId': 5,
  'versionNumber': 'v5',
  'algorithm': 'LightGBM',
  'status': 'ACTIVE',
  'trainedAt': '2026-12-17T02:00:00Z',
  'rmse': 1.84,
  'mae': 1.2,
  'wape': 18.6,
  'accuracyPct': 81.4,
  'baselineRmse': 2.37,
  'baselineMae': 1.6,
  'baselineWape': 25.2,
  'rmseImprovementPct': 22.4,
  'trainingRows': 5320,
  'skuCount': 38,
  'historyDays': 140,
  'featureImportance': [
    {'feature': 'lag_7', 'importance': 0.31},
  ],
  'backtestSeries': [
    {'date': '2026-12-02', 'actual': 10, 'predicted': 11, 'baseline': 12},
    {'date': '2026-12-01', 'actual': 8, 'predicted': 9, 'baseline': 12},
  ],
  'latestAttempt': {
    'versionNumber': 'v6',
    'status': attempt,
    'rollbackReason': reason,
  },
};

class _FakeAi implements AiRepository {
  _FakeAi({this.summary = const ForecastSummary(), this.run});

  ForecastSummary summary;
  final Future<ForecastRunResult> Function()? run;
  int runs = 0;

  @override
  Future<List<DemandForecast>> forecastForSku(int skuId) async => [
    DemandForecast(
      forecastDate: DateTime(2026, 12, 20),
      predictedQuantity: 3,
      modelVersionId: 5,
      sourceKnown: true,
    ),
  ];

  @override
  Future<ForecastSummary> forecastSummary() async => summary;

  @override
  Future<ForecastRunResult> runForecast() {
    runs++;
    return run!();
  }
}

Future<void> _pump(WidgetTester tester, _FakeAi ai) async {
  tester.view.physicalSize = const Size(428, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(testConfig),
        inventoryListProvider.overrideWith(
          (ref) async => const [
            InventoryItem(
              skuId: 71,
              skuCode: 'AT-001-M',
              productName: 'Áo thun',
              quantityOnHand: 12,
            ),
          ],
        ),
        aiRepositoryProvider.overrideWithValue(ai),
        skuForecastProvider.overrideWith(
          (ref, id) => ref.watch(aiRepositoryProvider).forecastForSku(id),
        ),
      ],
      child: MaterialApp(
        theme: SoTheme.light(),
        locale: const Locale('vi'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const SkuForecastScreen(skuId: 71),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String key) => [
  for (final t in tester.widgetList<Text>(
    find.descendant(
      of: find.byKey(Key(key)),
      matching: find.byType(Text),
      matchRoot: true,
    ),
  ))
    t.data ?? t.textSpan?.toPlainText() ?? '',
].join(' ');

void main() {
  setUp(() => MockDelay.enabled = false);

  group('parse', () {
    test('đủ trường; backtest sắp theo ngày', () {
      final s = ForecastSummary.fromJson(_summaryJson());
      expect(s.hasActiveModel, isTrue);
      expect(s.accuracyPct, 81.4);
      expect(s.baselineWape, 25.2);
      expect(s.skuCount, 38);
      expect(s.featureImportance.single, ('lag_7', 0.31));
      expect(s.backtest.first.date, DateTime(2026, 12, 1));
      expect(s.lastAttemptRolledBack, isFalse);
    });

    test('rỗng: không lỗi, chưa có mô hình', () {
      final s = ForecastSummary.fromJson(const {});
      expect(s.hasActiveModel, isFalse);
      expect(s.stale, isFalse);
      expect(s.accuracyPct, isNull);
      expect(s.backtest, isEmpty);
      expect(s.latestAttempt, isNull);
      expect(s.lastAttemptRolledBack, isFalse);
    });

    test('lần chạy gần nhất ROLLED_BACK', () {
      final s = ForecastSummary.fromJson(
        _summaryJson(attempt: 'ROLLED_BACK', reason: 'WORSE_THAN_ACTIVE'),
      );
      expect(s.lastAttemptRolledBack, isTrue);
      expect(s.latestAttempt!.rollbackReason, 'WORSE_THAN_ACTIVE');
    });

    test('nguồn dự báo theo modelVersionId', () {
      final ml = DemandForecast.tryFromJson({
        'forecastDate': '2026-12-20',
        'predictedQuantity': 1,
        'modelVersionId': 5,
      })!;
      final velocity = DemandForecast.tryFromJson({
        'forecastDate': '2026-12-20',
        'predictedQuantity': 1,
        'modelVersionId': null,
      })!;
      final unknown = DemandForecast.tryFromJson({
        'forecastDate': '2026-12-20',
        'predictedQuantity': 1,
      })!;
      expect(forecastSource([ml]), (ml: true, versionId: 5));
      expect(forecastSource([velocity]), (ml: false, versionId: null));
      expect(forecastSource([unknown]), isNull);
    });
  });

  group('Remote run', () {
    test('activated=false là rollback, đọc rollbackReason', () async {
      final backend = FakeBackend(
        (o) async => (
          200,
          {
            'success': true,
            'message':
                'Mo hinh moi da bi rollback de giu nguyen mo hinh tot hon.',
            'data': {'activated': false, 'rollbackReason': 'WORSE_THAN_ACTIVE'},
          },
        ),
      );
      final r = await AiRemoteRepository(fakeDio(backend)).runForecast();
      expect(r.activated, isFalse);
      expect(r.rollbackReason, 'WORSE_THAN_ACTIVE');
      expect(backend.calls(ApiPaths.forecastRun), 1);
    });

    test('504 → ForecastStillTraining; timeout 70 giây', () async {
      late RequestOptions sent;
      final backend = FakeBackend((o) async {
        sent = o;
        return (504, apiError('Gateway Timeout'));
      });
      await expectLater(
        AiRemoteRepository(fakeDio(backend)).runForecast(),
        throwsA(isA<ForecastStillTraining>()),
      );
      expect(sent.receiveTimeout, const Duration(seconds: 70));
    });
  });

  testWidgets('thẻ: số liệu, tag Cũ, dòng rollback, biểu đồ, nguồn ML', (
    tester,
  ) async {
    await _pump(
      tester,
      _FakeAi(
        summary: ForecastSummary.fromJson(
          _summaryJson(
            stale: true,
            attempt: 'ROLLED_BACK',
            reason: 'WORSE_THAN_BASELINE',
          ),
        ),
      ),
    );
    expect(find.text('Chất lượng mô hình dự báo'), findsOneWidget);
    // (25,2 − 18,6) / 25,2 × 100 = 26,19… → 26,2%. Không còn ô "Độ chính xác".
    expect(_text(tester, 'fq_reduction'), contains('Giảm sai số so với cơ sở'));
    expect(_text(tester, 'fq_reduction'), contains('26,2%'));
    expect(find.byKey(const Key('fq_accuracy')), findsNothing);
    expect(find.byKey(const Key('fq_sparse_note')), findsNothing);
    expect(_text(tester, 'fq_wape'), contains('18,6%'));
    expect(_text(tester, 'fq_wape'), contains('Cơ sở 25,2%'));
    expect(_text(tester, 'fq_rmse'), contains('+22,4%'));
    expect(_text(tester, 'fq_info'), contains('38 SKU'));
    expect(_text(tester, 'fq_info'), contains('140 ngày lịch sử'));
    expect(find.byKey(const Key('fq_stale')), findsOneWidget);
    expect(
      find.text('Lần huấn luyện gần nhất bị rollback: kém hơn mô hình cơ sở'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('fq_chart')), findsOneWidget);
    expect(find.text('Nguồn: mô hình ML v5'), findsOneWidget);
  });

  group('wapeReductionPct', () {
    ForecastSummary s({double? wape, double? baseline}) =>
        ForecastSummary(wape: wape, baselineWape: baseline);

    test('(baselineWape − wape) / baselineWape × 100, làm tròn 1 số lẻ', () {
      expect(s(wape: 18.6, baseline: 25.2).wapeReductionPct, 26.2);
      expect(s(wape: 120, baseline: 160).wapeReductionPct, 25.0);
      expect(s(wape: 1, baseline: 3).wapeReductionPct, 66.7);
    });

    test('kém hơn cơ sở thì âm', () {
      expect(s(wape: 30, baseline: 25).wapeReductionPct, -20.0);
    });

    test('baselineWape = 0 hoặc thiếu số liệu thì null', () {
      expect(s(wape: 10, baseline: 0).wapeReductionPct, isNull);
      expect(s(wape: 0, baseline: 0).wapeReductionPct, isNull);
      expect(s(wape: 10).wapeReductionPct, isNull);
      expect(s(baseline: 25).wapeReductionPct, isNull);
    });
  });

  testWidgets('baselineWape = 0: ô giảm sai số hiện —', (tester) async {
    await _pump(
      tester,
      _FakeAi(
        summary: ForecastSummary.fromJson({
          ..._summaryJson(),
          'baselineWape': 0,
        }),
      ),
    );
    expect(_text(tester, 'fq_reduction'), contains('—'));
  });

  testWidgets('WAPE > 100: hiện chú thích dữ liệu thưa', (tester) async {
    await _pump(
      tester,
      _FakeAi(
        summary: ForecastSummary.fromJson({
          ..._summaryJson(),
          'wape': 135.4,
          'baselineWape': 180.2,
        }),
      ),
    );
    expect(
      find.text(
        'Dữ liệu bán còn thưa nên sai số tính theo % cao; mô hình vẫn được '
        'so với mô hình cơ sở trước khi bật.',
      ),
      findsOneWidget,
    );
    expect(_text(tester, 'fq_reduction'), contains('24,9%'));
  });

  testWidgets('WAPE đúng 100: không có chú thích', (tester) async {
    await _pump(
      tester,
      _FakeAi(
        summary: ForecastSummary.fromJson({..._summaryJson(), 'wape': 100}),
      ),
    );
    expect(find.byKey(const Key('fq_sparse_note')), findsNothing);
  });

  testWidgets('chưa có mô hình', (tester) async {
    await _pump(tester, _FakeAi());
    expect(
      find.text('Chưa có mô hình, đang dùng dự báo theo tốc độ bán'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('fq_stale')), findsNothing);
    expect(find.byKey(const Key('fq_chart')), findsNothing);
  });

  testWidgets('Huấn luyện lại: xác nhận rồi hiện chữ của app (đã bật)', (
    tester,
  ) async {
    final ai = _FakeAi(
      run: () async => const ForecastRunResult(activated: true),
    );
    await _pump(tester, ai);
    await tapVisible(tester, find.byKey(const Key('fq_retrain')));
    expect(find.text('Huấn luyện lại mô hình?'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('fq_retrain_confirm')));
    expect(ai.runs, 1);
    expect(
      find.text('Đã huấn luyện và bật mô hình dự báo mới.'),
      findsOneWidget,
    );
  });

  for (final (reason, text) in [
    (
      'WORSE_THAN_BASELINE',
      'Mô hình mới chưa tốt hơn nên vẫn giữ mô hình cũ. '
          'Lý do: kém hơn mô hình cơ sở.',
    ),
    (null, 'Mô hình mới chưa tốt hơn nên vẫn giữ mô hình cũ.'),
  ]) {
    testWidgets('Huấn luyện lại bị rollback, lý do $reason', (tester) async {
      final ai = _FakeAi(
        run: () async =>
            ForecastRunResult(activated: false, rollbackReason: reason),
      );
      await _pump(tester, ai);
      await tapVisible(tester, find.byKey(const Key('fq_retrain')));
      await tapVisible(tester, find.byKey(const Key('fq_retrain_confirm')));
      expect(find.text(text), findsOneWidget);
    });
  }

  testWidgets('Huấn luyện lại: hủy thì không gọi; 504 báo đang huấn luyện', (
    tester,
  ) async {
    final ai = _FakeAi(run: () async => throw const ForecastStillTraining());
    await _pump(tester, ai);
    await tapVisible(tester, find.byKey(const Key('fq_retrain')));
    await tapVisible(tester, find.text('Hủy'));
    expect(ai.runs, 0);
    await tapVisible(tester, find.byKey(const Key('fq_retrain')));
    await tapVisible(tester, find.byKey(const Key('fq_retrain_confirm')));
    expect(
      find.text('Máy chủ vẫn đang huấn luyện, xem lại sau ít phút'),
      findsOneWidget,
    );
  });
}

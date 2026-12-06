import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/utils/pdf_tools.dart';
import 'package:smartomni_mobile/core/utils/clock.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/order_hub/data/order_hub_repositories.dart';
import 'package:smartomni_mobile/features/order_hub/presentation/order_hub_providers.dart';
import 'package:smartomni_mobile/features/order_hub/presentation/shipping_label_screen.dart';

import '../helpers/test_app.dart';

/// PNG 1×1 làm ảnh trang tem (trong test không có plugin `printing`).
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _FakePdfTools implements PdfTools {
  _FakePdfTools({this.failPrint = false});

  final bool failPrint;
  final shared = <String>[];
  final printed = <String>[];

  @override
  Future<List<PdfPageImage>> rasterize(Uint8List pdf, {double dpi = 250}) =>
      Future.value([PdfPageImage(_png, 200, 300)]);

  @override
  Future<void> share(Uint8List pdf, String filename) async =>
      shared.add(filename);

  @override
  Future<void> printPdf(Uint8List pdf, String jobName) async {
    if (failPrint) throw Exception('không có dịch vụ in');
    printed.add(jobName);
  }
}

/// Đơn Shopee mẫu "Đã chuẩn bị" (có vận đơn).
const _sn = '2612050004SPE';

final _now = DateTime(2026, 12, 6, 14);

/// Tem lấy từ [load]; mặc định trả vài byte giả.
class _FakeHub extends OrderHubMockRepository {
  _FakeHub([this.load]) : super(clock: () => _now);

  final Future<Uint8List> Function()? load;
  var calls = 0;

  @override
  Future<Uint8List> shippingDocument(String orderSn) {
    calls++;
    return load?.call() ?? Future.value(Uint8List.fromList([1, 2, 3]));
  }
}

/// M-20 → chi tiết đơn Shopee → In vận đơn (M-22).
Future<_FakePdfTools> _openLabel(
  WidgetTester tester, {
  _FakeHub? hub,
  _FakePdfTools? tools,
}) async {
  final pdf = tools ?? _FakePdfTools();
  await loginAs(
    tester,
    'staff@demo.vn',
    tallView: true,
    overrides: [
      clockProvider.overrideWithValue(() => _now),
      orderHubRepositoryProvider.overrideWithValue(hub ?? _FakeHub()),
      pdfToolsProvider.overrideWithValue(pdf),
    ],
  );
  await tester.tap(find.byKey(const Key('nav_orders')));
  await tester.pumpAndSettle();
  await tapVisible(tester, find.byKey(const Key('hub_order_$_sn')));
  await revealCentered(tester, find.byKey(const Key('hub_print')));
  await tester.tap(find.byKey(const Key('hub_print')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return pdf;
}

VoidCallback? _onPressed(WidgetTester tester, String key) =>
    tester.widget<SoButton>(find.byKey(Key(key))).onPressed;

void main() {
  setUp(() => MockDelay.enabled = false);

  testWidgets('mock trả file PDF tem mẫu', (tester) async {
    final pdf = await tester.runAsync(
      () => OrderHubMockRepository().shippingDocument(_sn),
    );
    expect(ascii.decode(pdf!.sublist(0, 4)), '%PDF');
  });

  testWidgets('chi tiết đơn Shopee -> M-22: xem trước, chia sẻ, in', (
    tester,
  ) async {
    final tools = await _openLabel(tester);
    await tester.pumpAndSettle();
    expect(find.byType(ShippingLabelScreen), findsOneWidget);
    expect(find.text('In vận đơn'), findsOneWidget);
    expect(find.text(_sn), findsOneWidget);
    expect(find.byType(SoMockBanner), findsOneWidget);
    expect(find.byKey(const Key('label_preview')), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    // Không chọn khổ giấy: chỉ có hai nút.
    expect(find.byType(SoButton), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('label_share')));
    await tester.pumpAndSettle();
    expect(tools.shared, ['van-don-$_sn.pdf']);

    await tester.tap(find.byKey(const Key('label_print')));
    await tester.pumpAndSettle();
    expect(tools.printed, ['Vận đơn $_sn']);
  });

  testWidgets('M-22 đang tải: skeleton, hai nút khóa', (tester) async {
    final pending = Completer<Uint8List>();
    await _openLabel(tester, hub: _FakeHub(() => pending.future));

    expect(find.byType(SoSkeleton), findsOneWidget);
    expect(_onPressed(tester, 'label_share'), isNull);
    expect(_onPressed(tester, 'label_print'), isNull);

    pending.complete(Uint8List(1));
    await tester.pumpAndSettle();
    expect(find.byType(SoSkeleton), findsNothing);
    expect(_onPressed(tester, 'label_print'), isNotNull);
  });

  testWidgets('M-22 lỗi mạng: Thử lại tải lại tem', (tester) async {
    late final _FakeHub hub;
    hub = _FakeHub(
      () => hub.calls == 1
          ? Future.error(Exception('mất mạng'))
          : Future.value(Uint8List(1)),
    );
    await _openLabel(tester, hub: hub);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('label_error')), findsOneWidget);

    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(hub.calls, 2);
    expect(find.byKey(const Key('label_error')), findsNothing);
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('M-22 in lỗi: báo toast, nút bấm lại được', (tester) async {
    await _openLabel(tester, tools: _FakePdfTools(failPrint: true));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('label_print')));
    await tester.pumpAndSettle();
    expect(find.text('Không mở được hộp thoại in. Thử lại.'), findsOneWidget);
    expect(_onPressed(tester, 'label_print'), isNotNull);
  });

  testWidgets('M-22 vừa bề rộng 360dp', (tester) async {
    await _openLabel(tester);
    tester.view.physicalSize = const Size(360, 740);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

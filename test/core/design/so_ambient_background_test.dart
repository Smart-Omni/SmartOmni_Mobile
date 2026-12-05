import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';

void main() {
  testWidgets('SoAmbientBackground có lớp màu ground đặc dưới vệt sáng', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SoTheme.light(),
        home: const SoAmbientBackground(
          child: Scaffold(backgroundColor: Colors.transparent),
        ),
      ),
    );

    final ground = tester.widget<ColoredBox>(
      find.byKey(SoAmbientBackground.groundKey),
    );
    expect(ground.color, SoColors.light.ground);
    expect(ground.color.a, 1.0, reason: 'nền phải đặc, không trong suốt');

    // Vệt sáng nằm trên lớp ground và chỉ có gradient (không có color bị
    // bỏ qua).
    final glow = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byKey(SoAmbientBackground.groundKey),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final deco = glow.decoration as BoxDecoration;
    expect(deco.gradient, isNotNull);
    expect(deco.color, isNull);
  });
}

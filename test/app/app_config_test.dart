import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/app/config/app_config.dart';

void main() {
  test('prod: gọi BE thật ở smartomni.ap.vn, không giả lập thanh toán', () {
    final c = AppConfig.forFlavor(Flavor.prod);
    expect(c.apiBaseUrl, 'https://smartomni.ap.vn');
    expect(c.useMock, isFalse);
    expect(c.isProd, isTrue);
    expect(c.allowsPaymentSimulation, isFalse);
  });

  test('chỉ bản dev có giả lập thanh toán', () {
    expect(AppConfig.forFlavor(Flavor.dev).allowsPaymentSimulation, isTrue);
    expect(
      AppConfig.forFlavor(Flavor.staging).allowsPaymentSimulation,
      isFalse,
    );
  });
}

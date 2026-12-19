import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/features/customer_shop/domain/shop_link.dart';

String? _parse(String raw) => parseShopLink(raw, baseDomain: 'smartomni.ap.vn');

void main() {
  group('parseShopLink', () {
    test('thẻ QR gói hàng: /auth/register/customer', () {
      expect(
        _parse('https://taobao123.smartomni.ap.vn/auth/register/customer'),
        'taobao123',
      );
    });

    test('QR trang cửa hàng: đường dẫn bất kỳ, kể cả không có đường dẫn', () {
      expect(_parse('https://shop-demo.smartomni.ap.vn/'), 'shop-demo');
      expect(_parse('https://shop-demo.smartomni.ap.vn'), 'shop-demo');
      expect(
        _parse('https://taobao123.smartomni.ap.vn/products/12?ref=qr'),
        'taobao123',
      );
      expect(_parse('  http://taobao123.smartomni.ap.vn/  '), 'taobao123');
    });

    test('host viết hoa vẫn nhận, trả chữ thường', () {
      expect(_parse('https://TaoBao123.SmartOmni.ap.vn/x'), 'taobao123');
    });

    test('sai scheme', () {
      expect(_parse('smartomni://oauth/shopee'), isNull);
      expect(_parse('ftp://taobao123.smartomni.ap.vn/'), isNull);
      expect(_parse('taobao123.smartomni.ap.vn'), isNull);
    });

    test('sai domain', () {
      expect(_parse('https://taobao123.example.com/'), isNull);
      expect(_parse('https://taobao123.smartomni.ap.vn.evil.com/'), isNull);
      expect(_parse('https://taobao123smartomni.ap.vn/'), isNull);
      expect(_parse('https://smartomni.ap.vn/auth/register/customer'), isNull);
    });

    test('subdomain sai dạng hoặc của hệ thống', () {
      expect(_parse('https://ab.smartomni.ap.vn/'), isNull);
      expect(_parse('https://${'a' * 31}.smartomni.ap.vn/'), isNull);
      expect(_parse('https://a.b.smartomni.ap.vn/'), isNull);
      expect(_parse('https://shop_demo.smartomni.ap.vn/'), isNull);
      for (final s in reservedSubdomains) {
        expect(_parse('https://$s.smartomni.ap.vn/'), isNull, reason: s);
      }
    });

    test('chuỗi rác', () {
      expect(_parse(''), isNull);
      expect(_parse('xin chào'), isNull);
      expect(_parse('::::'), isNull);
      expect(_parse('WIFI:S:Cafe;T:WPA;P:123;;'), isNull);
    });
  });

  group('shopLinkDomainFor', () {
    test('host của apiBaseUrl', () {
      expect(shopLinkDomainFor('https://smartomni.ap.vn'), 'smartomni.ap.vn');
    });

    test('IP / localhost: dùng domain mặc định', () {
      expect(shopLinkDomainFor('http://10.0.2.2:8080'), defaultShopLinkDomain);
      expect(shopLinkDomainFor('http://localhost:8080'), defaultShopLinkDomain);
    });
  });
}

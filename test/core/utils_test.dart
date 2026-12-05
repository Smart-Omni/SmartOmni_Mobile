import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/utils/formatters.dart';
import 'package:smartomni_mobile/core/utils/input_formatters.dart';
import 'package:smartomni_mobile/core/utils/validators.dart';

void main() {
  group('Validators', () {
    test('email', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('abc'), isNotNull);
      expect(Validators.email('a@b.vn'), isNull);
    });

    test(
      'mã cửa hàng = subdomain: ^[a-z0-9-]{3,30}\$ sau khi đổi chữ thường',
      () {
        expect(Validators.subdomain('Shop-Demo'), isNull);
        expect(Validators.subdomain('abc'), isNull);
        expect(Validators.subdomain('ab'), isNotNull);
        expect(Validators.subdomain('a' * 31), isNotNull);
        expect(Validators.subdomain('shop demo'), isNotNull);
        expect(Validators.subdomain('shop_demo'), isNotNull);
        expect(Validators.subdomain(''), 'Mã cửa hàng không được để trống');
      },
    );

    test('mật khẩu mới 6–100 ký tự (khớp backend)', () {
      expect(Validators.newPassword('12345'), isNotNull);
      expect(Validators.newPassword('123456'), isNull);
      expect(Validators.newPassword('a' * 100), isNull);
      expect(Validators.newPassword('a' * 101), isNotNull);
    });

    test('số điện thoại: 10 số, bắt đầu bằng 0', () {
      expect(Validators.phone(''), isNotNull);
      expect(Validators.phone('901234567'), isNotNull);
      expect(Validators.phone('1901234567'), isNotNull);
      expect(Validators.phone('0901234567'), isNull);
    });

    test('số lượng tồn không âm', () {
      expect(Validators.nonNegativeInt('-1'), isNotNull);
      expect(Validators.nonNegativeInt('abc'), isNotNull);
      expect(Validators.nonNegativeInt('0'), isNull);
      expect(Validators.nonNegativeInt('15'), isNull);
    });
  });

  group('Formatters', () {
    test('định dạng tiền VND', () {
      expect(Formatters.vnd(1250000), '1.250.000 ₫');
      expect(Formatters.vnd(null), '—');
    });

    test('tiền làm tròn về đồng, không có phần thập phân', () {
      // Giá trị TB đơn M-10 (BE trả số thực).
      expect(Formatters.vnd(317857.6), '317.858 ₫');
      expect(Formatters.vnd(317857.4), '317.857 ₫');
      expect(Formatters.vnd(0.4), '0 ₫');
      expect(Formatters.compactVnd(317857.6), '317.858 ₫');
      expect(Formatters.compactVnd(999999.6), '1 tr');
      expect(Formatters.compactVnd(3870000.75), '3,87 tr');
      expect(Formatters.compactVnd(null), '—');
    });

    test('định dạng ngày', () {
      expect(Formatters.date(DateTime(2026, 10, 4)), '04/10/2026');
      expect(
        Formatters.dateTime(DateTime(2026, 10, 4, 9, 5)),
        '04/10/2026 09:05',
      );
    });
  });

  group('Ô giá VND (M-32)', () {
    String type(String text) => const VndInputFormatter()
        .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text))
        .text;

    test('tự thêm dấu chấm nghìn, bỏ ký tự không phải số', () {
      expect(type('159000'), '159.000');
      expect(type('1.590.0000'), '15.900.000');
      expect(type('00012'), '12');
      expect(type('abc'), '');
    });

    test('quá 12 chữ số thì giữ giá trị cũ', () {
      const old = TextEditingValue(text: '999.999.999.999');
      final next = const VndInputFormatter().formatEditUpdate(
        old,
        const TextEditingValue(text: '9999999999990'),
      );
      expect(next, old);
    });

    test('parse + positiveVnd', () {
      expect(VndInputFormatter.parse('159.000'), 159000);
      expect(Validators.positiveVnd(''), isNotNull);
      expect(Validators.positiveVnd('0'), isNotNull);
      expect(Validators.positiveVnd('159.000'), isNull);
    });
  });

  group('Ô mã đơn C-30 (orderCodeFormatters)', () {
    String typed(List<TextInputFormatter> formatters, String text) {
      var value = TextEditingValue(text: text);
      for (final f in formatters) {
        value = f.formatEditUpdate(TextEditingValue.empty, value);
      }
      return value.text;
    }

    test('giữ "-" và "_", viết hoa', () {
      expect(typed(orderCodeFormatters, 'manual-claim-01'), 'MANUAL-CLAIM-01');
      expect(typed(orderCodeFormatters, 'ab_12-c'), 'AB_12-C');
      expect(
        typed(orderCodeFormatters, '5760028171077135663'),
        '5760028171077135663',
      );
    });

    test('ký tự lạ (dấu cách, @, dấu tiếng Việt) vẫn bị lọc', () {
      expect(typed(orderCodeFormatters, 'manual claim@01'), 'MANUALCLAIM01');
      expect(typed(orderCodeFormatters, ' đơn#1 '), 'N1');
    });

    test('mã cửa hàng vẫn không nhận "-"', () {
      expect(typed(shopCodeFormatters, 'Shop-Demo'), 'shop-demo');
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/auth/data/auth_mock_repository.dart';
import 'package:smartomni_mobile/features/loyalty/data/loyalty_mock_repository.dart';
import 'package:smartomni_mobile/features/loyalty/data/loyalty_remote_repository.dart';
import 'package:smartomni_mobile/features/loyalty/domain/loyalty_repository.dart';

import '../helpers/fake_backend.dart';

Map<String, Object?> _notVerified() => {
  'success': false,
  'message': 'Email not verified',
  'errorCode': 'EMAIL_NOT_VERIFIED',
};

void main() {
  setUp(() => MockDelay.enabled = false);

  group('LoyaltyJson.summary: trường định danh (BE V39)', () {
    test('đọc emailVerified, memberCode, contactConsent', () {
      final s = LoyaltyJson.summary({
        'totalPoints': 10,
        'emailVerified': true,
        'memberCode': ' SO-000123 ',
        'contactConsent': true,
      });
      expect(s.emailVerified, isTrue);
      expect(s.memberCode, 'SO-000123');
      expect(s.contactConsent, isTrue);
    });

    test('BE cũ thiếu trường: chưa xác minh, không mã, không đồng ý', () {
      final s = LoyaltyJson.summary({'totalPoints': 10});
      expect(s.emailVerified, isFalse);
      expect(s.memberCode, isNull);
      expect(s.contactConsent, isFalse);
    });

    test('giá trị sai kiểu coi như thiếu', () {
      final s = LoyaltyJson.summary({
        'emailVerified': 'yes',
        'memberCode': '',
        'contactConsent': 1,
      });
      expect(s.emailVerified, isFalse);
      expect(s.memberCode, isNull);
      expect(s.contactConsent, isFalse);
    });
  });

  group('Mock', () {
    test('chưa xác minh: claim và nhận voucher bị chặn', () async {
      final repo = LoyaltyMockRepository(emailVerified: false);
      expect((await repo.getSummary(1)).emailVerified, isFalse);
      await expectLater(
        repo.claimOrder(tenantId: 1, platform: Platform.shopee, orderCode: 'X'),
        throwsA(isA<EmailNotVerifiedFailure>()),
      );
      await expectLater(
        repo.requestReward(tenantId: 1, campaignId: 101),
        throwsA(isA<EmailNotVerifiedFailure>()),
      );
    });

    test('mã sai báo lỗi, mã đúng thì đã xác minh', () async {
      final repo = LoyaltyMockRepository(emailVerified: false);
      await repo.sendEmailCode();
      await expectLater(
        repo.confirmEmail('000000'),
        throwsA(isA<ApiException>()),
      );
      expect((await repo.getSummary(1)).emailVerified, isFalse);

      await repo.confirmEmail(MockAccounts.otp);
      expect((await repo.getSummary(1)).emailVerified, isTrue);
    });

    test('chưa gửi mã thì nhập đúng mã vẫn báo lỗi', () async {
      final repo = LoyaltyMockRepository(emailVerified: false);
      await expectLater(
        repo.confirmEmail(MockAccounts.otp),
        throwsA(isA<ApiException>()),
      );
    });

    test('đồng ý xem liên hệ lưu theo cửa hàng', () async {
      final repo = LoyaltyMockRepository();
      await repo.setContactConsent(tenantId: 1, granted: true);
      expect((await repo.getSummary(1)).contactConsent, isTrue);
      expect((await repo.getSummary(2)).contactConsent, isFalse);
    });
  });

  group('Remote', () {
    test('claim gặp EMAIL_NOT_VERIFIED -> EmailNotVerifiedFailure', () async {
      final repo = LoyaltyRemoteRepository(
        fakeDio(FakeBackend((o) async => (403, _notVerified()))),
      );
      await expectLater(
        repo.claimOrder(
          tenantId: 1,
          platform: Platform.shopee,
          orderCode: '123',
        ),
        throwsA(isA<EmailNotVerifiedFailure>()),
      );
      await expectLater(
        repo.requestReward(tenantId: 1, campaignId: 1),
        throwsA(isA<EmailNotVerifiedFailure>()),
      );
    });

    test('gửi mã, xác nhận mã và đồng ý gọi đúng endpoint', () async {
      final backend = FakeBackend((o) async => (200, ok({'id': 1})));
      final repo = LoyaltyRemoteRepository(fakeDio(backend));

      await repo.sendEmailCode();
      await repo.confirmEmail(' 123456 ');
      await repo.setContactConsent(tenantId: 1, granted: true);

      final [send, confirm, consent] = backend.requests;
      expect((send.method, send.path), ('POST', ApiPaths.emailVerification));
      expect(
        (confirm.method, confirm.path),
        ('POST', ApiPaths.emailVerificationConfirm),
      );
      expect(confirm.data, {'code': '123456'});
      expect((consent.method, consent.path), ('PUT', ApiPaths.loyaltyConsent));
      expect(consent.data, {'granted': true});
    });

    test('mã sai: ném ApiException mang câu của BE', () async {
      final repo = LoyaltyRemoteRepository(
        fakeDio(
          FakeBackend((o) async => (400, apiError('Mã xác minh đã hết hạn'))),
        ),
      );
      await expectLater(
        repo.confirmEmail('111111'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Mã xác minh đã hết hạn',
          ),
        ),
      );
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/design/design.dart';
import 'package:smartomni_mobile/core/models/platform.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/mock_delay.dart';
import 'package:smartomni_mobile/features/auth/data/auth_mock_repository.dart';
import 'package:smartomni_mobile/features/loyalty/data/loyalty_mock_repository.dart';
import 'package:smartomni_mobile/features/loyalty/data/loyalty_remote_repository.dart';
import 'package:smartomni_mobile/features/loyalty/domain/loyalty_repository.dart';
import 'package:smartomni_mobile/features/loyalty/presentation/claim_order_screen.dart';
import 'package:smartomni_mobile/features/loyalty/presentation/claim_result_screen.dart';
import 'package:smartomni_mobile/features/loyalty/presentation/email_verify_sheet.dart';
import 'package:smartomni_mobile/features/loyalty/presentation/loyalty_providers.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

Future<void> _login(WidgetTester tester, {required bool verified}) => loginAs(
  tester,
  'customer@demo.vn',
  tallView: true,
  overrides: [
    loyaltyRepositoryProvider.overrideWithValue(
      LoyaltyMockRepository(emailVerified: verified),
    ),
  ],
);

Future<void> _openLoyalty(WidgetTester tester) async {
  await tester.tap(find.text('Điểm & hạng'));
  await tester.pumpAndSettle();
}

Future<void> _typeCode(WidgetTester tester, String code) async {
  await tester.enterText(
    find.descendant(
      of: find.byKey(const Key('email_verify_code')),
      matching: find.byType(EditableText),
    ),
    code,
  );
  await tester.pump();
}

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

  group('UI khách', () {
    testWidgets('C-20 đã xác minh: không có thẻ cảnh báo', (tester) async {
      await _login(tester, verified: true);
      await _openLoyalty(tester);
      expect(find.byKey(const Key('email_verify_card')), findsNothing);
    });

    testWidgets('C-20 chưa xác minh: thẻ cảnh báo -> gửi mã -> sai mã báo '
        'lỗi -> đúng mã thì đóng sheet, thẻ biến mất', (tester) async {
      await _login(tester, verified: false);
      await _openLoyalty(tester);
      expect(find.byKey(const Key('email_verify_card')), findsOneWidget);
      expect(
        find.text('Xác minh email để tích điểm và đổi voucher'),
        findsOneWidget,
      );

      await tester.tap(find.text('Xác minh ngay'));
      await tester.pumpAndSettle();
      expect(find.byType(EmailVerifySheet), findsOneWidget);
      expect(
        find.textContaining('customer@demo.vn', findRichText: true),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('email_verify_send')));
      await tester.pumpAndSettle();
      // Gửi lại mã bị khóa 60 giây.
      final resend = tester.widget<SoButton>(
        find.byKey(const Key('email_verify_resend')),
      );
      expect(resend.onPressed, isNull);
      expect(resend.label, 'Gửi lại sau 01:00');

      await _typeCode(tester, '000000');
      await tester.tap(find.byKey(const Key('email_verify_confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('email_verify_error')), findsOneWidget);
      expect(
        find.text('Mã xác minh không đúng hoặc đã hết hạn.'),
        findsOneWidget,
      );

      await _typeCode(tester, MockAccounts.otp);
      await tester.tap(find.byKey(const Key('email_verify_confirm')));
      await tester.pumpAndSettle();
      expect(find.byType(EmailVerifySheet), findsNothing);
      expect(find.text('Đã xác minh email'), findsOneWidget);
      expect(find.byKey(const Key('email_verify_card')), findsNothing);
    });

    testWidgets('C-30 claim gặp EMAIL_NOT_VERIFIED: mở sheet xác minh, '
        'không sang màn kết quả', (tester) async {
      await _login(tester, verified: false);
      await tester.tap(find.text('Claim đơn'));
      await tester.pumpAndSettle();
      expect(find.byType(ClaimOrderScreen), findsOneWidget);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('claim_code')),
          matching: find.byType(EditableText),
        ),
        '240905SHOP11',
      );
      await tapVisible(tester, find.byKey(const Key('claim_submit')));
      expect(find.byType(EmailVerifySheet), findsOneWidget);
      expect(find.byType(ClaimResultScreen), findsNothing);
    });

    testWidgets('C-40: mã thành viên sao chép được, công tắc đồng ý lưu '
        'theo cửa hàng', (tester) async {
      final clipboard = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _login(tester, verified: true);
      await tester.tap(find.text('Tài khoản'));
      await tester.pumpAndSettle();

      expect(find.text('Mã thành viên'), findsOneWidget);
      expect(find.text('SO00010042'), findsOneWidget);
      await tester.tap(find.byKey(const Key('member_code_copy')));
      await tester.pumpAndSettle();
      expect(clipboard, ['SO00010042']);

      Switch consent() => tester.widget<Switch>(
        find.byKey(const Key('contact_consent_switch')),
      );
      expect(consent().value, isFalse);
      await tester.tap(find.byKey(const Key('contact_consent_switch')));
      await tester.pumpAndSettle();
      expect(consent().value, isTrue);
    });
  });
}

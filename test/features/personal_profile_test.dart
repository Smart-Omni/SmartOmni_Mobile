import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/core/network/api_exception.dart';
import 'package:smartomni_mobile/core/network/api_paths.dart';
import 'package:smartomni_mobile/core/utils/validators.dart';
import 'package:smartomni_mobile/features/account/data/account_repositories.dart';
import 'package:smartomni_mobile/features/account/domain/account_repository.dart';
import 'package:smartomni_mobile/features/account/presentation/personal_profile_screen.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

void main() {
  group('Validators hồ sơ', () {
    test('maxLength: rỗng hợp lệ, quá giới hạn thì báo', () {
      expect(Validators.maxLength('', 5), isNull);
      expect(Validators.maxLength(' abcde ', 5), isNull);
      expect(Validators.maxLength('abcdef', 5), 'Tối đa 5 ký tự');
    });

    test('optionalHttpUrl: rỗng ok, chỉ nhận http(s) có tên miền', () {
      expect(Validators.optionalHttpUrl(''), isNull);
      expect(Validators.optionalHttpUrl('https://cdn.vn/a.png'), isNull);
      expect(Validators.optionalHttpUrl('http://cdn.vn/a.png'), isNull);
      expect(Validators.optionalHttpUrl('ftp://cdn.vn/a.png'), isNotNull);
      expect(Validators.optionalHttpUrl('cdn.vn/a.png'), isNotNull);
      expect(Validators.optionalHttpUrl('https://'), isNotNull);
      final long = 'https://a.vn/${'x' * 500}';
      expect(Validators.optionalHttpUrl(long, max: 500), 'Tối đa 500 ký tự');
    });

    test('ProfileUpdate trim và gửi full_name', () {
      final u = ProfileUpdate(fullName: ' An ', phone: ' 09 ', avatar: ' ');
      expect(u.toJson(), {'full_name': 'An', 'phone': '09', 'avatar': ''});
    });
  });

  group('AccountRemoteRepository.updateProfile', () {
    test('PUT users/me với body snake_case', () async {
      final backend = FakeBackend((o) async => (200, ok({'id': 7})));
      await AccountRemoteRepository(fakeDio(backend)).updateProfile(
        ProfileUpdate(
          fullName: 'Nguyễn An',
          phone: '0901234567',
          avatar: 'https://cdn.vn/a.png',
        ),
      );
      final req = backend.requests.single;
      expect(req.method, 'PUT');
      expect(req.path, ApiPaths.usersMe);
      expect(req.data, {
        'full_name': 'Nguyễn An',
        'phone': '0901234567',
        'avatar': 'https://cdn.vn/a.png',
      });
    });

    test('lỗi validation của BE -> ApiException có message', () async {
      final backend = FakeBackend(
        (o) async => (400, apiError('Số điện thoại không được vượt quá 50')),
      );
      expect(
        () => AccountRemoteRepository(
          fakeDio(backend),
        ).updateProfile(ProfileUpdate(fullName: 'A', phone: '1', avatar: '')),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Số điện thoại không được vượt quá 50',
          ),
        ),
      );
    });

    test('getProfile đọc avatar, chuỗi rỗng coi như chưa có', () async {
      final backend = FakeBackend(
        (o) async => (
          200,
          ok({
            'email': 'a@b.vn',
            'full_name': '',
            'phone': '',
            'avatar': 'https://cdn.vn/a.png',
          }),
        ),
      );
      final p = await AccountRemoteRepository(fakeDio(backend)).getProfile();
      expect(p.avatar, 'https://cdn.vn/a.png');
      expect(p.fullName, isNull);
      expect(p.phone, isNull);
    });
  });

  testWidgets('C-40 -> A-40: sửa họ tên, Lưu, thẻ hồ sơ đổi theo', (
    tester,
  ) async {
    await loginAs(tester, 'customer@demo.vn', tallView: true);
    await tester.tap(find.text('Tài khoản'));
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('account_edit_profile')));
    expect(find.byType(PersonalProfileScreen), findsOneWidget);
    expect(find.text('customer@demo.vn'), findsOneWidget);
    expect(find.text('Nguyễn Khách'), findsOneWidget);
    expect(find.byKey(const Key('profile_change_password')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('profile_full_name')),
      'Nguyễn Khách Mới',
    );
    await tester.enterText(
      find.byKey(const Key('profile_phone')),
      '0912345678',
    );
    await tapVisible(tester, find.byKey(const Key('profile_save')));
    expect(find.text('Đã lưu hồ sơ'), findsOneWidget);

    await tester.tap(find.byKey(const Key('so_app_bar_leading')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('customer_profile')),
        matching: find.text('Nguyễn Khách Mới'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('M-50: bấm thẻ hồ sơ mở A-40; link ảnh sai thì không lưu', (
    tester,
  ) async {
    await loginAs(tester, 'staff@demo.vn', tallView: true);
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('profile_card')));
    expect(find.byType(PersonalProfileScreen), findsOneWidget);

    await tester.enterText(find.byKey(const Key('profile_avatar')), 'abc');
    await tapVisible(tester, find.byKey(const Key('profile_save')));
    expect(
      find.text('Link phải bắt đầu bằng http:// hoặc https://'),
      findsOneWidget,
    );
    expect(find.text('Đã lưu hồ sơ'), findsNothing);

    // Link hợp lệ (ảnh tải lỗi trong test) -> vẫn hiện chữ cái đầu.
    await tester.enterText(
      find.byKey(const Key('profile_avatar')),
      'https://cdn.vn/a.png',
    );
    await tapVisible(tester, find.byKey(const Key('profile_save')));
    expect(find.text('Đã lưu hồ sơ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A-40 vừa 360dp', (tester) async {
    useNarrowPhone(tester);
    await loginAs(tester, 'admin@demo.vn');
    await tester.tap(find.byKey(const Key('nav_more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('profile_card')));
    await tester.pumpAndSettle();
    expect(find.byType(PersonalProfileScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

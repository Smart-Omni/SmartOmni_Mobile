import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartomni_mobile/app/locale/locale_controller.dart';
import 'package:smartomni_mobile/core/utils/formatters.dart';
import 'package:smartomni_mobile/features/auth/data/auth_mock_repository.dart';
import 'package:smartomni_mobile/l10n/l10n.dart';

import '../helpers/test_app.dart';

Locale? _appLocale(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).locale;

Future<void> _openMore(WidgetTester tester, String email) async {
  await tester.tap(
    email.startsWith('customer')
        ? find.text('Tài khoản').last
        : find.byKey(const Key('nav_more')),
  );
  await tester.pumpAndSettle();
}

Future<void> _pickLanguage(WidgetTester tester, String code) async {
  await tapVisible(tester, find.byKey(const Key('menu_language')));
  expect(find.byKey(const Key('language_sheet')), findsOneWidget);
  await tester.tap(find.byKey(Key('language_$code')));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => AppLocale.current = const Locale('vi'));

  group('LocaleController', () {
    test(
      'mặc định tiếng Việt; chọn English thì lưu và đổi AppLocale',
      () async {
        final storage = InMemoryLocaleStorage();
        final c = ProviderContainer(
          overrides: [localeStorageProvider.overrideWithValue(storage)],
        );
        addTearDown(c.dispose);
        expect(c.read(localeControllerProvider), const Locale('vi'));

        await c
            .read(localeControllerProvider.notifier)
            .select(const Locale('en'));
        expect(c.read(localeControllerProvider), const Locale('en'));
        expect(storage.saved, 'en');
        expect(AppLocale.current, const Locale('en'));
        expect(appL10n.settingsLanguage, 'Language');
      },
    );

    test('đọc lựa chọn đã lưu khi mở lại', () async {
      final c = ProviderContainer(
        overrides: [
          localeStorageProvider.overrideWithValue(InMemoryLocaleStorage('en')),
        ],
      );
      addTearDown(c.dispose);
      c.listen(localeControllerProvider, (_, _) {});
      expect(c.read(localeControllerProvider), const Locale('vi'));
      await Future<void>.delayed(Duration.zero);
      expect(c.read(localeControllerProvider), const Locale('en'));
    });

    test('mã lạ đã lưu thì giữ tiếng Việt', () async {
      final c = ProviderContainer(
        overrides: [
          localeStorageProvider.overrideWithValue(InMemoryLocaleStorage('fr')),
        ],
      );
      addTearDown(c.dispose);
      c.listen(localeControllerProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      expect(c.read(localeControllerProvider), const Locale('vi'));
    });
  });

  test('Formatters theo ngôn ngữ, tiền vẫn là VND', () {
    final day = DateTime(2026, 11, 29, 14, 5);
    expect(Formatters.vnd(1250000), '1.250.000 ₫');
    expect(Formatters.compactVnd(3870000), '3,87 tr');
    expect(Formatters.date(day), '29/11/2026');
    expect(Formatters.weekdayDate(day), 'CN, 29/11');
    expect(Formatters.percentValue(12.5), '12,5%');

    AppLocale.current = const Locale('en');
    expect(Formatters.vnd(1250000), '1,250,000 ₫');
    expect(Formatters.compactVnd(3870000), '3.87M ₫');
    expect(Formatters.compactVnd(1250000000), '1.25B ₫');
    expect(Formatters.date(day), 'Nov 29, 2026');
    expect(Formatters.dateTime(day), 'Nov 29, 2026 14:05');
    expect(Formatters.weekdayDate(day), 'Sun, Nov 29');
    expect(Formatters.percentValue(12.5), '12.5%');
  });

  for (final email in ['admin@demo.vn', 'staff@demo.vn', 'customer@demo.vn']) {
    testWidgets('$email: đổi sang English áp dụng ngay, đổi lại tiếng Việt', (
      tester,
    ) async {
      final storage = InMemoryLocaleStorage();
      await tester.binding.setSurfaceSize(const Size(800, 2000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pumpSmartOmniApp(tester, localeStorage: storage);
      await openLogin(tester);
      await tester.enterText(find.byKey(const Key('login_email')), email);
      await tester.enterText(
        find.byKey(const Key('login_password')),
        MockAccounts.password,
      );
      await tester.tap(find.byKey(const Key('login_submit')));
      await tester.pumpAndSettle();
      await _openMore(tester, email);
      expect(_appLocale(tester), const Locale('vi'));
      expect(find.text('Tiếng Việt'), findsOneWidget);

      await _pickLanguage(tester, 'en');
      expect(_appLocale(tester), const Locale('en'));
      expect(storage.saved, 'en');
      expect(find.text('English'), findsOneWidget);
      // Màn đang mở hiện chữ tiếng Anh ngay, không cần mở lại app.
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Ngôn ngữ'), findsNothing);

      await _pickLanguage(tester, 'vi');
      expect(_appLocale(tester), const Locale('vi'));
      expect(storage.saved, 'vi');
      expect(find.text('Ngôn ngữ'), findsOneWidget);
    });
  }

  testWidgets('mở lại app: dùng ngôn ngữ đã lưu, màn đăng nhập tiếng Anh', (
    tester,
  ) async {
    await pumpSmartOmniApp(tester, localeStorage: InMemoryLocaleStorage('en'));
    expect(_appLocale(tester), const Locale('en'));
    expect(AppLocale.current, const Locale('en'));
    expect(find.text('Sign in'), findsWidgets);
    expect(find.text('Đăng nhập'), findsNothing);
  });

  testWidgets('màn mẫu M-10 (Admin) sau khi đổi sang English: chữ, số, '
      'thanh tab tiếng Anh', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpSmartOmniApp(tester);
    await openLogin(tester);
    await tester.enterText(
      find.byKey(const Key('login_email')),
      'admin@demo.vn',
    );
    await tester.enterText(
      find.byKey(const Key('login_password')),
      MockAccounts.password,
    );
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();
    expect(find.text('Tổng quan cửa hàng'), findsWidgets);

    await _openMore(tester, 'admin@demo.vn');
    await _pickLanguage(tester, 'en');
    expect(find.text('More'), findsWidgets);
    await tester.tap(find.byKey(const Key('nav_dashboard')));
    await tester.pumpAndSettle();

    expect(find.text('Store overview'), findsWidgets);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Needs action now'), findsOneWidget);
    expect(find.text('Orders to prepare (Shopee)'), findsOneWidget);
    expect(find.text('Revenue today'), findsOneWidget);
    expect(find.text('Tổng quan cửa hàng'), findsNothing);
    expect(find.text('Cần xử lý ngay'), findsNothing);
    // Tiền theo kiểu tiếng Anh, vẫn là VND.
    expect(find.textContaining('M ₫'), findsWidgets);
  });
}

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../l10n/l10n.dart';

/// Ngôn ngữ app hỗ trợ; phần tử đầu là mặc định.
const appLocales = [Locale('vi'), Locale('en')];

/// Lưu ngôn ngữ đã chọn trên máy (cùng kho bảo mật với token).
abstract class LocaleStorage {
  /// Mã ngôn ngữ (`vi` / `en`) đã lưu, `null` khi chưa chọn.
  Future<String?> read();

  Future<void> write(String languageCode);
}

class SecureLocaleStorage implements LocaleStorage {
  SecureLocaleStorage([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'smartomni_locale';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String languageCode) =>
      _storage.write(key: _key, value: languageCode);
}

/// Cho test: giữ trong bộ nhớ.
class InMemoryLocaleStorage implements LocaleStorage {
  InMemoryLocaleStorage([this.saved]);

  String? saved;

  @override
  Future<String?> read() async => saved;

  @override
  Future<void> write(String languageCode) async => saved = languageCode;
}

final localeStorageProvider = Provider<LocaleStorage>(
  (ref) => SecureLocaleStorage(),
);

/// Ngôn ngữ đọc sẵn lúc khởi động (`bootstrap`), để màn đầu đã đúng ngôn ngữ.
/// `null`: chưa đọc, [LocaleController] tự đọc từ [localeStorageProvider].
final initialLocaleProvider = Provider<Locale?>((ref) => null);

Locale? localeFromCode(String? code) =>
    appLocales.where((l) => l.languageCode == code).firstOrNull;

/// Ngôn ngữ đang dùng; đổi là áp dụng ngay (MaterialApp.router đọc
/// provider này) và được lưu lại cho lần mở app sau.
class LocaleController extends Notifier<Locale> {
  /// Người dùng đã chọn trong phiên này: không để lần đọc kho chậm ghi đè.
  bool _chosen = false;

  @override
  Locale build() {
    final initial = ref.watch(initialLocaleProvider);
    final locale = initial ?? appLocales.first;
    AppLocale.current = locale;
    if (initial == null) unawaited(_load());
    return locale;
  }

  Future<void> _load() async {
    final saved = localeFromCode(await ref.read(localeStorageProvider).read());
    if (saved == null || _chosen || saved == state) return;
    AppLocale.current = saved;
    state = saved;
  }

  Future<void> select(Locale locale) async {
    _chosen = true;
    AppLocale.current = locale;
    state = locale;
    await ref.read(localeStorageProvider).write(locale.languageCode);
  }
}

final localeControllerProvider = NotifierProvider<LocaleController, Locale>(
  LocaleController.new,
);

/// Tên ngôn ngữ hiện bằng chính ngôn ngữ đó (không dịch).
String localeDisplayName(Locale locale) => switch (locale.languageCode) {
  'en' => 'English',
  _ => 'Tiếng Việt',
};

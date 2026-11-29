import 'package:flutter/widgets.dart';

import 'generated/app_localizations.dart';

export 'generated/app_localizations.dart';

/// Viết tắt: `context.l10n.loginTitle` thay vì `AppLocalizations.of(context).loginTitle`.
///
/// Thêm chuỗi mới: sửa `lib/l10n/app_vi.arb` + `app_en.arb`, rồi chạy
/// `flutter gen-l10n` (hoặc `flutter run` sẽ tự sinh).
extension L10nX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// Ngôn ngữ đang dùng, cho code không có `BuildContext` (lỗi `ApiException`,
/// validator, `Formatters`). `LocaleController` cập nhật mỗi khi đổi.
abstract final class AppLocale {
  static Locale current = const Locale('vi');

  static bool get isEnglish => current.languageCode == 'en';

  /// Locale của `intl` (số, ngày).
  static String get intl => isEnglish ? 'en_US' : 'vi_VN';
}

/// Chuỗi theo ngôn ngữ đang dùng, ở nơi không có `BuildContext`.
AppLocalizations get appL10n => lookupAppLocalizations(AppLocale.current);

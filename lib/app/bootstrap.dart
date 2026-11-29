import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'config/app_config.dart';
import 'locale/locale_controller.dart';

/// Không tự thử lại provider bị lỗi. Mặc định Riverpod 3 thử lại tới 10 lần
/// (~38 giây), trong lúc đó màn vẫn hiện skeleton; app muốn hiện lỗi ngay để
/// người dùng bấm "Thử lại".
Duration? noAutoRetry(int retryCount, Object error) => null;

/// Điểm khởi động chung cho mọi flavor.
Future<void> bootstrap(Flavor flavor) async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.forFlavor(flavor);
  // Đọc ngôn ngữ đã lưu trước khi dựng app: màn đầu đã đúng ngôn ngữ.
  final storage = SecureLocaleStorage();
  final saved = localeFromCode(await storage.read().catchError((_) => null));

  runApp(
    ProviderScope(
      retry: noAutoRetry,
      overrides: [
        appConfigProvider.overrideWithValue(config),
        localeStorageProvider.overrideWithValue(storage),
        initialLocaleProvider.overrideWithValue(saved ?? appLocales.first),
      ],
      child: const SmartOmniApp(),
    ),
  );
}

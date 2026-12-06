import 'package:flutter_riverpod/flutter_riverpod.dart';

/// "Ý định mở màn đã lọc sẵn" dùng một lần: màn nguồn (vd. Tổng quan) đặt
/// [T] rồi chuyển tab; màn đích (tab của bottom navigation, dựng một lần và
/// còn sống) đọc lúc dựng và lắng nghe khi đã dựng, áp bộ lọc rồi [clear].
class NavIntentNotifier<T> extends Notifier<T?> {
  @override
  T? build() => null;

  void set(T intent) => state = intent;

  void clear() => state = null;
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/find_hardcoded_vi.dart';

/// Chuỗi tiếng Việt viết thẳng trong [roots] (trừ ngoại lệ).
List<String> _scan(List<String> roots, {bool onlyPresentation = false}) {
  final allow = loadAllowlist(File('tool/hardcoded_vi_allowlist.txt'));
  final found = <String>[];
  for (final root in roots) {
    for (final f in Directory(
      root,
    ).listSync(recursive: true).whereType<File>()) {
      final path = f.path.replaceAll(r'\', '/');
      if (!path.endsWith('.dart') || path.contains('/generated/')) continue;
      if (onlyPresentation && !path.contains('/presentation/')) continue;
      for (final (line, text) in findVietnameseLiterals(f.readAsStringSync())) {
        if (!isAllowed(path, text, allow)) found.add('$path:$line: $text');
      }
    }
  }
  return found;
}

void main() {
  group('findVietnameseLiterals', () {
    test('bắt chuỗi có dấu, bỏ comment, gộp nội suy', () {
      const src = '''
// 'Không tính chuỗi trong comment'
/// 'Cũng không tính doc comment'
final a = 'Đơn hàng';
final b = "Hello";
final c = 'Còn \$n điểm';
/* 'Khối comment' */
''';
      final out = findVietnameseLiterals(src);
      expect([for (final (_, t) in out) t], ["'Đơn hàng'", "'Còn \$n điểm'"]);
      expect(out.first.$1, 3);
    });

    test('ngoại lệ theo tiền tố hoặc theo đúng chuỗi', () {
      const allow = ['lib/features/dev_gallery/', "lib/a.dart:'Xin chào'"];
      expect(
        isAllowed('lib/features/dev_gallery/x.dart', "'Chữ'", allow),
        isTrue,
      );
      expect(isAllowed('lib/a.dart', "'Xin chào'", allow), isTrue);
      expect(isAllowed('lib/a.dart', "'Tạm biệt'", allow), isFalse);
    });
  });

  test(
    'không còn chuỗi tiếng Việt viết thẳng trong lib/features/**/presentation '
    '(chuỗi giao diện phải ở lib/l10n/app_vi.arb + app_en.arb)',
    () {
      final found = _scan(['lib/features'], onlyPresentation: true);
      expect(found, isEmpty, reason: found.join('\n'));
    },
  );

  test('widget dùng chung và cấu hình app cũng không có chuỗi viết thẳng', () {
    final found = _scan(['lib/core/design', 'lib/core/widgets', 'lib/app']);
    expect(found, isEmpty, reason: found.join('\n'));
  });
}

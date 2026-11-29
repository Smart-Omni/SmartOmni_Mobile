// Tìm chuỗi tiếng Việt viết thẳng trong code Dart (không tính comment, arb,
// file sinh). Chạy: dart run tool/find_hardcoded_vi.dart [thư-mục...]
//
// In "đường-dẫn:dòng: chuỗi"; mã thoát 1 khi tìm thấy (dùng được trong CI).
// Ngoại lệ: tool/hardcoded_vi_allowlist.txt (mỗi dòng một tiền tố đường dẫn
// hoặc "đường-dẫn:chuỗi").
import 'dart:io';

final _vi = RegExp(
  '[àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ'
  'ÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴÈÉẸẺẼÊỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠÙÚỤỦŨƯỪỨỰỬỮỲÝỴỶỸĐ]',
);

/// Chuỗi tiếng Việt trong [source], bỏ qua comment `//`, `///`, `/* */`.
List<(int line, String text)> findVietnameseLiterals(String source) {
  final out = <(int, String)>[];
  var line = 1;
  var i = 0;
  while (i < source.length) {
    final c = source[i];
    if (c == '\n') {
      line++;
      i++;
      continue;
    }
    if (source.startsWith('//', i)) {
      while (i < source.length && source[i] != '\n') {
        i++;
      }
      continue;
    }
    if (source.startsWith('/*', i)) {
      final end = source.indexOf('*/', i + 2);
      final stop = end < 0 ? source.length : end + 2;
      line += '\n'.allMatches(source.substring(i, stop)).length;
      i = stop;
      continue;
    }
    if (c == "'" || c == '"') {
      final raw = i > 0 && source[i - 1] == 'r';
      final triple = source.startsWith(c * 3, i);
      final quote = triple ? c * 3 : c;
      final start = i;
      final startLine = line;
      i += quote.length;
      while (i < source.length && !source.startsWith(quote, i)) {
        if (!raw && source[i] == r'\') i++;
        if (i < source.length && source[i] == '\n') line++;
        i++;
      }
      i += quote.length;
      final text = source.substring(start, i.clamp(0, source.length));
      if (_vi.hasMatch(text)) out.add((startLine, text));
      continue;
    }
    i++;
  }
  return out;
}

List<String> loadAllowlist(File f) => f.existsSync()
    ? [
        for (final l in f.readAsLinesSync())
          if (l.trim().isNotEmpty && !l.trim().startsWith('#')) l.trim(),
      ]
    : const [];

bool isAllowed(String path, String text, List<String> allow) =>
    allow.any((a) => a.contains(':') ? a == '$path:$text' : path.startsWith(a));

void main(List<String> args) {
  final roots = args.isEmpty ? ['lib/features'] : args;
  final allow = loadAllowlist(File('tool/hardcoded_vi_allowlist.txt'));
  var found = 0;
  for (final root in roots) {
    final dir = Directory(root);
    if (!dir.existsSync()) continue;
    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      final path = f.path.replaceAll(r'\', '/');
      if (!path.endsWith('.dart') || path.contains('/generated/')) continue;
      for (final (line, text) in findVietnameseLiterals(f.readAsStringSync())) {
        if (isAllowed(path, text, allow)) continue;
        found++;
        stdout.writeln('$path:$line: $text');
      }
    }
  }
  stderr.writeln('$found chuỗi');
  if (found > 0) exitCode = 1;
}

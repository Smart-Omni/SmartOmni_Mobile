import 'package:intl/intl.dart';

import '../../l10n/l10n.dart';

/// Định dạng hiển thị dùng chung, theo ngôn ngữ đang chọn ([AppLocale]).
/// Tiền luôn là VND: tiếng Việt "1.250.000 ₫", tiếng Anh "1,250,000 ₫".
class Formatters {
  const Formatters._();

  static NumberFormat get _vnd => NumberFormat.decimalPattern(AppLocale.intl);
  static DateFormat get _dateTime => AppLocale.isEnglish
      ? DateFormat('MMM d, yyyy HH:mm', 'en_US')
      : DateFormat('dd/MM/yyyy HH:mm');
  static DateFormat get _date => AppLocale.isEnglish
      ? DateFormat('MMM d, yyyy', 'en_US')
      : DateFormat('dd/MM/yyyy');

  /// 1250000 -> "1.250.000 ₫". Làm tròn về đồng, không có phần thập phân
  /// (vd. giá trị TB đơn 317857.6 -> "317.858 ₫").
  static String vnd(num? amount) =>
      amount == null ? '—' : '${_vnd.format(amount.round())} ₫';

  /// Khoảng giá: "159.000 – 169.000 ₫"; hai đầu bằng nhau thì một giá.
  static String vndRange(num? min, num? max) {
    if (min == null || max == null || min.round() == max.round()) {
      return vnd(min ?? max);
    }
    return '${_vnd.format(min.round())} – ${vnd(max)}';
  }

  /// 1250 -> "1.250"
  static String number(num? value) => value == null ? '—' : _vnd.format(value);

  /// Số tiền rút gọn cho ô chỉ số: 3870000 -> "3,87 tr", 1250000000 -> "1,25 tỷ".
  /// Dưới 1 triệu thì hiện đầy đủ, làm tròn về đồng ("870.000 ₫").
  /// `null` -> "—".
  static String compactVnd(num? amount) {
    if (amount == null) return '—';
    final abs = amount.round().abs();
    final en = AppLocale.isEnglish;
    if (abs >= 1e9) return '${_short(amount / 1e9)}${en ? 'B ₫' : ' tỷ'}';
    if (abs >= 1e6) return '${_short(amount / 1e6)}${en ? 'M ₫' : ' tr'}';
    return vnd(amount);
  }

  static String _short(num value) =>
      NumberFormat('#,##0.##', AppLocale.intl).format(value);

  /// 0.634 -> "63%"
  static String percent(double ratio) => '${(ratio * 100).round()}%';

  /// Số đã là phần trăm: 12.5 -> "12,5%"; [signed]: "+12,5%" / "−3,1%".
  /// `null` -> "—".
  static String percentValue(num? pct, {bool signed = false}) {
    if (pct == null) return '—';
    final text = NumberFormat('#,##0.#', AppLocale.intl).format(pct.abs());
    final sign = pct < 0 ? '−' : (signed && pct > 0 ? '+' : '');
    return '$sign$text%';
  }

  /// 14:05
  static String time(DateTime? value) =>
      value == null ? '—' : DateFormat('HH:mm').format(value);

  static String dateTime(DateTime? value) =>
      value == null ? '—' : _dateTime.format(value);

  static String date(DateTime? value) =>
      value == null ? '—' : _date.format(value);

  static const _weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
  static const _weekdaysEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /// Thứ viết tắt: "T4" / "Wed".
  static String weekday(DateTime value) =>
      (AppLocale.isEnglish ? _weekdaysEn : _weekdays)[value.weekday - 1];

  /// Thứ + ngày/tháng: "T4, 22/10" / "Wed, Oct 22". Tự ghép thứ để khỏi phải
  /// nạp dữ liệu locale `vi` của intl.
  static String weekdayDate(DateTime value) => AppLocale.isEnglish
      ? '${weekday(value)}, ${DateFormat('MMM d', 'en_US').format(value)}'
      : '${weekday(value)}, ${DateFormat('dd/MM').format(value)}';
}

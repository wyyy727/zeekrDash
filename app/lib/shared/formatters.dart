/// P5 各业务页共用的数值 / 时间格式化。无值一律返回 null 或 `--`，绝不补 0。
library;

double? v2Num(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

int? v2Int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

String v2Fixed(num? value, {int digits = 0, bool thousands = false}) {
  if (value == null || !value.isFinite) return '--';
  final raw = value.toStringAsFixed(digits);
  if (!thousands) return raw;
  final parts = raw.split('.');
  final intPart = parts.first;
  final negative = intPart.startsWith('-');
  final digitsOnly = negative ? intPart.substring(1) : intPart;
  final buffer = StringBuffer();
  for (var i = 0; i < digitsOnly.length; i++) {
    if (i > 0 && (digitsOnly.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digitsOnly[i]);
  }
  final grouped = '${negative ? '-' : ''}$buffer';
  return parts.length > 1 ? '$grouped.${parts[1]}' : grouped;
}

String v2Plain(num? value, {int digits = 0, bool thousands = false}) {
  if (value == null) return '';
  return v2Fixed(value, digits: digits, thousands: thousands);
}

DateTime? v2ParseTime(Object? raw) {
  if (raw == null) return null;
  if (raw is num) {
    final ms = raw > 1e12 ? raw.round() : (raw * 1000).round();
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }
  final text = '$raw'.trim();
  if (text.isEmpty) return null;
  return DateTime.tryParse(text.replaceFirst(' ', 'T'));
}

String v2Pad2(int value) => value.toString().padLeft(2, '0');

String v2Time(DateTime? value) =>
    value == null ? '--' : '${v2Pad2(value.hour)}:${v2Pad2(value.minute)}';

/// 页面内固定小数位格式化：`v2Fmt(value, '%.2f')`，空值仍给 `--`。
String v2Fmt(num? value, String pattern) {
  final int digits = pattern.contains('.') ? pattern.length - pattern.indexOf('.') - 1 : 0;
  return v2Fixed(value, digits: digits);
}

/// 充电流水页脚用的短时间 `H:mm`（无前导零小时，与 Swift 一致）。
String v2Hm(DateTime value) => '${value.hour}:${v2Pad2(value.minute)}';

/// 顶栏 / 页脚：「更新于 h:mm」。
String v2UpdatedText(DateTime? value) =>
    value == null ? '' : '更新于 ${v2Time(value)}';

/// 位置卡上报时间：当天「今天 HH:mm」，否则「M月d日 HH:mm」；解析失败原样返回。
String v2ReportedText(Object? raw) {
  final parsed = v2ParseTime(raw);
  if (parsed == null) return raw == null ? '' : '$raw';
  final now = DateTime.now();
  final sameDay =
      parsed.year == now.year && parsed.month == now.month && parsed.day == now.day;
  return sameDay
      ? '今天 ${v2Time(parsed)}'
      : '${parsed.month}月${parsed.day}日 ${v2Time(parsed)}';
}

String v2DateKey(DateTime date) =>
    '${date.year}-${v2Pad2(date.month)}-${v2Pad2(date.day)}';

String v2DurationText(num? minutes) {
  if (minutes == null || !minutes.isFinite || minutes <= 0) return '--';
  final total = minutes.round();
  if (total < 60) return '$total 分钟';
  final hours = total ~/ 60;
  final mins = total % 60;
  return mins == 0 ? '$hours 小时' : '$hours 小时 $mins 分';
}

String v2MonthText(String yearMonth) {
  final parts = yearMonth.split('-');
  if (parts.length != 2) return yearMonth;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null) return yearMonth;
  return '$year年$month月';
}

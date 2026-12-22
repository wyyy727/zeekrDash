typedef JsonMap = Map<String, dynamic>;

String jsonPath(Object? value) => value.toString();

/// 近似 Python 内建真值判断，用于 `a or b` 的回退（对象/列表非空，数字非零）。
bool pyTruthy(Object? value) {
  if (value == null) return false;
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value.isNotEmpty;
  if (value is Iterable) return value.isNotEmpty;
  if (value is Map) return value.isNotEmpty;
  return true;
}

/// Python `str(value)` 的常用情形（None/True/False 与内建不同）。
String pyStr(Object? value) {
  if (value == null) return 'None';
  if (value is bool) return value ? 'True' : 'False';
  return value.toString();
}

String pyLocalDateTime(int milliseconds) {
  final d = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)} '
      '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

String msDay(int milliseconds) {
  final d = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  return d.toIso8601String();
}

import '../adapters/vision_ocr.dart' show scrubReceiptRow;

/// 隐私脱敏工具：VIN、手机号、长数字串一律去掉；不依赖模型 prompt。
final _vinRe = RegExp(r'\b[A-Z0-9]{15,}\b');
final _phoneRe = RegExp(r'\b1[3-9]\d{9}\b');
final _longDigitsRe = RegExp(r'\b\d{12,}\b');
final _multiSpaceRe = RegExp(r'\s{2,}');

/// 清洗一段文本：去 VIN / 手机号 / 12 位以上数字串，合并空白。
String redactText(String text) {
  final out = text
      .replaceAll(_vinRe, '')
      .replaceAll(_phoneRe, '')
      .replaceAll(_longDigitsRe, '')
      .replaceAll(_multiSpaceRe, ' ')
      .trim();
  return out;
}

/// 递归脱敏 Map/List/String；数字与其它类型原样保留。
dynamic redactJson(dynamic value) {
  if (value is String) return redactText(value);
  if (value is List) return value.map(redactJson).toList();
  if (value is Map) {
    return value.map((k, v) => MapEntry(k, redactJson(v)));
  }
  return value;
}

/// OCR 回传字段再刮一层：白名单 + 正则（内部复用 vision_ocr 的 scrubReceiptRow）。
Map<String, dynamic> redactReceiptRow(Map<String, dynamic> row) =>
    scrubReceiptRow(row);

/// 是否是疑似 VIN（17 位大写字母数字，不含 I/O/Q）。
bool looksLikeVin(String text) =>
    RegExp(r'^[A-HJ-NPR-Z0-9]{17}$').hasMatch(text.trim());

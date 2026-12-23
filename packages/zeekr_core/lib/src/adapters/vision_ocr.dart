import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// 未配置或上游不可用（调用方转 503 并给出配置指引）。
class VisionUnavailable implements Exception {
  VisionUnavailable(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 识别本身失败（超时、限流、格式错、模型拒绝）。
class VisionFailed implements Exception {
  VisionFailed(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 充电账单截图识别（DeepSeek Vision / OpenAI 兼容 chat completions）。
///
/// 红线：图片只在内存 → base64 → 上游，**不落盘**；日志只记摘要/耗时；
/// 回传前按白名单裁字段，并对文本做 VIN / 手机号 / 长数字清洗（不只依赖 prompt）。
/// 极氪/第三方接口不提供金额，所以金额只能来自截图识别 / 手工录入 / 电价估算。
class VisionOcrClient {
  VisionOcrClient({
    required String apiUrl,
    required String apiKey,
    required String model,
    http.Client? httpClient,
    Future<void> Function(Duration)? sleep,
  }) : _apiUrl = apiUrl.trim(),
       _apiKey = apiKey.trim(),
       _model = model.trim(),
       _http = httpClient ?? http.Client(),
       _ownsHttp = httpClient == null,
       _sleep = sleep ?? Future<void>.delayed;

  static const maxRows = 30;
  static const _timeout = Duration(seconds: 60);
  static const _retryDelays = [
    Duration(seconds: 1),
    Duration(seconds: 3),
    Duration(seconds: 9),
  ];

  final String _apiUrl;
  final String _apiKey;
  final String _model;
  final http.Client _http;
  final bool _ownsHttp;
  final Future<void> Function(Duration) _sleep;

  bool get available =>
      _apiUrl.isNotEmpty && _apiKey.isNotEmpty && _model.isNotEmpty;

  /// 识别一张充电账单截图。返回 `{"type", "rows", "imageSha8"}`。
  Future<Map<String, dynamic>> extractReceipts(
    Uint8List image, {
    String mime = 'image/jpeg',
  }) async {
    if (!available) {
      throw VisionUnavailable(
        '未配置截图识别服务（VISION_API_URL / VISION_API_KEY / VISION_MODEL）',
      );
    }
    final started = DateTime.now();
    final imageSha8 = sha256.convert(image).toString().substring(0, 8);
    final b64 = base64.encode(image);
    final payload = {
      'model': _model,
      'messages': [
        {
          'role': 'user',
          'content': [
            {'type': 'text', 'text': _prompt},
            {
              'type': 'image_url',
              'image_url': {'url': 'data:$mime;base64,$b64'},
            },
          ],
        },
      ],
      'response_format': {'type': 'json_object'},
      'temperature': 0.2,
    };
    Object? lastError;
    for (var attempt = 0; attempt < _retryDelays.length; attempt++) {
      try {
        final resp = await _http
            .post(
              Uri.parse(_apiUrl),
              headers: {
                'Authorization': 'Bearer $_apiKey',
                'Content-Type': 'application/json; charset=utf-8',
              },
              body: jsonEncode(payload),
            )
            .timeout(_timeout);
        if (resp.statusCode == 429 || resp.statusCode >= 500) {
          throw VisionFailed('上游返回 ${resp.statusCode}');
        }
        if (resp.statusCode != 200) {
          throw VisionFailed('上游拒绝请求（HTTP ${resp.statusCode}）');
        }
        final body = jsonDecode(utf8.decode(resp.bodyBytes));
        final choices = (body is Map ? body['choices'] : null) as List?;
        final content =
            choices != null && choices.isNotEmpty && choices.first is Map
            ? '${((choices.first as Map)['message'] as Map?)?['content'] ?? ''}'
            : '';
        final parsed = parseReceiptPayload(content);
        final rowsRaw = parsed['rows'];
        final rows = <Map<String, dynamic>>[];
        if (rowsRaw is List) {
          for (final r in rowsRaw.take(maxRows)) {
            if (r is! Map) continue;
            final cleaned = scrubReceiptRow(r.cast<String, dynamic>());
            if (cleaned['amount'] != null) rows.add(cleaned);
          }
        }
        // 只记摘要/大小/耗时/行数：不记图片、不记上游原文。
        final elapsed = DateTime.now().difference(started).inMilliseconds;
        // ignore: avoid_print
        print(
          '账单识别完成：sha=$imageSha8 ${image.length ~/ 1024}KB ${elapsed}ms，${rows.length} 行',
        );
        return {
          'type': '${parsed['type'] ?? 'receipt'}',
          'rows': rows,
          'imageSha8': imageSha8,
        };
      } on VisionUnavailable {
        rethrow;
      } catch (e) {
        lastError = e;
        if (attempt < _retryDelays.length - 1) {
          await _sleep(_retryDelays[attempt]);
        }
      }
    }
    throw VisionFailed(
      '截图识别失败：${lastError is VisionFailed ? lastError.message : '上游无响应'}',
    );
  }

  void close() {
    if (_ownsHttp) _http.close();
  }
}

const List<String> allowedReceiptKeys = [
  'amount',
  'currency',
  'energyKwh',
  'startAt',
  'endAt',
  'durationMin',
  'stationName',
  'payStatus',
  'starter',
  'stopReason',
  'orderNoTail4',
  'serviceFeeAmount',
  'serviceFeeOriginal',
  'totalAmount',
  'confidence',
  'evidenceText',
];

const String _prompt = '''你是充电账单字段抽取器。只做抽取，不做推测、不做补全、不做单位换算。
图中若出现车架号(VIN)、车牌、手机号、完整订单号、地址门牌、账户余额，一律忽略，不要输出、不要复述。

先判断截图类型：
- 一屏多行、每行是「站点名 + 状态(已支付/待支付) + 起止时间 + 金额」→ type="list_row"
- 单笔订单详情（有「费用明细」「订单信息」分块）→ type="order_detail"
- 其他（支付凭证、桩端屏幕）→ type="receipt"

只返回如下 JSON（rows 按截图行序，不合并、不补行；字段缺失填 null）：
{
  "type": "list_row" 或 "order_detail" 或 "receipt",
  "rows": [
    {
      "amount": 数字或null,
      "currency": "CNY",
      "energyKwh": 数字或null,
      "startAt": "YYYY-MM-DD HH:mm" 或 null,
      "endAt": "YYYY-MM-DD HH:mm" 或 null,
      "durationMin": 数字或null,
      "stationName": 字符串或null,
      "payStatus": 字符串或null,
      "starter": 字符串或null,
      "stopReason": 字符串或null,
      "orderNoTail4": 字符串或null,
      "serviceFeeAmount": 数字或null,
      "serviceFeeOriginal": 数字或null,
      "totalAmount": 数字或null,
      "confidence": 0~1,
      "evidenceText": 你据以判断金额的那一行原文片段
    }
  ]
}
金额必须命中该行右侧带 ¥ 的数字；不要把服务费原价当金额。

第三方账单的常见版式（字段名各家长得不一样，都要兼容）：
- 「充电62.370度 · 用时37分钟」→ energyKwh=62.370，durationMin=37
- 「充电时长 00:18:25」→ durationMin=18.4（时分秒折算成分钟，保留一位小数）
- 「充电电量：56.9710度」→ energyKwh=56.971
- 时间字段可能叫「下单时间」「充电时间」，也可能只是行首一个裸时间 ——
  都填进 startAt：它是截图里**最接近充电开始**的已知时间，
  不要因为字段名叫"下单时间"就留空。
- 页面顶部的「累计花费 / 累计充电」是汇总，不是一笔订单，不要输出成 row。''';

final _numberRe = RegExp(r'-?\d+(?:\.\d+)?');
final _vinRe = RegExp(r'\b[A-Z0-9]{15,}\b');
final _phoneRe = RegExp(r'\b1[3-9]\d{9}\b');
final _longDigitsRe = RegExp(r'\b\d{12,}\b');
final _addressTailRe = RegExp(r'\s*\d+\s*[号栋层室].*$');
final _clockRe = RegExp(r'(?<![\d:])(\d{1,3}):(\d{2})(?::(\d{2}))?(?![\d:])');
final _dateLikeRe = RegExp(r'\d{4}[-/]\d{1,2}[-/]\d{1,2}');
final _cnDurationRe = RegExp(
  r'(?:(\d+)\s*(?:小时|时|h))?\s*(?:(\d+)\s*分(?:钟)?)?\s*(?:(\d+)\s*秒)?',
  caseSensitive: false,
);
final _multiSpaceRe = RegExp(r'\s{2,}');

double? _asFloat(dynamic value) {
  if (value == null || value is bool) return null;
  if (value is num) return value.toDouble();
  if (value is String) {
    final cleaned = value
        .replaceAll('¥', '')
        .replaceAll('￥', '')
        .replaceAll(',', '')
        .trim();
    final direct = double.tryParse(cleaned);
    if (direct != null) return direct;
    final match = _numberRe.firstMatch(cleaned);
    return match == null ? null : double.tryParse(match.group(0)!);
  }
  return null;
}

/// 时长文本折算成分钟；认不出返回 null。
double? receiptDurationToMinutes(dynamic value) {
  if (value is! String) return null;
  final text = value.trim();
  if (text.isEmpty || _dateLikeRe.hasMatch(text)) return null;
  for (final m in _cnDurationRe.allMatches(text)) {
    if (m.group(1) == null && m.group(2) == null && m.group(3) == null) {
      continue;
    }
    final h = int.tryParse(m.group(1) ?? '') ?? 0;
    final min = int.tryParse(m.group(2) ?? '') ?? 0;
    final sec = int.tryParse(m.group(3) ?? '') ?? 0;
    final total = h * 60 + min + sec / 60;
    if (total > 0 && min < 60 && sec < 60) return (total * 10).round() / 10;
    break;
  }
  final m = _clockRe.firstMatch(text);
  if (m == null) return null;
  final first = int.parse(m.group(1)!);
  final second = int.parse(m.group(2)!);
  final third = m.group(3);
  if (third == null) {
    if (second >= 60) return null;
    final minutes = first >= 12 ? first + second / 60 : first * 60 + second;
    return (minutes * 10).round() / 10;
  }
  final seconds = int.parse(third);
  if (second >= 60 || seconds >= 60) return null;
  return ((first * 60 + second + seconds / 60) * 10).round() / 10;
}

String? _scrubText(dynamic value) {
  if (value is! String) return null;
  var text = value
      .replaceAll(_vinRe, '')
      .replaceAll(_phoneRe, '')
      .replaceAll(_longDigitsRe, '');
  text = text.replaceAll(_multiSpaceRe, ' ').trim();
  return text.isEmpty ? null : text;
}

/// 按白名单裁字段 + 回传前隐私过滤；不只依赖 prompt。
Map<String, dynamic> scrubReceiptRow(Map<String, dynamic> row) {
  final out = <String, dynamic>{
    for (final key in allowedReceiptKeys) key: row[key],
  };
  out['amount'] = _asFloat(out['amount']);
  out['energyKwh'] = _asFloat(out['energyKwh']);
  out['durationMin'] =
      receiptDurationToMinutes(row['durationMin']) ??
      _asFloat(row['durationMin']);
  out['serviceFeeAmount'] = _asFloat(out['serviceFeeAmount']);
  out['serviceFeeOriginal'] = _asFloat(out['serviceFeeOriginal']);
  out['totalAmount'] = _asFloat(out['totalAmount']);
  out['confidence'] = _asFloat(out['confidence']);
  final tail = out['orderNoTail4'];
  if (tail != null && '$tail'.isNotEmpty) {
    final digits = '$tail'.replaceAll(RegExp(r'\D'), '');
    out['orderNoTail4'] = digits.isEmpty
        ? null
        : digits.substring(digits.length >= 4 ? digits.length - 4 : 0);
  } else {
    out['orderNoTail4'] = null;
  }
  var station = _scrubText(out['stationName']);
  if (station != null) station = station.replaceAll(_addressTailRe, '').trim();
  out['stationName'] = station == null || station.isEmpty ? null : station;
  for (final key in [
    'startAt',
    'endAt',
    'evidenceText',
    'payStatus',
    'starter',
    'stopReason',
  ]) {
    out[key] = _scrubText(out[key]);
  }
  out['currency'] = 'CNY';
  for (final key in out.keys) {
    if (out[key] is String && (out[key] as String).isEmpty) out[key] = null;
  }
  return out;
}

/// 从模型回复抠 JSON（容忍 ```json 围栏或前后解释）。
Map<String, dynamic> parseReceiptPayload(String text) {
  var cleaned = text.trim();
  if (cleaned.startsWith('```')) {
    cleaned = cleaned.replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '');
    cleaned = cleaned.replaceFirst(RegExp(r'\s*```$'), '');
  }
  Object? data;
  try {
    data = jsonDecode(cleaned);
  } catch (_) {
    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start < 0 || end <= start) throw VisionFailed('识别结果不是 JSON');
    try {
      data = jsonDecode(cleaned.substring(start, end + 1));
    } catch (_) {
      throw VisionFailed('识别结果不是合法 JSON');
    }
  }
  if (data is! Map) throw VisionFailed('识别结果结构异常');
  return data.cast<String, dynamic>();
}

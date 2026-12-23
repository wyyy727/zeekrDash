/// 账单聚合：渠道识别、时间解析、充电流水配对、月度汇总。
///
/// 金额只来自 OCR / 手工真值；`estimate` 单独统计，不混入合计与单价。
library;

import 'dart:math' as math;

import '../numeric.dart';

const Map<String, int> providerPriority = {
  'zeekr': 0,
  'starCharge': 1,
  'teld': 2,
  'stateGrid': 3,
  'eCharging': 4,
  'other': 99,
};

const Map<String, List<String>> _providerKeywords = {
  'zeekr': ['极氪', 'zeekr', '极充', '极能'],
  'starCharge': ['星星充电', '星星能源', '万帮', '星星充'],
  'teld': ['特来电', '特来', 'teld'],
  'stateGrid': ['国家电网', '国网', '网上国网', '电动汽车服务'],
  'eCharging': ['e充电', '依威能源', '云快充', '小桔充电', '滴滴充电'],
  'other': ['充电', '快充', '超充', '充电桩', '新能源', '能源科技', '电力', '电动车', '充电服务'],
};

const List<String> _excludeKeywords = [
  '充电宝',
  '充电线',
  '充电器',
  '充电头',
  '数据线',
  '充电插头',
  '话费',
  '流量',
  '宽带',
];

const Map<String, String> providerDisplayNames = {
  'zeekr': '极氪极充',
  'starCharge': '星星充电',
  'teld': '特来电',
  'stateGrid': '国家电网',
  'eCharging': 'e充电',
  'other': '其他',
};

String providerName(String? provider) => providerDisplayNames[provider] ?? '其他';

bool _isExcluded(String merchant, String description) {
  final text = '$merchant $description';
  return _excludeKeywords.any(text.contains);
}

/// 从商户名 + 描述识别充电渠道；命中排除词或无法识别返回 null。
String? detectProvider(String? merchant, String? description) {
  final m = (merchant ?? '').trim();
  final d = (description ?? '').trim();
  if (m.isEmpty && d.isEmpty) return null;
  if (_isExcluded(m, d)) return null;
  final text = '$m $d'.toLowerCase();
  final candidates = <(int, int, String, String)>[];
  for (final entry in _providerKeywords.entries) {
    for (final keyword in entry.value) {
      candidates.add((
        providerPriority[entry.key] ?? 99,
        -keyword.length,
        entry.key,
        keyword.toLowerCase(),
      ));
    }
  }
  candidates.sort((a, b) {
    final c = a.$1.compareTo(b.$1);
    if (c != 0) return c;
    final l = a.$2.compareTo(b.$2);
    if (l != 0) return l;
    return a.$4.compareTo(b.$4);
  });
  for (final c in candidates) {
    if (text.contains(c.$4)) return c.$3;
  }
  return null;
}

double _round(num value, int digits) => roundHalfEven(value, digits);

/// 兼容 Python 端 `parse_time` 的常见账单时间格式。
DateTime? parseBillTime(dynamic raw) {
  if (raw == null) return null;
  var text = '$raw'.trim();
  if (text.isEmpty) return null;
  // fromisoformat 允许末尾时区；这里统一剥离，保留本地墙上时间。
  text = text.replaceFirst(RegExp(r'(Z|[+-]\d{2}:?\d{2})$'), '');
  final m = RegExp(
    r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?:[ T](\d{1,2}):(\d{2})(?::(\d{2}))?)?',
  ).firstMatch(text);
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final h = m.group(4) == null ? 0 : int.parse(m.group(4)!);
  final mi = m.group(5) == null ? 0 : int.parse(m.group(5)!);
  final s = m.group(6) == null ? 0 : int.parse(m.group(6)!);
  if (mo < 1 || mo > 12 || d < 1 || d > 31 || h > 23 || mi > 59 || s > 59) {
    return null;
  }
  final dt = DateTime(y, mo, d, h, mi, s);
  if (dt.year != y || dt.month != mo || dt.day != d) return null;
  return dt;
}

String formatBillMinute(DateTime d) {
  String p(int n) => n.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-${p(d.month)}-${p(d.day)} ${p(d.hour)}:${p(d.minute)}';
}

double? _num(dynamic v) => finiteNumber(v);

bool energyClose(dynamic a, dynamic b) {
  final s = _num(a);
  final p = _num(b);
  if (s == null || p == null || s <= 0 || p <= 0) return false;
  return (s - p).abs() / s <= 0.05;
}

/// 候选充电流水（按强/弱与时间差排序，最多 [limit] 条）。
List<Map<String, dynamic>> candidateMatches(
  Map<String, dynamic> payment,
  List<Map<String, dynamic>> sessions, {
  int limit = 5,
}) {
  final paidAt =
      parseBillTime(payment['paidAt']) ?? parseBillTime(payment['startAt']);
  if (paidAt == null) return const [];
  final out = <Map<String, dynamic>>[];
  for (final s in sessions) {
    final start = parseBillTime(s['startTime']);
    if (start == null) continue;
    final duration = _num(s['durationMin']);
    final end =
        parseBillTime(s['endTime']) ??
        (duration != null
            ? start.add(Duration(milliseconds: (duration * 60000).round()))
            : start);
    final deltaMin = paidAt.difference(start).inMilliseconds.abs() / 60000.0;
    final strong =
        energyClose(s['energyKwh'], payment['energyKwh']) && deltaMin <= 10;
    final weak =
        !paidAt.isBefore(start.subtract(const Duration(minutes: 30))) &&
        !paidAt.isAfter(end.add(const Duration(minutes: 30)));
    if (!strong && !weak) continue;
    out.add({
      'sessionId': s['sessionId'],
      'startTime': s['startTime'],
      'endTime': s['endTime'],
      'energyKwh': s['energyKwh'],
      'kind': strong ? 'strong' : 'weak',
      'confidence': strong ? 'high' : 'low',
      'deltaMin': deltaMin.round(),
    });
  }
  out.sort((a, b) {
    final ka = a['kind'] == 'strong' ? 0 : 1;
    final kb = b['kind'] == 'strong' ? 0 : 1;
    final c = ka.compareTo(kb);
    if (c != 0) return c;
    return (a['deltaMin'] as int).compareTo(b['deltaMin'] as int);
  });
  return out.take(limit).toList();
}

/// 自动配对的最终选择：唯一强匹配才高置信，否则交人工确认。
Map<String, dynamic>? chooseMatch(List<Map<String, dynamic>> candidates) {
  if (candidates.isEmpty) return null;
  final best = Map<String, dynamic>.from(candidates.first);
  if (candidates.length > 1 || best['kind'] != 'strong') {
    best['confidence'] = 'low';
  } else {
    best['confidence'] = 'high';
  }
  return best;
}

double? unitPrice(dynamic amount, dynamic kwh) {
  // 与 Python `isinstance(amount, (int, float))` 一致：字符串数值不参与单价计算，
  // 避免 OCR 残留文本被静默折算成"真实单价"。
  if (amount is! num || kwh is! num) return null;
  final k = kwh.toDouble();
  if (k <= 0) return null;
  return _round(amount.toDouble() / k, 2);
}

(bool, String) sanityCheck(Map<String, dynamic> payment) {
  final amount = _num(payment['amount']);
  if (amount == null || amount <= 0) return (false, '金额无效');
  final kwh = _num(payment['energyKwh']);
  if (kwh != null && kwh > 0) {
    final price = amount / kwh;
    if (price < 0.2 || price > 5.0) {
      return (false, '单价异常（${price.toStringAsFixed(2)} 元/度）');
    }
  }
  final confidence = _num(payment['confidence']);
  if (confidence != null && confidence < 0.7) return (false, '模型置信度偏低');
  return (true, '');
}

String _dedupKey(Map<String, dynamic> record) {
  final orderNo = '${record['orderNo'] ?? ''}'.trim();
  if (orderNo.isNotEmpty) return 'no:${orderNo.toUpperCase()}';
  final timestamp = '${record['timestamp'] ?? ''}';
  final ts16 = timestamp.length >= 16 ? timestamp.substring(0, 16) : timestamp;
  final amount = _round(_num(record['amount']) ?? 0, 2);
  return 'ts:$ts16|$amount';
}

String _hex12() {
  final rng = math.Random.secure();
  return List.generate(12, (_) => rng.nextInt(16).toRadixString(16)).join();
}

List<Map<String, dynamic>> extractCharges(List<Map<String, dynamic>> records) {
  final seen = <String>{};
  final out = <Map<String, dynamic>>[];
  for (final r in records) {
    // 与 Python `record.get("merchant") or ""` 一致：缺失也回空串而非 null
    final merchant = '${r['merchant'] ?? ''}';
    final description = r['description'] == null ? null : '${r['description']}';
    final provider = detectProvider(merchant, description);
    if (provider == null) continue;
    final key = _dedupKey(r);
    if (!seen.add(key)) continue;
    final amount = _round(_num(r['amount']) ?? 0, 2);
    final channelRaw = r['channel'];
    final channel = channelRaw == null || '$channelRaw'.isEmpty
        ? 'other'
        : '$channelRaw';
    final orderNo = r['orderNo'];
    out.add({
      'recordId': _hex12(),
      'timestamp': '${r['timestamp'] ?? ''}',
      'amount': amount,
      'energyKwh': null,
      'provider': provider,
      'channel': channel,
      'merchant': merchant,
      'stationName': (description == null || description.isEmpty)
          ? null
          : description,
      'unitPrice': null,
      'orderNo': orderNo,
    });
  }
  out.sort((a, b) => '${b['timestamp']}'.compareTo('${a['timestamp']}'));
  return out;
}

Map<String, dynamic> buildSummary(
  List<Map<String, dynamic>> charges, {
  int months = 6,
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  var startYm = '';
  if (months > 0) {
    var total = current.year * 12 + (current.month - 1) - (months - 1);
    final y = total ~/ 12;
    final m = total % 12 + 1;
    startYm = '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}';
  }
  final filtered = <Map<String, dynamic>>[];
  for (final c in charges) {
    final ts = '${c['timestamp'] ?? ''}';
    if (months > 0 &&
        ts.length >= 7 &&
        ts.substring(0, 7).compareTo(startYm) < 0) {
      continue;
    }
    filtered.add(c);
  }
  if (filtered.isEmpty) {
    return {
      'totalAmount': 0.0,
      'totalEnergyKwh': null,
      'totalCount': 0,
      'avgUnitPrice': null,
      'windowMonths': months,
      'monthly': <Map<String, dynamic>>[],
      'byProvider': <Map<String, dynamic>>[],
    };
  }
  var totalAmount = 0.0;
  var totalEnergy = 0.0;
  final monthly = <String, Map<String, dynamic>>{};
  final byProvider = <String, Map<String, dynamic>>{};
  for (final c in filtered) {
    final amount = _num(c['amount']) ?? 0.0;
    final energy = _num(c['energyKwh']);
    final ts = '${c['timestamp'] ?? ''}';
    final ym = ts.length >= 7 ? ts.substring(0, 7) : ts;
    totalAmount += amount;
    if (energy != null && energy != 0) totalEnergy += energy;
    final mb = monthly.putIfAbsent(
      ym,
      () => {
        'month': ym,
        'amount': 0.0,
        '_energy': 0.0,
        '_energyCount': 0,
        'count': 0,
      },
    );
    mb['amount'] = (mb['amount'] as double) + amount;
    mb['count'] = (mb['count'] as int) + 1;
    // 与 Python `if energy:` 一致：0 与 null 都不计电量（避免 0.0 冒充有效电量）
    if (energy != null && energy != 0) {
      mb['_energy'] = (mb['_energy'] as double) + energy;
      mb['_energyCount'] = (mb['_energyCount'] as int) + 1;
    }
    final provider = '${c['provider'] ?? 'other'}';
    final pb = byProvider.putIfAbsent(
      provider,
      () => {
        'provider': provider,
        'amount': 0.0,
        '_energy': 0.0,
        '_energyCount': 0,
        'count': 0,
      },
    );
    pb['amount'] = (pb['amount'] as double) + amount;
    pb['count'] = (pb['count'] as int) + 1;
    if (energy != null && energy != 0) {
      pb['_energy'] = (pb['_energy'] as double) + energy;
      pb['_energyCount'] = (pb['_energyCount'] as int) + 1;
    }
  }
  final monthlyOut = monthly.values.map((b) {
    final count = b['_energyCount'] as int;
    return <String, dynamic>{
      'month': b['month'],
      'amount': _round(b['amount'] as double, 2),
      'energyKwh': count > 0 ? _round(b['_energy'] as double, 2) : null,
      'count': b['count'],
    };
  }).toList()..sort((a, b) => '${b['month']}'.compareTo('${a['month']}'));
  final byProviderOut =
      byProvider.values.map((b) {
        final count = b['_energyCount'] as int;
        return <String, dynamic>{
          'provider': b['provider'],
          'amount': _round(b['amount'] as double, 2),
          'energyKwh': count > 0 ? _round(b['_energy'] as double, 2) : null,
          'count': b['count'],
        };
      }).toList()..sort(
        (a, b) => (b['amount'] as double).compareTo(a['amount'] as double),
      );
  return {
    'totalAmount': _round(totalAmount, 2),
    'totalEnergyKwh': totalEnergy != 0 ? _round(totalEnergy, 2) : null,
    'totalCount': filtered.length,
    'avgUnitPrice': totalEnergy != 0
        ? _round(totalAmount / totalEnergy, 2)
        : null,
    'windowMonths': months,
    'monthly': monthlyOut
        .take(months > 0 ? months : monthlyOut.length)
        .toList(),
    'byProvider': byProviderOut,
  };
}

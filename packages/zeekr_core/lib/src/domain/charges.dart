import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

import '../errors.dart';
import '../gateway/client_base.dart';
import '../numeric.dart';
import '../store/sqlite_store.dart';
import 'bills.dart';

double _round(num v, int digits) => roundHalfEven(v, digits);

double? _num(dynamic v) => finiteNumber(v);

String _monthLabel(String ym) {
  final parts = ym.split('-');
  return '${parts[0]}年${int.parse(parts[1])}月';
}

String _ym(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

/// 充电消费：流水同步/月度汇总/金额补录与配对。金额只来自 OCR 提交或手工录入，绝不编造。
class ChargesService {
  ChargesService(this.client, this.store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final ZeekrClient client;
  final SqliteStore store;
  final DateTime Function() _clock;

  static const syncMinInterval = Duration(seconds: 10);
  static final _monthRe = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');
  DateTime? _lastSyncAt;
  final math.Random _random = math.Random.secure();

  String _resolveMonth(String? yearMonth) {
    if (yearMonth == null ||
        yearMonth.isEmpty ||
        yearMonth == 'currentMonth' ||
        yearMonth == 'current') {
      return _ym(_clock());
    }
    if (!_monthRe.hasMatch(yearMonth)) {
      throw ArgumentError('yearMonth 格式应为 YYYY-MM');
    }
    return yearMonth;
  }

  void _assertWritable() {
    if (client.isMock) {
      throw StateError('当前是模拟数据模式，没有真实充电流水可配对。切到真实数据源后再试。');
    }
  }

  Future<List<Map<String, dynamic>>> _mockSessions(String ym) async {
    final raw = await client.getChargeSessions();
    final rows =
        raw.where((r) => '${r['startTime'] ?? ''}'.startsWith(ym)).toList()
          ..sort(
            (a, b) =>
                '${b['startTime'] ?? ''}'.compareTo('${a['startTime'] ?? ''}'),
          );
    return rows
        .map(
          (r) => <String, dynamic>{
            'sessionId': r['sessionId'],
            'source': (r['source'] as String?)?.isNotEmpty == true
                ? r['source']
                : 'zeekr',
            'startTime': r['startTime'],
            'endTime': r['endTime'],
            'durationMin': r['durationMin'],
            'energyKwh': r['energyKwh'],
            'chargeType': r['chargeType'],
            'stationName': r['stationName'],
            'amount': r['amount'],
            'amountSource': r['amountSource'],
          },
        )
        .toList();
  }

  Future<List<Map<String, dynamic>>> _mockMonthRows() async {
    final rows = await client.getChargeSessions();
    final buckets = <String, Map<String, dynamic>>{};
    for (final r in rows) {
      final start = '${r['startTime'] ?? ''}';
      final ym = start.length >= 7 ? start.substring(0, 7) : '';
      if (ym.isEmpty) continue;
      final item = buckets.putIfAbsent(
        ym,
        () => <String, dynamic>{
          'yearMonth': ym,
          'count': 0,
          'kwh': 0.0,
          'minutes': 0.0,
          'amount': 0.0,
          'amountCount': 0,
          'dcCount': 0,
          'acCount': 0,
        },
      );
      item['count'] = (item['count'] as int) + 1;
      final kwh = _num(r['energyKwh']);
      if (kwh != null) item['kwh'] = (item['kwh'] as double) + kwh;
      final minutes = _num(r['durationMin']);
      if (minutes != null) {
        item['minutes'] = (item['minutes'] as double) + minutes;
      }
      if (r['chargeType'] == 'dc') {
        item['dcCount'] = (item['dcCount'] as int) + 1;
      } else if (r['chargeType'] == 'ac') {
        item['acCount'] = (item['acCount'] as int) + 1;
      }
    }
    final keys = buckets.keys.toList()..sort((a, b) => b.compareTo(a));
    return keys.map((ym) {
      final item = buckets[ym]!;
      item['kwh'] = _round(item['kwh'] as double, 1);
      item['minutes'] = _round(item['minutes'] as double, 0).toInt();
      final count = item['count'] as int;
      item['avgMinutes'] = count > 0
          ? _round((item['minutes'] as int) / count, 0).toInt()
          : null;
      return item;
    }).toList();
  }

  /// 同步官方充电流水（幂等）：10s 冷却，先占位再请求，mock 不落库。
  Future<Map<String, dynamic>> syncSessions() async {
    final now = _clock();
    final last = _lastSyncAt;
    if (last != null && now.difference(last) < syncMinInterval) {
      throw StateError('同步过于频繁，请 ${syncMinInterval.inSeconds} 秒后再试');
    }
    _lastSyncAt = now;
    List<Map<String, dynamic>> sessions;
    try {
      sessions = await client.getChargeSessions();
    } catch (e) {
      final message = '$e';
      if (message.contains('079021') ||
          message.contains('401') ||
          message.contains('登录')) {
        throw const ZeekrAuthError('登录状态已失效，请重新登录后再同步');
      }
      rethrow;
    }
    if (client.isMock) {
      return {
        'data': {
          'fetched': sessions.length,
          'inserted': 0,
          'updated': 0,
          'total': sessions.length,
          'persisted': false,
        },
      };
    }
    final result = store.saveSessions(sessions);
    return {
      'data': {
        'fetched': sessions.length,
        'inserted': result['inserted'] ?? 0,
        'updated': result['updated'] ?? 0,
        'total': store.countSessions(),
        'persisted': true,
      },
    };
  }

  /// 只读本地库（mock 现算不落库）的月度流水汇总。
  Future<Map<String, dynamic>> getSessions({String? yearMonth}) async {
    final ym = _resolveMonth(yearMonth);
    final rows = client.isMock
        ? await _mockSessions(ym)
        : store.listSessions(yearMonth: ym);
    final data = _summarizeMonth(ym, rows);
    if (client.isMock) {
      data['pendingPayments'] = 0;
      data['unmatchedPayments'] = 0;
    } else {
      final counts = store.paymentCounts(yearMonth: ym);
      data['pendingPayments'] = counts['pending'] ?? 0;
      data['unmatchedPayments'] = counts['unmatched'] ?? 0;
    }
    return {'data': data};
  }

  /// 充电流水分页：汇总仍按整月全部流水计算，`records` 只返回当前页。
  ///
  /// 列表页一次只把一页流水交给 UI，避免几百条流水撑爆首屏；
  /// 汇总数字（总电量/金额/笔数）不能按当前页算，否则翻页会变。
  Future<Map<String, dynamic>> getSessionsPage({
    String? yearMonth,
    int limit = 20,
    int offset = 0,
  }) async {
    if (limit < 1 || limit > 200) {
      throw ArgumentError('limit 取值范围为 1–200');
    }
    if (offset < 0) throw ArgumentError('offset 不能为负数');
    final ym = _resolveMonth(yearMonth);
    final rows = client.isMock
        ? await _mockSessions(ym)
        : store.listSessions(yearMonth: ym, limit: 100000);
    final data = _summarizeMonth(ym, rows);
    final allRecords = (data['records'] as List).cast<Map<String, dynamic>>();
    final total = allRecords.length;
    final page = offset >= total
        ? <Map<String, dynamic>>[]
        : allRecords.sublist(offset, math.min(total, offset + limit));
    data['records'] = page;
    data['totalCount'] = total;
    data['pageSize'] = limit;
    data['offset'] = offset;
    data['loaded'] = page.length;
    data['hasMore'] = offset + page.length < total;
    if (client.isMock) {
      data['pendingPayments'] = 0;
      data['unmatchedPayments'] = 0;
    } else {
      final counts = store.paymentCounts(yearMonth: ym);
      data['pendingPayments'] = counts['pending'] ?? 0;
      data['unmatchedPayments'] = counts['unmatched'] ?? 0;
    }
    return {'data': data};
  }

  Map<String, dynamic> _summarizeMonth(
    String ym,
    List<Map<String, dynamic>> rows,
  ) {
    var totalKwh = 0.0;
    var totalMinutes = 0.0;
    var dcCount = 0;
    var dcKwh = 0.0;
    var acCount = 0;
    var acKwh = 0.0;
    var amountTotal = 0.0;
    var amountCount = 0;
    var pricedKwh = 0.0;
    var pricedMissingKwh = 0;
    var unpricedKwh = 0.0;
    var estimatedTotal = 0.0;
    var estimatedCount = 0;
    var powerKwh = 0.0;
    var powerMinutes = 0.0;
    final records = <Map<String, dynamic>>[];
    for (final row in rows) {
      final kwh = _num(row['energyKwh']);
      final minutes = _num(row['durationMin']);
      if (kwh != null) totalKwh += kwh;
      if (minutes != null) {
        totalMinutes += minutes;
        if (kwh != null) {
          powerKwh += kwh;
          powerMinutes += minutes;
        }
      }
      final type = row['chargeType'];
      if (type == 'dc') {
        dcCount++;
        dcKwh += kwh ?? 0;
      } else if (type == 'ac') {
        acCount++;
        acKwh += kwh ?? 0;
      }
      final amount = _num(row['amount']);
      final source = row['amountSource'];
      final hasSource = source is String && source.isNotEmpty;
      if (amount != null && hasSource) {
        if (source == 'estimate') {
          estimatedTotal += amount;
          estimatedCount++;
        } else {
          amountTotal += amount;
          amountCount++;
          if (kwh != null) {
            pricedKwh += kwh;
          } else {
            pricedMissingKwh++;
          }
        }
      } else if (kwh != null) {
        unpricedKwh += kwh;
      }
      final record = Map<String, dynamic>.from(row);
      record['chargeTypeName'] = type == 'dc'
          ? '直流'
          : (type == 'ac' ? '交流' : '未知');
      record['unitPrice'] =
          amount != null && source != 'estimate' && kwh != null && kwh > 0
          ? _round(amount / kwh, 2)
          : null;
      records.add(record);
    }
    final count = rows.length;
    return {
      'yearMonth': ym,
      'label': _monthLabel(ym),
      'count': count,
      'totalKwh': _round(totalKwh, 1),
      'dcCount': dcCount,
      'dcKwh': _round(dcKwh, 1),
      'acCount': acCount,
      'acKwh': _round(acKwh, 1),
      'totalMinutes': _round(totalMinutes, 0),
      'avgKwh': count > 0 ? _round(totalKwh / count, 1) : 0.0,
      'avgMinutes': count > 0 ? _round(totalMinutes / count, 0) : 0.0,
      'avgPowerKw': powerMinutes > 0
          ? _round(powerKwh / (powerMinutes / 60), 1)
          : null,
      'amountTotal': amountCount > 0 ? _round(amountTotal, 2) : null,
      'amountCount': amountCount,
      'pricedKwh': _round(pricedKwh, 1),
      'unitPrice': pricedKwh > 0 && pricedMissingKwh == 0
          ? _round(amountTotal / pricedKwh, 2)
          : null,
      'unpricedCount': count - amountCount - estimatedCount,
      'unpricedKwh': _round(unpricedKwh, 1),
      'estimatedTotal': estimatedCount > 0 ? _round(estimatedTotal, 2) : null,
      'estimatedCount': estimatedCount,
      'records': records,
    };
  }

  /// 可查月份清单（当月对外叫 currentMonth；没有流水的月份不补 avgMinutes=0）。
  Future<Map<String, dynamic>> getMonths() async {
    final rows = client.isMock ? await _mockMonthRows() : store.sessionMonths();
    final current = _ym(_clock());
    final months = <Map<String, dynamic>>[];
    var seenCurrent = false;
    for (final row in rows) {
      final ym = '${row['yearMonth'] ?? ''}';
      final item = <String, dynamic>{
        'yearMonth': ym,
        'label': _monthLabel(ym),
        'count': row['count'] ?? 0,
        'kwh': row['kwh'] ?? 0.0,
        'avgMinutes': row['avgMinutes'],
        'amount': row['amount'] ?? 0.0,
        'amountCount': row['amountCount'] ?? 0,
        'dcCount': row['dcCount'] ?? 0,
        'acCount': row['acCount'] ?? 0,
      };
      if (ym == current) {
        item['yearMonth'] = 'currentMonth';
        item['label'] = '本月';
        seenCurrent = true;
      }
      months.add(item);
    }
    if (!seenCurrent) {
      months.insert(0, {
        'yearMonth': 'currentMonth',
        'label': '本月',
        'count': 0,
        'kwh': 0.0,
        'avgMinutes': null,
        'amount': 0.0,
        'amountCount': 0,
        'dcCount': 0,
        'acCount': 0,
      });
    }
    var totalKwh = 0.0;
    var totalCount = 0;
    var totalAmount = 0.0;
    for (final m in months) {
      totalKwh += _num(m['kwh']) ?? 0;
      totalCount += (m['count'] as num?)?.toInt() ?? 0;
      totalAmount += _num(m['amount']) ?? 0;
    }
    return {
      'data': {
        'months': months,
        'totalCount': totalCount,
        'totalKwh': _round(totalKwh, 1),
        'totalAmount': _round(totalAmount, 2),
        'hasData': rows.isNotEmpty,
      },
    };
  }

  String _randomHex12() {
    final b = StringBuffer();
    for (var i = 0; i < 12; i++) {
      b.write(_random.nextInt(16).toRadixString(16));
    }
    return b.toString();
  }

  String _makePaymentId(
    String imageSha,
    double amount,
    String? paidAt,
    String? orderTail,
  ) {
    final stamp = paidAt != null ? parseBillTime(paidAt) : null;
    final canonical = stamp != null ? formatBillMinute(stamp) : (paidAt ?? '');
    final raw =
        '$imageSha|${amount.toStringAsFixed(2)}|$canonical|${orderTail ?? ''}';
    return sha256.convert(utf8.encode(raw)).toString().substring(0, 16);
  }

  String? _rowPaidAt(Map<String, dynamic> row) {
    for (final key in ['startAt', 'paidAt', 'endAt']) {
      final value = row[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  Map<String, dynamic> _persistPayments(
    List<dynamic> rows,
    String imageSha,
    String source,
  ) {
    final sessions = store.listSessions(limit: 5000);
    final pairs = <(Map<String, dynamic>, Map<String, dynamic>)>[];
    var invalid = 0;
    for (final raw in rows) {
      if (raw is! Map) {
        invalid++;
        continue;
      }
      final row = Map<String, dynamic>.from(raw);
      final amount = _num(row['amount']);
      if (amount == null || amount <= 0) {
        invalid++;
        continue;
      }
      final paidAt = _rowPaidAt(row);
      final Object? tailCandidate = row['orderNoTail4'];
      // Python 用 `or`：空串要回退到 orderTail（?? 只挡 null）。
      final tailRaw = tailCandidate != null && '$tailCandidate'.isNotEmpty
          ? tailCandidate
          : row['orderTail'];
      final tail = tailRaw == null ? null : '$tailRaw';
      final paymentId =
          (row['paymentId'] is String &&
              (row['paymentId'] as String).isNotEmpty)
          ? row['paymentId'] as String
          : _makePaymentId(imageSha, amount, paidAt, tail);
      final payment = <String, dynamic>{
        'paymentId': paymentId,
        'source': source,
        'paidAt': paidAt,
        'amount': amount,
        'energyKwh': row['energyKwh'],
        'stationName': row['stationName'],
        'orderTail': tail,
        'confidence': row['confidence'],
        'status': 'pending',
        'imageSha': imageSha.isEmpty ? null : imageSha,
      };
      pairs.add((payment, row));
    }
    final saved = store.savePayments(pairs.map((e) => e.$1).toList());
    var linked = 0;
    var pending = 0;
    var unmatched = 0;
    for (final (payment, row) in pairs) {
      final id = payment['paymentId'] as String;
      if (store.paymentStatus(id) == 'matched') {
        linked++;
        continue;
      }
      final target = row['sessionId'];
      if (target is String && target.isNotEmpty) {
        try {
          store.linkPayment(target, id, kind: 'manual', confidence: 'high');
          linked++;
        } on StoreNotFound {
          unmatched++;
          store.setPaymentStatus(id, 'unmatched', note: '指定的充电流水已不存在');
        }
        continue;
      }
      final best = chooseMatch(
        candidateMatches({
          'paidAt': payment['paidAt'],
          'energyKwh': payment['energyKwh'],
        }, sessions),
      );
      if (best == null) {
        store.setPaymentStatus(id, 'unmatched', note: '没有时间窗内的充电流水');
        unmatched++;
      } else if (best['confidence'] == 'high') {
        store.linkPayment(
          best['sessionId'] as String,
          id,
          kind: '${best['kind']}',
          confidence: 'high',
        );
        linked++;
      } else {
        store.setPaymentStatus(id, 'pending', note: '存在多条候选，需人工确认');
        pending++;
      }
    }
    return {
      'inserted': saved['inserted'] ?? 0,
      'skipped': saved['skipped'] ?? 0,
      'invalid': invalid,
      'linked': linked,
      'pending': pending,
      'unmatched': unmatched,
    };
  }

  /// 提交人工确认过的 OCR 识别行（幂等；不调用模型、不改金额）。
  Future<Map<String, dynamic>> commitReceipts({
    required List<dynamic> rows,
    String imageSha8 = '',
  }) async {
    _assertWritable();
    if (rows.isEmpty) throw ArgumentError('rows 不能为空');
    return {'data': _persistPayments(rows, imageSha8, 'ocr')};
  }

  /// 手工补录一笔（金额 / 电量 / 站点 / 时间）。
  Future<Map<String, dynamic>> addManualPayment(
    Map<String, dynamic> payload,
  ) async {
    _assertWritable();
    final amount = _num(payload['amount']);
    if (amount == null || amount <= 0) throw ArgumentError('amount 必须是正数');
    final paidAt = payload['paidAt'];
    if (paidAt is! String || parseBillTime(paidAt) == null) {
      throw ArgumentError('paidAt 格式应为 YYYY-MM-DD HH:mm');
    }
    final row = <String, dynamic>{
      'paymentId': 'manual:${_randomHex12()}',
      'amount': amount,
      'energyKwh': payload['energyKwh'],
      'stationName': payload['stationName'],
      'startAt': paidAt,
      'sessionId': payload['sessionId'],
      'confidence': 1.0,
    };
    return {
      'data': _persistPayments([row], '', 'manual'),
    };
  }

  /// 金额证据列表；未配对的附候选流水。
  Future<Map<String, dynamic>> listPayments({String? status}) async {
    if (status != null &&
        status != 'pending' &&
        status != 'unmatched' &&
        status != 'matched') {
      throw ArgumentError('status 只能为 pending / unmatched / matched');
    }
    if (client.isMock) {
      return {
        'data': {
          'payments': <Map<String, dynamic>>[],
          'counts': <String, int>{},
        },
      };
    }
    final payments = store.listPayments(status: status);
    final sessions = store.listSessions(limit: 5000);
    for (final item in payments) {
      if (item['status'] != 'matched') {
        item['candidates'] = candidateMatches({
          'paidAt': item['paidAt'],
          'energyKwh': item['energyKwh'],
        }, sessions);
      }
    }
    return {
      'data': {'payments': payments, 'counts': store.paymentCounts()},
    };
  }

  /// 手工指定某笔支付属于哪次充电。
  Future<Map<String, dynamic>> linkPayment(
    String paymentId,
    String sessionId,
  ) async {
    _assertWritable();
    if (sessionId.isEmpty) throw ArgumentError('sessionId 不能为空');
    try {
      store.linkPayment(
        sessionId,
        paymentId,
        kind: 'manual',
        confidence: 'high',
      );
    } on StoreNotFound {
      throw StoreNotFound('支付记录或充电流水不存在');
    }
    return {
      'data': {'sessionId': sessionId, 'paymentId': paymentId},
    };
  }

  /// 解绑：金额退回待确认，session 的金额清空（不删任何证据）。
  Future<Map<String, dynamic>> unlinkPayment(String paymentId) async {
    _assertWritable();
    final sessionId = store.sessionForPayment(paymentId);
    if (sessionId == null) throw StoreNotFound('这笔支付当前没有绑定充电记录');
    store.unlinkSession(sessionId);
    return {
      'data': {'sessionId': sessionId},
    };
  }

  Future<Map<String, dynamic>> getSummary({int months = 6}) async {
    if (months < 1 || months > 60) throw ArgumentError('months 取值范围为 1–60');
    final charges = store.listCharges(limit: 100000);
    final summary = buildSummary(charges, months: months, now: _clock());
    final byProvider = summary['byProvider'];
    if (byProvider is List) {
      for (final item in byProvider) {
        if (item is Map) {
          item['providerName'] = providerName(item['provider'] as String?);
        }
      }
    }
    return {'data': summary};
  }

  Future<Map<String, dynamic>> getRecords({int limit = 50, int? months}) async {
    if (limit < 1 || limit > 2000) throw ArgumentError('limit 取值范围为 1–2000');
    final charges = store.listCharges(limit: limit, months: months);
    for (final c in charges) {
      c['providerName'] = providerName(c['provider'] as String?);
    }
    return {'data': charges};
  }
}

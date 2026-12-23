import 'dart:math' as math;

import 'package:zeekr_core/app_state.dart'
    show
        GatewayErrorCodes,
        ZeekrAuthError,
        ZeekrClient,
        candidateMatches,
        chooseMatch,
        finiteNumber,
        formatBillMinute,
        parseBillTime,
        roundHalfEven;

import 'charges_ledger_base.dart';

double _round(num v, int digits) => roundHalfEven(v, digits);
double? _num(dynamic v) => finiteNumber(v);

String _monthLabel(String ym) {
  final parts = ym.split('-');
  return '${parts[0]}年${int.parse(parts[1])}月';
}

String _ym(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

/// Web：不引入 sqlite3 / FFI。
///
/// 线路仍是真实接口（`getChargeSessions`），但充电账本只存在内存里：
/// 刷新页面后补录的金额/流水缓存会丢，重新同步即可拿回官方流水。
/// 所有汇总口径与核心 `ChargesService` 保持一致，只是不落盘。
Future<ChargesLedger?> openChargesLedger(ZeekrClient client) async =>
    _WebChargesLedger(client);

class _WebChargesLedger implements ChargesLedger {
  _WebChargesLedger(this._client, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final ZeekrClient _client;
  final DateTime Function() _clock;
  final List<Map<String, dynamic>> _sessions = <Map<String, dynamic>>[];
  final Map<String, Map<String, dynamic>> _payments =
      <String, Map<String, dynamic>>{};
  final Map<String, String> _matchBySession = <String, String>{};
  final Map<String, String> _sessionByPayment = <String, String>{};
  final List<String> _paymentOrder = <String>[];
  DateTime? _lastSyncAt;
  bool _loaded = false;
  int _idSeq = 0;

  static const Duration _syncMinInterval = Duration(seconds: 10);
  static final RegExp _monthRe = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');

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

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    final rows = await _client.getChargeSessions();
    _sessions
      ..clear()
      ..addAll(rows.map(_normalizeSession));
    _loaded = true;
  }

  Map<String, dynamic> _normalizeSession(Map<String, dynamic> raw) {
    final row = Map<String, dynamic>.from(raw);
    row.putIfAbsent(
      'source',
      () => (row['source'] as String?)?.isNotEmpty == true
          ? row['source']
          : 'zeekr',
    );
    row.putIfAbsent('stationName', () => null);
    row.putIfAbsent('amount', () => null);
    row.putIfAbsent('amountSource', () => null);
    return row;
  }

  void _dropSessionMatch(String sessionId) {
    final paymentId = _matchBySession.remove(sessionId);
    if (paymentId == null) return;
    _sessionByPayment.remove(paymentId);
    final payment = _payments[paymentId];
    if (payment != null) {
      payment['status'] = 'pending';
      payment['sessionId'] = null;
    }
    final session = _findSession(sessionId);
    if (session != null) {
      session['amount'] = null;
      session['amountSource'] = null;
    }
  }

  Map<String, dynamic>? _findSession(String sessionId) {
    for (final session in _sessions) {
      if (session['sessionId'] == sessionId) return session;
    }
    return null;
  }

  void _applyPaymentToSession(
    Map<String, dynamic> payment,
    String sessionId, {
    String? note,
  }) {
    final session = _findSession(sessionId);
    if (session == null) return;
    // 一个 session 只能挂一笔支付：旧的那笔由 _dropSessionMatch 退回 pending。
    _dropSessionMatch(sessionId);
    final oldSession = _sessionByPayment[payment['paymentId'] as String];
    if (oldSession != null && oldSession != sessionId) {
      _dropSessionMatch(oldSession);
    }
    _matchBySession[sessionId] = payment['paymentId'] as String;
    _sessionByPayment[payment['paymentId'] as String] = sessionId;
    payment['status'] = 'matched';
    payment['sessionId'] = sessionId;
    if (note != null) payment['note'] = note;
    session['amount'] = payment['amount'];
    session['amountSource'] = payment['source'];
    final station = payment['stationName'];
    if (session['stationName'] == null &&
        station is String &&
        station.isNotEmpty) {
      session['stationName'] = station;
    }
  }

  @override
  Future<Map<String, dynamic>> syncSessions() async {
    final now = _clock();
    final last = _lastSyncAt;
    if (last != null && now.difference(last) < _syncMinInterval) {
      throw StateError('同步过于频繁，请 ${_syncMinInterval.inSeconds} 秒后再试');
    }
    _lastSyncAt = now;
    List<Map<String, dynamic>> rows;
    try {
      rows = await _client.getChargeSessions();
    } catch (e) {
      final message = '$e';
      if (message.contains(GatewayErrorCodes.loggedInElsewhere) ||
          message.contains('401') ||
          message.contains('登录')) {
        throw const ZeekrAuthError('登录状态已失效，请重新登录后再同步');
      }
      rethrow;
    }
    final previous = <String, Map<String, dynamic>>{
      for (final s in _sessions) '${s['sessionId']}': s,
    };
    var inserted = 0;
    final next = <Map<String, dynamic>>[];
    for (final raw in rows) {
      final row = _normalizeSession(raw);
      final id = '${row['sessionId']}';
      final old = previous[id];
      if (old == null) {
        inserted++;
      } else {
        // 保留本会话里人工配对的金额，不被重新同步覆盖掉。
        row['amount'] = old['amount'];
        row['amountSource'] = old['amountSource'];
        if (row['stationName'] == null) row['stationName'] = old['stationName'];
      }
      next.add(row);
    }
    _sessions
      ..clear()
      ..addAll(next);
    _loaded = true;
    return {
      'data': {
        'fetched': rows.length,
        'inserted': inserted,
        'updated': rows.length - inserted,
        'total': rows.length,
        'persisted': false,
      },
    };
  }

  @override
  Future<Map<String, dynamic>> getSessions({String? yearMonth}) async {
    await _ensureLoaded();
    final ym = _resolveMonth(yearMonth);
    final rows = _monthRows(ym);
    final data = _summarizeMonth(ym, rows);
    final counts = _paymentCounts(ym);
    data['pendingPayments'] = counts['pending'] ?? 0;
    data['unmatchedPayments'] = counts['unmatched'] ?? 0;
    return {'data': data};
  }

  @override
  Future<Map<String, dynamic>> getSessionsPage({
    String? yearMonth,
    int limit = 20,
    int offset = 0,
  }) async {
    if (limit < 1 || limit > 200) {
      throw ArgumentError('limit 取值范围为 1–200');
    }
    if (offset < 0) throw ArgumentError('offset 不能为负数');
    await _ensureLoaded();
    final ym = _resolveMonth(yearMonth);
    final rows = _monthRows(ym);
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
    final counts = _paymentCounts(ym);
    data['pendingPayments'] = counts['pending'] ?? 0;
    data['unmatchedPayments'] = counts['unmatched'] ?? 0;
    return {'data': data};
  }

  List<Map<String, dynamic>> _monthRows(String ym) {
    final rows =
        _sessions
            .where((r) => '${r['startTime'] ?? ''}'.startsWith(ym))
            .toList()
          ..sort(
            (a, b) =>
                '${b['startTime'] ?? ''}'.compareTo('${a['startTime'] ?? ''}'),
          );
    return rows;
  }

  Map<String, int> _paymentCounts(String? ym) {
    final counts = <String, int>{};
    for (final p in _payments.values) {
      if (ym != null) {
        final paidAt = p['paidAt'];
        if (paidAt is! String || !paidAt.startsWith(ym)) continue;
      }
      final status = '${p['status'] ?? 'pending'}';
      counts[status] = (counts[status] ?? 0) + 1;
    }
    return counts;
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

  @override
  Future<Map<String, dynamic>> getMonths() async {
    await _ensureLoaded();
    final buckets = <String, Map<String, dynamic>>{};
    for (final r in _sessions) {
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
      final amount = _num(r['amount']);
      if (amount != null && r['amountSource'] is String) {
        item['amount'] = (item['amount'] as double) + amount;
        item['amountCount'] = (item['amountCount'] as int) + 1;
      }
      if (r['chargeType'] == 'dc') {
        item['dcCount'] = (item['dcCount'] as int) + 1;
      } else if (r['chargeType'] == 'ac') {
        item['acCount'] = (item['acCount'] as int) + 1;
      }
    }
    final keys = buckets.keys.toList()..sort((a, b) => b.compareTo(a));
    final current = _ym(_clock());
    final months = <Map<String, dynamic>>[];
    var seenCurrent = false;
    for (final ym in keys) {
      final item = buckets[ym]!;
      final count = item['count'] as int;
      final rounded = <String, dynamic>{
        'yearMonth': ym,
        'label': _monthLabel(ym),
        'count': count,
        'kwh': _round(item['kwh'] as double, 1),
        'avgMinutes': count > 0
            ? _round((item['minutes'] as num) / count, 0).toInt()
            : null,
        'amount': _round(item['amount'] as double, 2),
        'amountCount': item['amountCount'] ?? 0,
        'dcCount': item['dcCount'] ?? 0,
        'acCount': item['acCount'] ?? 0,
      };
      if (ym == current) {
        rounded['yearMonth'] = 'currentMonth';
        rounded['label'] = '本月';
        seenCurrent = true;
      }
      months.add(rounded);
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
        'hasData': _sessions.isNotEmpty,
      },
    };
  }

  @override
  Future<Map<String, dynamic>> listPayments() async {
    final payments =
        _paymentOrder
            .map((id) => _payments[id])
            .whereType<Map<String, dynamic>>()
            .map((p) => Map<String, dynamic>.from(p))
            .toList()
          ..sort((a, b) {
            final at = '${a['paidAt'] ?? ''}';
            final bt = '${b['paidAt'] ?? ''}';
            return bt.compareTo(at);
          });
    for (final item in payments) {
      if (item['status'] != 'matched') {
        item['candidates'] = candidateMatches({
          'paidAt': item['paidAt'],
          'energyKwh': item['energyKwh'],
        }, _sessions);
      }
    }
    return {
      'data': {'payments': payments, 'counts': _paymentCounts(null)},
    };
  }

  String? _rowPaidAt(Map<String, dynamic> row) {
    for (final key in const ['startAt', 'paidAt', 'endAt']) {
      final value = row[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  String _paymentId(
    String imageSha,
    double amount,
    String? paidAt,
    String? tail,
  ) {
    final stamp = paidAt != null ? parseBillTime(paidAt) : null;
    final canonical = stamp != null ? formatBillMinute(stamp) : (paidAt ?? '');
    return 'web:$imageSha:${amount.toStringAsFixed(2)}:$canonical:${tail ?? ''}';
  }

  Map<String, dynamic> _persistPayments(
    List<dynamic> rows,
    String imageSha,
    String source,
  ) {
    var invalid = 0;
    var inserted = 0;
    var skipped = 0;
    final pairs = <(Map<String, dynamic>, Map<String, dynamic>)>[];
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
      final tailCandidate = row['orderNoTail4'];
      final tailRaw = tailCandidate != null && '$tailCandidate'.isNotEmpty
          ? tailCandidate
          : row['orderTail'];
      final tail = tailRaw == null ? null : '$tailRaw';
      final existingId = row['paymentId'];
      final paymentId = existingId is String && existingId.isNotEmpty
          ? existingId
          : _paymentId(imageSha, amount, paidAt, tail);
      final existed = _payments.containsKey(paymentId);
      if (!existed) {
        _payments[paymentId] = <String, dynamic>{
          'paymentId': paymentId,
          'source': source,
          'paidAt': paidAt,
          'amount': amount,
          'energyKwh': row['energyKwh'],
          'stationName': row['stationName'],
          'orderTail': tail,
          'confidence': row['confidence'],
          'status': 'pending',
          'note': null,
          'imageSha': imageSha.isEmpty ? null : imageSha,
          'sessionId': null,
        };
        _paymentOrder.add(paymentId);
        inserted++;
      } else {
        skipped++;
      }
      pairs.add((_payments[paymentId]!, row));
    }
    var linked = 0;
    var pending = 0;
    var unmatched = 0;
    for (final (payment, row) in pairs) {
      if (payment['status'] == 'matched') {
        continue;
      }
      final target = row['sessionId'];
      if (target is String && target.isNotEmpty) {
        if (_findSession(target) != null) {
          _applyPaymentToSession(payment, target, note: null);
          linked++;
        } else {
          payment['status'] = 'unmatched';
          payment['note'] = '指定的充电流水已不存在';
          unmatched++;
        }
        continue;
      }
      final best = chooseMatch(
        candidateMatches({
          'paidAt': payment['paidAt'],
          'energyKwh': payment['energyKwh'],
        }, _sessions),
      );
      if (best == null) {
        payment['status'] = 'unmatched';
        payment['note'] = '没有时间窗内的充电流水';
        unmatched++;
      } else if (best['confidence'] == 'high') {
        _applyPaymentToSession(payment, best['sessionId'] as String);
        linked++;
      } else {
        payment['status'] = 'pending';
        payment['note'] = '存在多条候选，需人工确认';
        pending++;
      }
    }
    return {
      'inserted': inserted,
      'skipped': skipped,
      'invalid': invalid,
      'linked': linked,
      'pending': pending,
      'unmatched': unmatched,
    };
  }

  @override
  Future<Map<String, dynamic>> commitReceipts(
    List<Map<String, dynamic>> rows, {
    String imageSha8 = '',
  }) async {
    if (rows.isEmpty) throw ArgumentError('rows 不能为空');
    return {'data': _persistPayments(rows, imageSha8, 'ocr')};
  }

  @override
  Future<Map<String, dynamic>> addManualPayment(
    Map<String, dynamic> payload,
  ) async {
    final amount = _num(payload['amount']);
    if (amount == null || amount <= 0) throw ArgumentError('amount 必须是正数');
    final paidAt = payload['paidAt'];
    if (paidAt is! String || parseBillTime(paidAt) == null) {
      throw ArgumentError('paidAt 格式应为 YYYY-MM-DD HH:mm');
    }
    final id = 'web-manual:${_clock().microsecondsSinceEpoch}:${_idSeq++}';
    final row = <String, dynamic>{
      'paymentId': id,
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

  @override
  Future<Map<String, dynamic>> linkPayment(
    String paymentId,
    String sessionId,
  ) async {
    if (sessionId.isEmpty) throw ArgumentError('sessionId 不能为空');
    final payment = _payments[paymentId];
    final session = _findSession(sessionId);
    if (payment == null || session == null) {
      throw StateError('支付记录或充电流水不存在');
    }
    _applyPaymentToSession(payment, sessionId);
    return {
      'data': {'sessionId': sessionId, 'paymentId': paymentId},
    };
  }

  @override
  Future<Map<String, dynamic>> unlinkPayment(String paymentId) async {
    final sessionId = _sessionByPayment[paymentId];
    if (sessionId == null) {
      throw StateError('这笔支付当前没有绑定充电记录');
    }
    _dropSessionMatch(sessionId);
    return {
      'data': {'sessionId': sessionId},
    };
  }

  @override
  void dispose() {}
}

/// 本机 SQLite 存储层：schema 与 Python `server/app/core/store.py` 同构。
///
/// 只落归一化后的业务数据；不存 VIN（`energy_daily` 的 vin 仅作本机行键）、
/// 不存上游原始报文。`isMock: true` 时所有写方法都是 no-op（演示数据不落库）。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:sqlite3/sqlite3.dart';

/// 存储层未找到记录（payment / session）。
class StoreNotFound implements Exception {
  StoreNotFound(this.message);
  final String message;
  @override
  String toString() => message;
}

class SqliteStore {
  SqliteStore(String path, {this.isMock = false, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      _db = _open(path) {
    _initSchema();
  }

  final Database _db;
  final bool isMock;
  final DateTime Function() _clock;

  static Database _open(String path) {
    if (path != ':memory:') {
      final parent = File(path).parent;
      if (!parent.existsSync()) parent.createSync(recursive: true);
    }
    return sqlite3.open(path);
  }

  void close() => _db.close();

  static const snapshotKeep = 2000;
  static const snapshotMinIntervalSec = 60;

  void _initSchema() {
    _db.execute('PRAGMA journal_mode=WAL');
    _db.execute('''
CREATE TABLE IF NOT EXISTS charge_records (
    record_id   TEXT PRIMARY KEY,
    timestamp   TEXT NOT NULL,
    amount      REAL NOT NULL,
    energy_kwh  REAL,
    provider    TEXT,
    channel     TEXT,
    merchant    TEXT,
    station     TEXT,
    unit_price  REAL,
    order_no    TEXT,
    created_at  TEXT DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_charge_ts ON charge_records(timestamp DESC);
CREATE INDEX IF NOT EXISTS idx_charge_provider ON charge_records(provider);
CREATE TABLE IF NOT EXISTS charge_sessions (
    session_id    TEXT PRIMARY KEY,
    source        TEXT NOT NULL DEFAULT 'zeekr',
    start_ts      TEXT NOT NULL,
    end_ts        TEXT,
    duration_min  REAL,
    energy_kwh    REAL,
    charge_type   TEXT,
    station_name  TEXT,
    amount        REAL,
    amount_source TEXT,
    updated_at    TEXT
);
CREATE INDEX IF NOT EXISTS idx_session_start ON charge_sessions(start_ts DESC);
CREATE TABLE IF NOT EXISTS charge_payments (
    payment_id   TEXT PRIMARY KEY,
    source       TEXT NOT NULL,
    paid_at      TEXT,
    amount       REAL NOT NULL,
    energy_kwh   REAL,
    station_name TEXT,
    order_tail   TEXT,
    confidence   REAL,
    status       TEXT NOT NULL,
    note         TEXT,
    image_sha    TEXT,
    created_at   TEXT
);
CREATE INDEX IF NOT EXISTS idx_payment_paid ON charge_payments(paid_at DESC);
CREATE INDEX IF NOT EXISTS idx_payment_status ON charge_payments(status);
CREATE TABLE IF NOT EXISTS charge_matches (
    session_id TEXT PRIMARY KEY,
    payment_id TEXT UNIQUE NOT NULL,
    kind       TEXT,
    confidence TEXT,
    matched_at TEXT
);
CREATE TABLE IF NOT EXISTS trips (
    trip_id     TEXT PRIMARY KEY,
    start_time  TEXT,
    end_time    TEXT,
    distance_km REAL,
    energy_kwh  REAL,
    avg_speed   REAL,
    max_speed   REAL,
    consumption REAL,
    start_place TEXT,
    end_place   TEXT,
    duration    REAL,
    created_at  TEXT DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_trip_start ON trips(start_time DESC);
CREATE TABLE IF NOT EXISTS snapshots (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    vin         TEXT NOT NULL,
    soc         REAL,
    range_km    REAL,
    odometer_km REAL,
    payload     TEXT,
    created_at  TEXT DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_snapshot_vin_time ON snapshots(vin, created_at DESC);
CREATE TABLE IF NOT EXISTS energy_daily (
    vin         TEXT NOT NULL,
    date        TEXT NOT NULL,
    distance_km REAL NOT NULL DEFAULT 0,
    energy_kwh  REAL NOT NULL DEFAULT 0,
    dynamic_kwh REAL,
    static_kwh  REAL,
    minutes     INTEGER NOT NULL DEFAULT 0,
    consumption REAL,
    updated_at  TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (vin, date)
);
CREATE TABLE IF NOT EXISTS geocode_cache (
    coord_key   TEXT PRIMARY KEY,
    address     TEXT NOT NULL,
    created_at  TEXT DEFAULT CURRENT_TIMESTAMP
);
''');
    // 老库补列（新库已含）。
    for (final ddl in [
      'ALTER TABLE energy_daily ADD COLUMN dynamic_kwh REAL',
      'ALTER TABLE energy_daily ADD COLUMN static_kwh REAL',
    ]) {
      try {
        _db.execute(ddl);
      } on SqliteException {
        // 列已存在。
      }
    }
  }

  String _now() => _fmt(_clock());

  static String _fmt(DateTime d) {
    String p(int n, [int w = 2]) => n.toString().padLeft(w, '0');
    return '${p(d.year, 4)}-${p(d.month)}-${p(d.day)} ${p(d.hour)}:${p(d.minute)}:${p(d.second)}';
  }

  static String _dateOnly(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static double _round(num v, [int digits = 0]) {
    final p = math.pow(10, digits);
    return (v * p).round() / p;
  }

  static double? _d(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse('$v');
  }

  int _changes() =>
      (_db.select('SELECT changes() AS c').first['c'] as num).toInt();

  // MARK: - 充电记录（历史遗留）

  int saveCharges(List<Map<String, dynamic>> charges) {
    if (isMock) return 0;
    if (charges.isEmpty) return 0;
    var inserted = 0;
    _db.execute('BEGIN');
    try {
      for (final c in charges) {
        _db.execute(
          'INSERT OR IGNORE INTO charge_records '
          '(record_id, timestamp, amount, energy_kwh, provider, channel, merchant, station, unit_price, order_no) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            c['recordId'],
            '${c['timestamp'] ?? ''}',
            _d(c['amount']) ?? 0.0,
            _d(c['energyKwh']),
            c['provider'],
            c['channel'],
            c['merchant'],
            c['stationName'],
            _d(c['unitPrice']),
            c['orderNo'],
          ],
        );
        inserted += _changes();
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    return inserted;
  }

  List<Map<String, dynamic>> listCharges({int limit = 100, int? months}) {
    var sql = 'SELECT * FROM charge_records';
    final params = <Object?>[];
    if (months != null && months != 0) {
      final cutoff = _dateOnly(_clock().subtract(Duration(days: months * 31)));
      sql += ' WHERE timestamp >= ?';
      params.add(cutoff);
    }
    sql += ' ORDER BY timestamp DESC LIMIT ?';
    params.add(limit);
    return _db
        .select(sql, params)
        .map(
          (r) => <String, dynamic>{
            'recordId': r['record_id'],
            'timestamp': r['timestamp'],
            'amount': _d(r['amount']),
            'energyKwh': _d(r['energy_kwh']),
            'provider': r['provider'],
            'channel': r['channel'],
            'merchant': r['merchant'],
            'stationName': r['station'],
            'unitPrice': _d(r['unit_price']),
            'orderNo': r['order_no'],
          },
        )
        .toList();
  }

  int clearCharges() {
    if (isMock) return 0;
    _db.execute('DELETE FROM charge_records');
    return _changes();
  }

  // MARK: - 官方充电流水

  Map<String, int> saveSessions(List<Map<String, dynamic>> sessions) {
    if (isMock) return {'inserted': 0, 'updated': 0};
    final rows = <List<Object?>>[];
    final ids = <String>[];
    final now = _now();
    for (final s in sessions) {
      final id = '${s['sessionId'] ?? ''}';
      final start = '${s['startTime'] ?? ''}';
      if (id.isEmpty || start.isEmpty) continue;
      ids.add(id);
      rows.add([
        id,
        '${s['source'] ?? 'zeekr'}',
        start,
        s['endTime'],
        _d(s['durationMin']),
        _d(s['energyKwh']),
        s['chargeType'],
        s['stationName'],
        _d(s['amount']),
        s['amountSource'],
        now,
      ]);
    }
    if (rows.isEmpty) return {'inserted': 0, 'updated': 0};
    final placeholders = List.filled(ids.length, '?').join(',');
    final existing = _db
        .select(
          'SELECT session_id FROM charge_sessions WHERE session_id IN ($placeholders)',
          ids,
        )
        .map((r) => r['session_id'] as String)
        .toSet();
    _db.execute('BEGIN');
    try {
      for (final row in rows) {
        _db.execute('''
INSERT INTO charge_sessions
    (session_id, source, start_ts, end_ts, duration_min, energy_kwh,
     charge_type, station_name, amount, amount_source, updated_at)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(session_id) DO UPDATE SET
    start_ts = excluded.start_ts,
    end_ts = excluded.end_ts,
    duration_min = excluded.duration_min,
    energy_kwh = excluded.energy_kwh,
    charge_type = excluded.charge_type,
    station_name = COALESCE(charge_sessions.station_name, excluded.station_name),
    amount = COALESCE(charge_sessions.amount, excluded.amount),
    amount_source = COALESCE(charge_sessions.amount_source, excluded.amount_source),
    updated_at = excluded.updated_at
''', row);
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    final updated = ids.where(existing.contains).length;
    return {'inserted': ids.length - updated, 'updated': updated};
  }

  List<Map<String, dynamic>> listSessions({
    String? yearMonth,
    int limit = 500,
    int offset = 0,
  }) {
    var sql = 'SELECT * FROM charge_sessions';
    final params = <Object?>[];
    if (yearMonth != null && yearMonth.isNotEmpty) {
      sql += ' WHERE substr(start_ts, 1, 7) = ?';
      params.add(yearMonth);
    }
    sql += ' ORDER BY start_ts DESC LIMIT ? OFFSET ?';
    params.add(limit);
    params.add(offset < 0 ? 0 : offset);
    return _db
        .select(sql, params)
        .map(
          (r) => <String, dynamic>{
            'sessionId': r['session_id'],
            'source': r['source'],
            'startTime': r['start_ts'],
            'endTime': r['end_ts'],
            'durationMin': _d(r['duration_min']),
            'energyKwh': _d(r['energy_kwh']),
            'chargeType': r['charge_type'],
            'stationName': r['station_name'],
            'amount': _d(r['amount']),
            'amountSource': r['amount_source'],
          },
        )
        .toList();
  }

  List<Map<String, dynamic>> sessionMonths() {
    final rows = _db.select('''
SELECT substr(start_ts, 1, 7) AS ym,
       COUNT(*) AS cnt,
       COALESCE(SUM(energy_kwh), 0) AS kwh,
       COALESCE(SUM(duration_min), 0) AS mins,
       COALESCE(SUM(CASE WHEN amount_source = 'estimate' THEN 0 ELSE amount END), 0) AS amt,
       SUM(CASE WHEN amount IS NOT NULL AND COALESCE(amount_source, '') <> 'estimate' THEN 1 ELSE 0 END) AS amt_n,
       SUM(CASE WHEN charge_type = 'dc' THEN 1 ELSE 0 END) AS dc,
       SUM(CASE WHEN charge_type = 'ac' THEN 1 ELSE 0 END) AS ac
FROM charge_sessions
WHERE start_ts IS NOT NULL AND start_ts <> ''
GROUP BY ym
ORDER BY ym DESC
''');
    final out = <Map<String, dynamic>>[];
    for (final r in rows) {
      final ym = r['ym'];
      if (ym == null || '$ym'.isEmpty) continue;
      final count = (r['cnt'] as num?)?.toInt() ?? 0;
      final minutes = _round(_d(r['mins']) ?? 0).toInt();
      final amountCount = (r['amt_n'] as num?)?.toInt() ?? 0;
      out.add({
        'yearMonth': ym,
        'count': count,
        'kwh': _round(_d(r['kwh']) ?? 0, 1),
        'minutes': minutes,
        'avgMinutes': count > 0 ? _round(minutes / count).toInt() : null,
        'amount': amountCount > 0 ? _round(_d(r['amt']) ?? 0, 2) : 0.0,
        'amountCount': amountCount,
        'dcCount': (r['dc'] as num?)?.toInt() ?? 0,
        'acCount': (r['ac'] as num?)?.toInt() ?? 0,
      });
    }
    return out;
  }

  int countSessions() =>
      (_db.select('SELECT COUNT(*) AS n FROM charge_sessions').first['n']
              as num?)
          ?.toInt() ??
      0;

  int clearSessions() {
    if (isMock) return 0;
    _db.execute('DELETE FROM charge_sessions');
    return _changes();
  }

  // MARK: - 金额证据

  Map<String, int> savePayments(List<Map<String, dynamic>> payments) {
    if (isMock) return {'inserted': 0, 'skipped': 0};
    final rows = <List<Object?>>[];
    final now = _now();
    for (final p in payments) {
      final id = p['paymentId'];
      final amount = _d(p['amount']);
      if (id == null || '$id'.isEmpty || amount == null) continue;
      rows.add([
        '$id',
        '${p['source'] ?? 'ocr'}',
        p['paidAt'],
        amount,
        _d(p['energyKwh']),
        p['stationName'],
        p['orderTail'],
        _d(p['confidence']),
        '${p['status'] ?? 'pending'}',
        p['note'],
        p['imageSha'],
        now,
      ]);
    }
    if (rows.isEmpty) return {'inserted': 0, 'skipped': 0};
    var inserted = 0;
    _db.execute('BEGIN');
    try {
      for (final row in rows) {
        _db.execute(
          'INSERT OR IGNORE INTO charge_payments '
          '(payment_id, source, paid_at, amount, energy_kwh, station_name, order_tail, confidence, status, note, image_sha, created_at) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          row,
        );
        inserted += _changes();
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    return {'inserted': inserted, 'skipped': rows.length - inserted};
  }

  List<Map<String, dynamic>> listPayments({String? status, int limit = 200}) {
    var sql =
        'SELECT p.*, m.session_id FROM charge_payments p '
        'LEFT JOIN charge_matches m ON m.payment_id = p.payment_id';
    final params = <Object?>[];
    if (status != null && status.isNotEmpty) {
      sql += ' WHERE p.status = ?';
      params.add(status);
    }
    sql += ' ORDER BY p.paid_at DESC, p.created_at DESC LIMIT ?';
    params.add(limit);
    return _db
        .select(sql, params)
        .map(
          (r) => <String, dynamic>{
            'paymentId': r['payment_id'],
            'sessionId': r['session_id'],
            'source': r['source'],
            'paidAt': r['paid_at'],
            'amount': _d(r['amount']),
            'energyKwh': _d(r['energy_kwh']),
            'stationName': r['station_name'],
            'orderTail': r['order_tail'],
            'confidence': _d(r['confidence']),
            'status': r['status'],
            'note': r['note'],
            'imageSha': r['image_sha'],
          },
        )
        .toList();
  }

  Map<String, dynamic>? getPayment(String paymentId) {
    for (final p in listPayments(limit: 1000)) {
      if (p['paymentId'] == paymentId) return p;
    }
    return null;
  }

  String? paymentStatus(String paymentId) {
    final rows = _db.select(
      'SELECT status FROM charge_payments WHERE payment_id = ?',
      [paymentId],
    );
    return rows.isEmpty ? null : rows.first['status'] as String?;
  }

  void linkPayment(
    String sessionId,
    String paymentId, {
    String kind = 'manual',
    String confidence = 'high',
  }) {
    if (isMock) throw StateError('模拟数据模式不写库');
    final now = _now();
    _db.execute('BEGIN');
    try {
      final payment = _db.select(
        'SELECT amount, source, station_name FROM charge_payments WHERE payment_id = ?',
        [paymentId],
      );
      if (payment.isEmpty) throw StoreNotFound('payment not found: $paymentId');
      final session = _db.select(
        'SELECT session_id FROM charge_sessions WHERE session_id = ?',
        [sessionId],
      );
      if (session.isEmpty) throw StoreNotFound('session not found: $sessionId');

      final old = _db.select(
        'SELECT session_id FROM charge_matches WHERE payment_id = ?',
        [paymentId],
      );
      if (old.isNotEmpty && old.first['session_id'] != sessionId) {
        _detach('${old.first['session_id']}');
      }
      final existing = _db.select(
        'SELECT payment_id FROM charge_matches WHERE session_id = ?',
        [sessionId],
      );
      if (existing.isNotEmpty) {
        _db.execute(
          "UPDATE charge_payments SET status = 'pending' WHERE payment_id = ?",
          [existing.first['payment_id']],
        );
        _db.execute('DELETE FROM charge_matches WHERE session_id = ?', [
          sessionId,
        ]);
      }
      _db.execute(
        '''
INSERT INTO charge_matches (session_id, payment_id, kind, confidence, matched_at)
VALUES (?, ?, ?, ?, ?)
ON CONFLICT(session_id) DO UPDATE SET
    payment_id = excluded.payment_id,
    kind = excluded.kind,
    confidence = excluded.confidence,
    matched_at = excluded.matched_at
''',
        [sessionId, paymentId, kind, confidence, now],
      );
      _db.execute(
        '''
UPDATE charge_sessions SET amount = ?, amount_source = ?, station_name = COALESCE(station_name, ?)
WHERE session_id = ?
''',
        [
          payment.first['amount'],
          payment.first['source'],
          payment.first['station_name'],
          sessionId,
        ],
      );
      _db.execute(
        "UPDATE charge_payments SET status = 'matched' WHERE payment_id = ?",
        [paymentId],
      );
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void _detach(String sessionId) {
    final row = _db.select(
      'SELECT payment_id FROM charge_matches WHERE session_id = ?',
      [sessionId],
    );
    if (row.isNotEmpty) {
      _db.execute(
        "UPDATE charge_payments SET status = 'pending' WHERE payment_id = ?",
        [row.first['payment_id']],
      );
    }
    _db.execute('DELETE FROM charge_matches WHERE session_id = ?', [sessionId]);
    _db.execute(
      'UPDATE charge_sessions SET amount = NULL, amount_source = NULL WHERE session_id = ?',
      [sessionId],
    );
  }

  bool unlinkSession(String sessionId) {
    if (isMock) return false;
    final exists = _db.select(
      'SELECT 1 FROM charge_matches WHERE session_id = ?',
      [sessionId],
    );
    if (exists.isEmpty) return false;
    _db.execute('BEGIN');
    try {
      _detach(sessionId);
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    return true;
  }

  String? sessionForPayment(String paymentId) {
    final rows = _db.select(
      'SELECT session_id FROM charge_matches WHERE payment_id = ?',
      [paymentId],
    );
    return rows.isEmpty ? null : rows.first['session_id'] as String?;
  }

  List<String> sessionIdsWithoutAmount() => _db
      .select(
        'SELECT session_id FROM charge_sessions WHERE amount IS NULL ORDER BY start_ts DESC',
      )
      .map((r) => r['session_id'] as String)
      .toList();

  Map<String, int> paymentCounts({String? yearMonth}) {
    var sql = 'SELECT status, COUNT(*) AS n FROM charge_payments';
    final params = <Object?>[];
    if (yearMonth != null && yearMonth.isNotEmpty) {
      sql += ' WHERE substr(paid_at, 1, 7) = ?';
      params.add(yearMonth);
    }
    sql += ' GROUP BY status';
    return {
      for (final r in _db.select(sql, params))
        '${r['status']}': (r['n'] as num?)?.toInt() ?? 0,
    };
  }

  void setPaymentStatus(String paymentId, String status, {String? note}) {
    if (isMock) return;
    _db.execute(
      'UPDATE charge_payments SET status = ?, note = COALESCE(?, note) WHERE payment_id = ?',
      [status, note, paymentId],
    );
  }

  int clearPayments() {
    if (isMock) return 0;
    _db.execute('BEGIN');
    try {
      _db.execute('DELETE FROM charge_payments');
      final cleared = _changes();
      _db.execute('DELETE FROM charge_matches');
      _db.execute(
        'UPDATE charge_sessions SET amount = NULL, amount_source = NULL',
      );
      _db.execute('COMMIT');
      return cleared;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  // MARK: - 行程

  int saveTrips(List<Map<String, dynamic>> trips) {
    if (isMock) return 0;
    final rows = <List<Object?>>[];
    for (final t in trips) {
      final id = t['tripId'];
      if (id == null || '$id'.trim().isEmpty) continue;
      rows.add([
        '$id',
        t['startTime'],
        t['endTime'],
        _d(t['distanceKm']),
        _d(t['energyKwh']),
        _d(t['avgSpeedKmh']),
        _d(t['maxSpeedKmh']),
        _d(t['consumption']),
        t['startPlace'],
        t['endPlace'],
        _d(t['durationMinutes']),
      ]);
    }
    if (rows.isEmpty) return 0;
    _db.execute('BEGIN');
    try {
      for (final row in rows) {
        _db.execute(
          'INSERT OR REPLACE INTO trips '
          '(trip_id, start_time, end_time, distance_km, energy_kwh, avg_speed, max_speed, consumption, start_place, end_place, duration) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          row,
        );
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    return rows.length;
  }

  List<Map<String, dynamic>> listTrips({int days = 30, int limit = 200}) {
    final cutoff = _dateOnly(_clock().subtract(Duration(days: days)));
    return _db
        .select(
          'SELECT * FROM trips WHERE start_time >= ? ORDER BY start_time DESC LIMIT ?',
          [cutoff, limit],
        )
        .map(
          (r) => <String, dynamic>{
            'tripId': r['trip_id'],
            'startTime': r['start_time'],
            'endTime': r['end_time'],
            'distanceKm': _d(r['distance_km']),
            'energyKwh': _d(r['energy_kwh']),
            'avgSpeedKmh': _d(r['avg_speed']),
            'maxSpeedKmh': _d(r['max_speed']),
            'consumption': _d(r['consumption']),
            'startPlace': r['start_place'],
            'endPlace': r['end_place'],
            'durationMinutes': _d(r['duration']),
          },
        )
        .toList();
  }

  // MARK: - 日电耗

  int saveEnergyDaily(String vin, List<Map<String, dynamic>> series) {
    if (isMock) return 0;
    final rows = <List<Object?>>[];
    for (final item in series) {
      final date = '${item['date'] ?? ''}'.trim();
      if (date.length != 10 || date[4] != '-' || date[7] != '-') continue;
      rows.add([
        vin,
        date,
        _d(item['distanceKm']) ?? 0.0,
        _d(item['energyKwh']) ?? 0.0,
        _d(item['dynamicKwh']),
        _d(item['staticKwh']),
        (_d(item['minutes']) ?? 0).toInt(),
        _d(item['consumption']),
      ]);
    }
    if (rows.isEmpty) return 0;
    _db.execute('BEGIN');
    try {
      for (final row in rows) {
        _db.execute('''
INSERT INTO energy_daily
    (vin, date, distance_km, energy_kwh, dynamic_kwh, static_kwh, minutes, consumption, updated_at)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, CURRENT_TIMESTAMP)
ON CONFLICT(vin, date) DO UPDATE SET
    distance_km = excluded.distance_km,
    energy_kwh = excluded.energy_kwh,
    dynamic_kwh = COALESCE(excluded.dynamic_kwh, energy_daily.dynamic_kwh),
    static_kwh = COALESCE(excluded.static_kwh, energy_daily.static_kwh),
    minutes = excluded.minutes,
    consumption = excluded.consumption,
    updated_at = CURRENT_TIMESTAMP
''', row);
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    return rows.length;
  }

  List<Map<String, dynamic>> listEnergyDaily(String vin, {int days = 30}) {
    final d = math.max(1, days);
    final cutoff = _dateOnly(_clock().subtract(Duration(days: d - 1)));
    return _db
        .select(
          'SELECT date, distance_km, energy_kwh, dynamic_kwh, static_kwh, minutes, consumption '
          'FROM energy_daily WHERE vin = ? AND date >= ? ORDER BY date',
          [vin, cutoff],
        )
        .map(
          (r) => <String, dynamic>{
            'date': r['date'],
            'distanceKm': _d(r['distance_km']),
            'energyKwh': _d(r['energy_kwh']),
            'dynamicKwh': _d(r['dynamic_kwh']),
            'staticKwh': _d(r['static_kwh']),
            'minutes': (r['minutes'] as num?)?.toInt() ?? 0,
            'consumption': _d(r['consumption']),
          },
        )
        .toList();
  }

  String? energyDailyLatest(String vin) {
    final rows = _db.select(
      'SELECT MAX(date) AS latest FROM energy_daily WHERE vin = ?',
      [vin],
    );
    final v = rows.isEmpty ? null : rows.first['latest'];
    return v == null ? null : '$v';
  }

  // MARK: - 状态快照

  void saveSnapshot(Map<String, dynamic> status) {
    if (isMock) return;
    final vin = status['vin'];
    if (vin == null || '$vin'.isEmpty) return;
    final soc = _d(status['soc']);
    final rangeKm = _d(status['rangeKm']);
    final odometer = _d(status['odometerKm']);
    final now = _clock();
    final last = _db.select(
      'SELECT soc, range_km, odometer_km, created_at FROM snapshots WHERE vin = ? ORDER BY created_at DESC, id DESC LIMIT 1',
      [vin],
    );
    if (last.isNotEmpty) {
      final r = last.first;
      final changed =
          _d(r['soc']) != soc ||
          _d(r['range_km']) != rangeKm ||
          _d(r['odometer_km']) != odometer;
      if (!changed) {
        final parsed = DateTime.tryParse(
          '${r['created_at'] ?? ''}'.replaceFirst(' ', 'T'),
        );
        if (parsed != null &&
            now.difference(parsed).inSeconds < snapshotMinIntervalSec) {
          return;
        }
      }
    }
    _db.execute('BEGIN');
    try {
      _db.execute(
        'INSERT INTO snapshots (vin, soc, range_km, odometer_km, payload, created_at) VALUES (?, ?, ?, ?, ?, ?)',
        [vin, soc, rangeKm, odometer, jsonEncode(status), _fmt(now)],
      );
      _db.execute(
        '''
DELETE FROM snapshots
WHERE vin = ?
  AND id NOT IN (
      SELECT id FROM snapshots WHERE vin = ? ORDER BY created_at DESC, id DESC LIMIT ?
  )
''',
        [vin, vin, snapshotKeep],
      );
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  List<Map<String, dynamic>> listSnapshots(String vin, {int limit = 200}) {
    return _db
        .select(
          'SELECT soc, range_km, odometer_km, created_at FROM snapshots WHERE vin = ? '
          'ORDER BY created_at DESC, id DESC LIMIT ?',
          [vin, limit],
        )
        .map(
          (r) => <String, dynamic>{
            'soc': _d(r['soc']),
            'rangeKm': _d(r['range_km']),
            'odometerKm': _d(r['odometer_km']),
            'createdAt': r['created_at'],
          },
        )
        .toList();
  }

  // MARK: - 逆地理编码缓存

  Map<String, dynamic>? getGeocode(String coordKey) {
    final rows = _db.select(
      'SELECT address FROM geocode_cache WHERE coord_key = ?',
      [coordKey],
    );
    if (rows.isEmpty) return null;
    try {
      final data = jsonDecode('${rows.first['address']}');
      return data is Map ? Map<String, dynamic>.from(data) : null;
    } catch (_) {
      return null;
    }
  }

  void saveGeocode(String coordKey, Map<String, dynamic> address) {
    if (isMock) return;
    _db.execute(
      '''
INSERT INTO geocode_cache (coord_key, address, created_at) VALUES (?, ?, ?)
ON CONFLICT(coord_key) DO UPDATE SET address = excluded.address, created_at = excluded.created_at
''',
      [coordKey, jsonEncode(address), _now()],
    );
  }
}

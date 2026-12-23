import 'dart:math' as math;

import '../errors.dart';
import '../gateway/client_base.dart';
import '../gateway/live_client.dart';
import '../numeric.dart';
import '../store/sqlite_store.dart';

double _round(num v, int digits) => roundHalfEven(v, digits);

double? _num(dynamic v) => finiteNumber(v);

/// 日电耗 / 月报 / 趋势：前台回补（≤31 天一批、60 天窗口）、幂等落库、失败降级缓存。
class EnergyService {
  EnergyService(this.client, this.store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final ZeekrClient client;
  final SqliteStore store;
  final DateTime Function() _clock;

  String _resolveVin(String? vin) {
    if (vin != null && vin.isNotEmpty) return vin;
    if (client is LiveZeekrClient) {
      return (client as LiveZeekrClient).activeVin ?? '';
    }
    return '';
  }

  /// 从本地库拼出与官方日统计同形的汇总；无数据返回 null。
  Map<String, dynamic>? energyFromStore(String? vin, int days) {
    final target = _resolveVin(vin);
    if (target.isEmpty || client.isMock) return null;
    final rows = store.listEnergyDaily(target, days: days);
    if (rows.isEmpty) return null;
    var totalDistance = 0.0;
    var totalEnergy = 0.0;
    final splitRows = <Map<String, dynamic>>[];
    for (final r in rows) {
      totalDistance += _num(r['distanceKm']) ?? 0;
      totalEnergy += _num(r['energyKwh']) ?? 0;
      if (r['dynamicKwh'] != null) splitRows.add(r);
    }
    var totalDynamic = 0.0;
    var totalStatic = 0.0;
    for (final r in splitRows) {
      totalDynamic += _num(r['dynamicKwh']) ?? 0;
      totalStatic += _num(r['staticKwh']) ?? 0;
    }
    return {
      'days': days,
      'startDate': rows.first['date'],
      'endDate': rows.last['date'],
      'distanceKm': _round(totalDistance, 1),
      'energyKwh': _round(totalEnergy, 2),
      'dynamicEnergyKwh': splitRows.isNotEmpty ? _round(totalDynamic, 2) : null,
      'staticEnergyKwh': splitRows.isNotEmpty ? _round(totalStatic, 2) : null,
      'avgConsumption': totalDistance > 0
          ? _round(totalEnergy / totalDistance * 100, 1)
          : null,
      'avgDynamicConsumption': null,
      'fastChargeCount': null,
      'slowChargeCount': null,
      'series': rows,
      'fromCache': true,
    };
  }

  /// 把 [data] 的 series 幂等写库；mock 不写。
  int persistDaily(String? vin, Map<String, dynamic> data) {
    if (client.isMock) return 0;
    final target = _resolveVin(vin);
    if (target.isEmpty) return 0;
    final rawSeries = data['series'];
    if (rawSeries is! List || rawSeries.isEmpty) return 0;
    final series = rawSeries
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    if (series.isEmpty) return 0;
    try {
      return store.saveEnergyDaily(target, series);
    } catch (_) {
      return 0;
    }
  }

  Future<Map<String, dynamic>> getDailyEnergy({
    int days = 30,
    String? vin,
    String scope = 'window',
    String? yearMonth,
  }) async {
    if (scope != 'window' && scope != 'month') {
      throw ArgumentError('scope 只能为 window 或 month');
    }
    if (scope == 'window' && (days < 1 || days > 31)) {
      throw ArgumentError('days 取值范围为 1–31（官方接口单次最多 31 个自然日）');
    }
    if (yearMonth != null &&
        yearMonth.isNotEmpty &&
        yearMonth != 'currentMonth') {
      if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(yearMonth)) {
        throw ArgumentError('yearMonth 格式应为 YYYY-MM');
      }
    }
    Map<String, dynamic> data;
    try {
      data = await client.getDailyEnergy(
        vin: vin,
        days: days,
        scope: scope,
        yearMonth: yearMonth,
      );
    } catch (_) {
      final cached = energyFromStore(vin, days);
      if (cached != null) return {'data': cached, 'cached': true};
      rethrow;
    }
    persistDaily(vin, data);
    return {'data': data};
  }

  Future<Map<String, dynamic>> getMonthEnergy(
    String yearMonth, {
    String? vin,
  }) async {
    if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(yearMonth)) {
      throw ArgumentError('yearMonth 格式应为 YYYY-MM');
    }
    final current = _clock();
    final currentYm =
        '${current.year.toString().padLeft(4, '0')}-${current.month.toString().padLeft(2, '0')}';
    if (yearMonth == currentYm) {
      throw ArgumentError('当月不能查历史月报，请用日统计 scope=month');
    }
    final data = await client.getMonthEnergy(yearMonth, vin: vin);
    return {'data': data};
  }

  Future<Map<String, dynamic>> getEnergyMonths({String? vin}) async {
    final data = await client.getEnergyMonths(vin: vin);
    return {'data': data};
  }

  Future<Map<String, dynamic>> getEnergyTrend({
    int days = 30,
    String? vin,
  }) async {
    if (days < 1 || days > 365) throw ArgumentError('days 取值范围为 1–365');
    final data = await client.getEnergyTrend(vin: vin, days: days);
    return {'data': data};
  }

  /// 前台回补最近 [days] 天（1–60）：每批 ≤31 个自然日，幂等覆盖。
  /// 本机无后台常驻 daemon，由 App 打开 / 刷新时调用。
  Future<Map<String, dynamic>> syncEnergyWindow({
    int days = 60,
    String? vin,
  }) async {
    if (days < 1 || days > 60) {
      throw EnergyWindowError('days 取值范围为 1–60（官方日统计只允许回查 60 天）');
    }
    if (client.isMock) {
      return {'mode': 'mock', 'written': 0, 'days': days, 'batches': 0};
    }
    final target = _resolveVin(vin);
    if (target.isEmpty) throw EnergyWindowError('未找到车辆 VIN，请先登录并选择车辆');
    final now = _clock();
    var end = DateTime(now.year, now.month, now.day, 23, 59, 59);
    var remaining = days;
    var written = 0;
    var batches = 0;
    String? earliest;
    while (remaining > 0) {
      final span = math.min(remaining, 31);
      final start = DateTime(
        end.year,
        end.month,
        end.day,
      ).subtract(Duration(days: span - 1));
      final data = await client.getDailyEnergy(
        vin: target,
        days: span,
        scope: 'window',
        startMs: start.millisecondsSinceEpoch,
        endMs: end.millisecondsSinceEpoch,
      );
      final rowsRaw = data['series'];
      final rows = rowsRaw is List
          ? rowsRaw
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : <Map<String, dynamic>>[];
      written += store.saveEnergyDaily(target, rows);
      batches++;
      if (rows.isNotEmpty) earliest = '${rows.first['date']}';
      remaining -= span;
      end = start.subtract(const Duration(seconds: 1));
    }
    return {
      'vin': target,
      'days': days,
      'batches': batches,
      'written': written,
      'earliest': earliest,
      'latest': store.energyDailyLatest(target),
    };
  }
}

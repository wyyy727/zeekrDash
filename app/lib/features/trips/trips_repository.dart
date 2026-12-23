import 'package:zeekr_core/app_state.dart' show ZeekrClient;

import 'trips_cache.dart';

/// 能耗页一次加载的结果（本月整月 / 图表窗口）。
class TripsEnergyResult {
  const TripsEnergyResult({
    required this.month,
    required this.window,
    this.stale = false,
    this.fromCache = false,
  });

  final Map<String, dynamic> month;
  final Map<String, dynamic> window;

  /// 真数据没读到，返回的是上次落库 / 内存里的旧数据，页面应显示降级提示。
  final bool stale;

  /// 仍在 TTL 内，直接命中缓存（不是故障，不显示降级提示）。
  final bool fromCache;

  TripsEnergyResult copyWith({bool? stale, bool? fromCache}) {
    return TripsEnergyResult(
      month: month,
      window: window,
      stale: stale ?? this.stale,
      fromCache: fromCache ?? this.fromCache,
    );
  }
}

/// 行程/能耗页数据仓库：300s 内存 TTL + 失败降级旧缓存。
///
/// - 非 web：落库与失败降级由 `EnergyService`/SQLite 承担（见 trips_cache_io）；
/// - web：只有内存缓存，失败时退回同一次运行里上次成功读到的数据；
/// - 秒表可注入，便于单测验证 TTL 边界。
class TripsRepository {
  TripsRepository({
    required this.client,
    this.cache,
    DateTime Function()? clock,
    this.ttl = defaultTtl,
  }) : _clock = clock ?? DateTime.now;

  static const Duration defaultTtl = Duration(seconds: 300);

  final ZeekrClient client;
  final TripsCache? cache;
  final Duration ttl;
  final DateTime Function() _clock;

  final Map<String, ({DateTime at, TripsEnergyResult data})> _memory =
      <String, ({DateTime at, TripsEnergyResult data})>{};
  bool _disposed = false;

  Future<TripsEnergyResult> load({
    required String selectedMonth,
    required int windowDays,
    bool force = false,
  }) async {
    if (_disposed) throw StateError('TripsRepository 已释放');
    final DateTime now = _clock();
    final String ym = selectedMonth.isEmpty || selectedMonth == 'currentMonth'
        ? '${now.year}-${now.month.toString().padLeft(2, '0')}'
        : selectedMonth;
    final int clampDays = windowDays < 1
        ? 1
        : (windowDays > 31 ? 31 : windowDays);
    final int bucket = selectedMonth == 'currentMonth' ? clampDays : 31;
    final String key = '$ym:$bucket';
    final ({DateTime at, TripsEnergyResult data})? hit = _memory[key];
    if (!force && hit != null) {
      final Duration age = now.difference(hit.at);
      if (!age.isNegative && age < ttl) {
        return hit.data.copyWith(fromCache: true, stale: false);
      }
    }
    try {
      TripsFetch month;
      TripsFetch window;
      if (selectedMonth == 'currentMonth') {
        final int day = now.day.clamp(1, 31);
        final List<TripsFetch> results = await Future.wait<TripsFetch>([
          _daily(days: day, scope: 'month'),
          _daily(days: clampDays, scope: 'window'),
        ]);
        month = results[0];
        window = results[1];
      } else {
        month = await _month(selectedMonth);
        window = month;
      }
      final bool stale = month.cached || window.cached;
      final TripsEnergyResult result = TripsEnergyResult(
        month: month.data,
        window: window.data,
        stale: stale,
        fromCache: stale,
      );
      if (!stale) {
        _memory[key] = (at: _clock(), data: result);
      }
      return result;
    } catch (_) {
      if (hit != null) {
        return hit.data.copyWith(stale: true, fromCache: true);
      }
      rethrow;
    }
  }

  Future<TripsFetch> _daily({required int days, required String scope}) async {
    final TripsCache? c = cache;
    if (c != null) return c.getDailyEnergy(days: days, scope: scope);
    final Map<String, dynamic> data = await client.getDailyEnergy(
      days: days,
      scope: scope,
    );
    return TripsFetch(data: data);
  }

  Future<TripsFetch> _month(String yearMonth) async {
    final TripsCache? c = cache;
    if (c != null) return c.getMonthEnergy(yearMonth);
    final Map<String, dynamic> data = await client.getMonthEnergy(yearMonth);
    return TripsFetch(data: data);
  }

  void dispose() {
    _disposed = true;
    cache?.dispose();
    _memory.clear();
  }
}

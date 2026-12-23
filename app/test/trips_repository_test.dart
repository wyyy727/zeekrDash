import 'package:flutter_test/flutter_test.dart';
import 'package:zeekr_core/zeekr_core.dart';
import 'package:zeekr_dash/features/trips/trips_cache.dart';
import 'package:zeekr_dash/features/trips/trips_repository.dart';

class _EnergyFake extends MockZeekrClient {
  bool fail = false;
  int dailyCalls = 0;
  int monthCalls = 0;
  final List<String> calls = <String>[];

  @override
  Future<Map<String, dynamic>> getDailyEnergy({
    String? vin,
    int days = 30,
    String scope = 'window',
    String? yearMonth,
    int? startMs,
    int? endMs,
  }) async {
    dailyCalls++;
    calls.add('daily:$scope:$days');
    if (fail) throw StateError('network down');
    return <String, dynamic>{'days': days, 'scope': scope, 'kwh': 3.2};
  }

  @override
  Future<Map<String, dynamic>> getMonthEnergy(
    String yearMonth, {
    String? vin,
  }) async {
    monthCalls++;
    calls.add('month:$yearMonth');
    if (fail) throw StateError('network down');
    return <String, dynamic>{'yearMonth': yearMonth, 'kwh': 30.0};
  }
}

class _CachedFake implements TripsCache {
  int dailyCalls = 0;
  int monthCalls = 0;
  bool disposed = false;

  @override
  Future<TripsFetch> getDailyEnergy({
    required int days,
    required String scope,
  }) async {
    dailyCalls++;
    return TripsFetch(
      data: <String, dynamic>{'days': days, 'scope': scope, 'kwh': 9.9},
      cached: true,
    );
  }

  @override
  Future<TripsFetch> getMonthEnergy(String yearMonth) async {
    monthCalls++;
    return TripsFetch(
      data: <String, dynamic>{'yearMonth': yearMonth, 'kwh': 90},
      cached: true,
    );
  }

  @override
  void dispose() => disposed = true;
}

void main() {
  final DateTime start = DateTime(2026, 12, 20, 10);
  late DateTime now;
  late _EnergyFake fake;
  late TripsRepository repo;

  setUp(() {
    now = start;
    fake = _EnergyFake();
    repo = TripsRepository(client: fake, clock: () => now);
  });

  tearDown(() => repo.dispose());

  test('本月能耗缓存 300s：整月与窗口各取一次，TTL 内不再触网', () async {
    final TripsEnergyResult first = await repo.load(
      selectedMonth: 'currentMonth',
      windowDays: 7,
    );
    expect(fake.dailyCalls, 2);
    expect(fake.calls, <String>['daily:month:20', 'daily:window:7']);
    expect(first.stale, isFalse);
    expect(first.fromCache, isFalse);
    expect(first.window['scope'], 'window');
    expect(first.month['scope'], 'month');

    now = start.add(const Duration(seconds: 299));
    final TripsEnergyResult cached = await repo.load(
      selectedMonth: 'currentMonth',
      windowDays: 7,
    );
    expect(fake.dailyCalls, 2);
    expect(cached.fromCache, isTrue);
    expect(cached.stale, isFalse);
    expect(cached.window['kwh'], 3.2);

    // 正好到 300s 边界视为过期（age < ttl 才算命中）。
    now = start.add(const Duration(seconds: 300));
    final TripsEnergyResult expired = await repo.load(
      selectedMonth: 'currentMonth',
      windowDays: 7,
    );
    expect(fake.dailyCalls, 4);
    expect(expired.fromCache, isFalse);

    // 即使缓存还在 TTL 内，force 也必须立即重新取。
    now = start.add(const Duration(seconds: 301));
    final TripsEnergyResult forced = await repo.load(
      selectedMonth: 'currentMonth',
      windowDays: 7,
      force: true,
    );
    expect(fake.dailyCalls, 6);
    expect(forced.fromCache, isFalse);
  });

  test('换窗口天数或换月不会误命中同一个月缓存；历史月走 getMonthEnergy', () async {
    await repo.load(selectedMonth: 'currentMonth', windowDays: 7);
    await repo.load(selectedMonth: 'currentMonth', windowDays: 14);
    expect(fake.dailyCalls, 4);
    expect(fake.calls, contains('daily:window:14'));

    final TripsEnergyResult history = await repo.load(
      selectedMonth: '2026-11',
      windowDays: 14,
    );
    expect(fake.monthCalls, 1);
    expect(history.month['yearMonth'], '2026-11');
    expect(history.window['yearMonth'], '2026-11');
    expect(history.fromCache, isFalse);
    final TripsEnergyResult historyCached = await repo.load(
      selectedMonth: '2026-11',
      windowDays: 7,
    );
    // 历史月与窗口天数无关，同月命中缓存。
    expect(fake.monthCalls, 1);
    expect(historyCached.fromCache, isTrue);
  });

  test('TTL 过期后上游失败：退回内存旧数据并标 stale，不抛错', () async {
    final TripsEnergyResult first = await repo.load(
      selectedMonth: 'currentMonth',
      windowDays: 7,
    );
    expect(first.stale, isFalse);
    now = start.add(const Duration(seconds: 301));
    fake.fail = true;
    final TripsEnergyResult fallback = await repo.load(
      selectedMonth: 'currentMonth',
      windowDays: 7,
    );
    expect(fake.dailyCalls, 4);
    expect(fallback.stale, isTrue);
    expect(fallback.fromCache, isTrue);
    expect(fallback.window['kwh'], first.window['kwh']);
    expect(fallback.month['scope'], 'month');
  });

  test('首次加载就失败且没有任何旧缓存：向上抛错，页面走错误态', () async {
    fake.fail = true;
    await expectLater(
      repo.load(selectedMonth: 'currentMonth', windowDays: 7),
      throwsStateError,
    );
    await expectLater(
      repo.load(selectedMonth: '2026-11', windowDays: 7),
      throwsStateError,
    );
  });

  test('SQLite/EnergyService 降级读到的 cached 数据：结果标 stale，不再触网兜底', () async {
    final _CachedFake cache = _CachedFake();
    repo.dispose();
    repo = TripsRepository(client: fake, cache: cache, clock: () => now);
    final TripsEnergyResult result = await repo.load(
      selectedMonth: 'currentMonth',
      windowDays: 7,
    );
    expect(cache.dailyCalls, 2);
    expect(fake.dailyCalls, 0);
    expect(result.stale, isTrue);
    expect(result.fromCache, isTrue);
    expect(result.month['kwh'], 9.9);

    repo.dispose();
    expect(cache.disposed, isTrue);
    await expectLater(
      repo.load(selectedMonth: 'currentMonth', windowDays: 7),
      throwsStateError,
    );
  });
}

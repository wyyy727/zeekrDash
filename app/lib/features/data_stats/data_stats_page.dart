import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../shared/formatters.dart';
import '../../state/app_scope.dart';
import '../../state/app_store.dart';
import '../../theme/tokens.dart';
import '../../widgets/bar_chart.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/login_wall.dart';
import '../../widgets/segmented.dart';
import '../../widgets/stale_banner.dart';
import '../../widgets/top_bar.dart';
import '../trips/trips_cache.dart';
import '../trips/trips_repository.dart';

/// 底栏「数据」页：能耗与里程统计。
/// 复用 `TripsRepository`（与行程页同一接口与缓存，不新增接口）与 `V2BarChart`。
class DataStatsPage extends StatefulWidget {
  const DataStatsPage({super.key, required this.onGoSettings});

  final VoidCallback onGoSettings;

  @override
  State<DataStatsPage> createState() => _DataStatsPageState();
}

class _DataStatsPageState extends State<DataStatsPage> {
  AppStore? _store;
  TripsRepository? _repo;
  Object? _repoClient;
  bool? _repoMock;

  int _windowDays = 7;
  int _requestId = 0;
  bool _loading = true;
  bool _failed = false;
  bool _stale = false;
  int _seed = 0;
  Map<String, dynamic>? _month;
  Map<String, dynamic>? _window;
  int _lastRefreshCount = -1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppStore store = AppScope.of(context);
    if (!identical(_store, store)) {
      _store?.removeListener(_onStoreChanged);
      _store = store;
      _lastRefreshCount = store.refreshCount;
      store.addListener(_onStoreChanged);
    }
  }

  void _onStoreChanged() {
    final AppStore? store = _store;
    if (store == null || !mounted) return;
    if (store.refreshCount != _lastRefreshCount) {
      _lastRefreshCount = store.refreshCount;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_onStoreChanged);
    _repo?.dispose();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final AppStore store = _store ?? AppScope.of(context);
    if (!mounted) return;
    if (store.needsLogin) {
      setState(() {
        _loading = false;
        _failed = false;
      });
      return;
    }
    final int id = ++_requestId;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      if (_repo == null ||
          !identical(_repoClient, store.activeClient) ||
          _repoMock != store.usesMockClient) {
        _repo?.dispose();
        final bool mock = store.usesMockClient;
        final TripsCache? cache = mock
            ? null
            : await openTripsCache(store.activeClient);
        _repo = TripsRepository(client: store.activeClient, cache: cache);
        _repoClient = store.activeClient;
        _repoMock = mock;
      }
      final TripsRepository repo = _repo!;
      final TripsEnergyResult result = await repo.load(
        selectedMonth: 'currentMonth',
        windowDays: _windowDays,
        force: force,
      );
      if (!mounted || id != _requestId) return;
      setState(() {
        _month = result.month;
        _window = result.window;
        _loading = false;
        _failed = false;
        _stale = result.stale;
        _seed++;
      });
    } catch (_) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppStore store = AppScope.of(context);
    final Map<String, dynamic> status =
        store.vehicleStatus ?? const <String, dynamic>{};
    final bool hasData = _month != null && _window != null;

    return Column(
      children: <Widget>[
        V2TopBar(source: store.badgeSource, updatedAt: store.lastRefresh),
        Expanded(
          child: store.needsLogin
              ? V2LoginWall(onGoSettings: widget.onGoSettings)
              : RefreshIndicator(
                  color: V2Color.accent,
                  onRefresh: () => _load(force: true),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: <Widget>[
                      _CurrentVehicleCard(status: status),
                      const SizedBox(height: V2Metrics.screenGap),
                      if (_loading && !hasData)
                        const _LoadingCard()
                      else if (_failed && !hasData)
                        _ErrorCard(onRetry: () => _load(force: true))
                      else ...<Widget>[
                        if (_stale)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: V2StaleBanner(
                              text: '这一轮没读到最新能耗，下面是上次读到的数据',
                              detail: '下拉或切换 tab 再试一次',
                              onRetry: () => _load(force: true),
                            ),
                          ),
                        _MonthEnergyCard(month: _month!),
                        const SizedBox(height: V2Metrics.screenGap),
                        V2GlassCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      '每日里程分布',
                                      style: V2Type.title14.style(),
                                    ),
                                  ),
                                  V2Segmented(
                                    labels: const <String>['7 天', '30 天'],
                                    selectedIndex: _windowDays == 30 ? 1 : 0,
                                    width: 120,
                                    onChanged: (int i) {
                                      final int next = i == 1 ? 30 : 7;
                                      if (next == _windowDays) return;
                                      setState(() => _windowDays = next);
                                      unawaited(_load());
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              V2BarChart(
                                key: ValueKey<String>(
                                  'data-distance-$_windowDays-$_seed',
                                ),
                                title: '每日里程 (km)',
                                points: _distancePoints(_window!),
                                tone: V2BarTone.mileage,
                                decimals: 0,
                                compact: _windowDays == 30,
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        '数据来自非官方接口，仅供参考',
                        textAlign: TextAlign.center,
                        style: V2Type.foot11.style(color: V2Color.text3),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  List<V2BarPoint> _distancePoints(Map<String, dynamic> data) {
    final List<Map<String, dynamic>> series = <Map<String, dynamic>>[
      for (final Object? raw
          in (data['series'] as List? ?? const <Object?>[]))
        if (raw is Map) Map<String, dynamic>.from(raw),
    ];
    final Map<String, Map<String, dynamic>> byDate =
        <String, Map<String, dynamic>>{
          for (final Map<String, dynamic> item in series)
            if (item['date'] != null) item['date'].toString(): item,
        };
    final DateTime now = DateTime.now();
    final DateTime start = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: _windowDays - 1));
    return <V2BarPoint>[
      for (int i = 0; i < _windowDays; i++)
        () {
          final DateTime d = start.add(Duration(days: i));
          final Map<String, dynamic>? item = byDate[v2DateKey(d)];
          final String label = _windowDays == 30
              ? '${d.month}/${d.day}'
              : '${d.day}';
          if (item == null) return V2BarPoint.missing(label: label);
          return V2BarPoint(
            label: label,
            value: v2Num(item['distanceKm']) ?? 0,
          );
        }(),
    ];
  }
}

class _CurrentVehicleCard extends StatelessWidget {
  const _CurrentVehicleCard({required this.status});

  final Map<String, dynamic> status;

  @override
  Widget build(BuildContext context) {
    final double? range = v2Num(status['rangeKm']);
    final double? soc = v2Num(status['soc']);
    final double? odo = v2Num(status['odometerKm']);
    final double? avg = v2Num(status['avgConsumption']);
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('当前能耗与续航', style: V2Type.title14.style()),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: _kv('表显续航', v2Fixed(range, digits: 0), 'km'),
              ),
              Expanded(
                child: _kv('当前电量', v2Fixed(soc, digits: 0), '%'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: _kv(
                  '总里程',
                  v2Fixed(odo, digits: 0, thousands: true),
                  'km',
                ),
              ),
              Expanded(
                child: _kv('平均能耗', v2Fixed(avg, digits: 1), 'kWh/100km'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kv(String label, String value, String unit) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: V2Type.sumKey.style(color: V2Color.text2)),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            text: value,
            style: V2Type.sumValue.style(color: V2Color.text1),
            children: <InlineSpan>[
              TextSpan(
                text: ' $unit',
                style: V2Type.legLabel.style(color: V2Color.text3),
              ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _MonthEnergyCard extends StatelessWidget {
  const _MonthEnergyCard({required this.month});

  final Map<String, dynamic> month;

  @override
  Widget build(BuildContext context) {
    final List<(String, Object?, String, int)> cells =
        <(String, Object?, String, int)>[
          ('本月里程', month['distanceKm'], 'km', 0),
          ('本月总电耗', month['energyKwh'], 'kWh', 1),
          ('平均电耗', month['avgConsumption'], 'kWh/100km', 1),
          ('动态电耗', month['dynamicEnergyKwh'], 'kWh', 1),
        ];
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('本月能耗汇总', style: V2Type.title14.style()),
          const SizedBox(height: 12),
          for (int r = 0; r < 2; r++) ...<Widget>[
            if (r > 0) const SizedBox(height: 14),
            Row(
              children: <Widget>[
                for (int c = 0; c < 2; c++) ...<Widget>[
                  if (c > 0) const SizedBox(width: 12),
                  Expanded(child: _cell(cells[r * 2 + c])),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _cell((String, Object?, String, int) cell) {
    final double? v = v2Num(cell.$2);
    final String valueText = v == null
        ? '--'
        : v2Fixed(v, digits: cell.$4, thousands: cell.$4 == 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(cell.$1, style: V2Type.sumKey.style(color: V2Color.text2)),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            text: valueText,
            style: V2Type.sumValue.style(color: V2Color.accent),
            children: <InlineSpan>[
              TextSpan(
                text: ' ${cell.$3}',
                style: V2Type.legLabel.style(color: V2Color.text3),
              ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard();

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      child: Row(
        children: <Widget>[
          Text('正在统计能耗与里程…', style: V2Type.text13.style()),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('能耗统计没有读到', style: V2Type.emptyTitle.style()),
          const SizedBox(height: 6),
          Text(
            '后端可能正在重启，或登录状态已失效',
            style: V2Type.emptyDesc.style(color: V2Color.text3),
          ),
          const SizedBox(height: 12),
          Material(
            color: V2Color.accent,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: onRetry,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 9,
                ),
                child: Text(
                  '重试',
                  style: V2Type.button14.style(color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

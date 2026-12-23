import 'package:material_ui/material_ui.dart';
import 'package:zeekr_core/app_state.dart' show ZeekrClient;

import '../../shared/formatters.dart';
import '../../state/app_scope.dart';
import '../../state/app_store.dart';
import '../../theme/tokens.dart';
import '../../widgets/bar_chart.dart';
import '../../widgets/bar_chart_linked.dart';
import '../../widgets/bottom_sheet.dart';
import '../../widgets/count_up.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/login_wall.dart';
import '../../widgets/segmented.dart';
import '../../widgets/stale_banner.dart';
import '../../widgets/top_bar.dart';
import '../../widgets/v2_icon.dart';
import 'trips_cache.dart';
import 'trips_repository.dart';

/// 能耗页 —— 以 `ZeekrDash/Features/Trips/TripsView.swift` 为准。
class TripsPage extends StatefulWidget {
  const TripsPage({super.key, required this.onGoSettings});

  final VoidCallback onGoSettings;

  @override
  State<TripsPage> createState() => _TripsPageState();
}

class _TripsPageState extends State<TripsPage> {
  AppStore? _store;
  int _lastRefreshCount = -1;
  bool _lastNeedsLogin = false;
  bool _lastUsesMock = false;

  String _selectedMonth = 'currentMonth';
  int _windowDays = 7;
  Map<String, dynamic>? _month;
  Map<String, dynamic>? _window;
  bool _loading = false;
  bool _failed = false;
  bool _stale = false;
  int _requestId = 0;
  int _animationSeed = 0;
  final V2ChartLink _link = V2ChartLink();
  TripsRepository? _repo;
  ZeekrClient? _repoClient;
  bool _repoMock = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppStore store = AppScope.of(context);
    if (!identical(store, _store)) {
      _store?.removeListener(_onStoreChanged);
      _store = store;
      store.addListener(_onStoreChanged);
      _lastRefreshCount = store.refreshCount;
      _lastNeedsLogin = store.needsLogin;
      _lastUsesMock = store.usesMockClient;
      if (!store.needsLogin) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _load());
      }
    }
  }

  void _onStoreChanged() {
    final AppStore? store = _store;
    if (store == null || !mounted) return;
    final bool changed =
        store.refreshCount != _lastRefreshCount ||
        store.needsLogin != _lastNeedsLogin ||
        store.usesMockClient != _lastUsesMock;
    if (changed && !store.needsLogin) {
      final bool refreshChanged = store.refreshCount != _lastRefreshCount;
      _lastRefreshCount = store.refreshCount;
      _lastNeedsLogin = store.needsLogin;
      _lastUsesMock = store.usesMockClient;
      _load(force: refreshChanged);
    } else {
      _lastNeedsLogin = store.needsLogin;
      _lastUsesMock = store.usesMockClient;
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_onStoreChanged);
    _repo?.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final AppStore? store = _store;
    if (store == null || store.needsLogin) return;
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
      final TripsEnergyResult result = await _repo!.load(
        selectedMonth: _selectedMonth,
        windowDays: _windowDays,
        force: force,
      );
      if (!mounted || id != _requestId) return;
      setState(() {
        _month = result.month;
        _window = result.window;
        _loading = false;
        _stale = result.stale;
        _animationSeed++;
        _link.reset();
      });
    } catch (_) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _loading = false;
        _failed = true;
        _stale = false;
      });
    }
  }

  Future<void> _pickMonth() async {
    final AppStore? store = _store;
    if (store == null) return;
    final DateTime now = DateTime.now();
    final ValueNotifier<(int, int)> selection = ValueNotifier<(int, int)>(
      _parseYearMonth(_selectedMonth, now),
    );
    final (int, int)? picked = await showV2BottomSheet<(int, int)>(
      context: context,
      title: '选择月份',
      closeTitle: '取消',
      trailingTitle: '确定',
      heightRatio: 0.46,
      hugContent: true,
      onTrailing: () {
        Navigator.of(context, rootNavigator: true).pop(selection.value);
      },
      child: _MonthWheel(now: now, selection: selection),
    );
    selection.dispose();
    if (picked == null || !mounted) return;
    final String next = picked.$1 == now.year && picked.$2 == now.month
        ? 'currentMonth'
        : '${picked.$1}-${v2Pad2(picked.$2)}';
    if (next == _selectedMonth) return;
    setState(() => _selectedMonth = next);
    await _load();
  }

  static (int, int) _parseYearMonth(String value, DateTime now) {
    if (value == 'currentMonth' || value == 'current') {
      return (now.year, now.month);
    }
    final parts = value.split('-');
    if (parts.length == 2) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (y != null && m != null) return (y, m);
    }
    return (now.year, now.month);
  }

  @override
  Widget build(BuildContext context) {
    final AppStore store = AppScope.of(context);
    final DateTime now = DateTime.now();
    final (int year, int month) = _parseYearMonth(_selectedMonth, now);
    final String chipLabel = '$year年$month月';
    final bool hasData = _month != null && _window != null;
    final bool isLoadingState = _loading && !hasData;
    final bool isErrorState = _failed && !hasData;
    final bool isCurrentMonth = _selectedMonth == 'currentMonth';
    final int chartDays = isCurrentMonth
        ? _windowDays
        : _month?['days'] as int? ?? 30;
    return Column(
      children: <Widget>[
        V2TopBar(
          source: store.badgeSource,
          updatedAt: isCurrentMonth ? store.lastRefresh : null,
          trailing: store.needsLogin
              ? null
              : _MonthChip(label: chipLabel, onTap: _pickMonth),
        ),
        Expanded(
          child: store.needsLogin
              ? V2LoginWall(onGoSettings: widget.onGoSettings)
              : RefreshIndicator(
                  onRefresh: () => _load(force: true),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: <Widget>[
                      if (isLoadingState)
                        const _TripsSkeleton()
                      else if (isErrorState)
                        _TripsStateCard(
                          title: '能耗数据没有读到',
                          description: '后端可能正在重启，或登录状态已失效',
                          actionLabel: '重试',
                          onAction: () => _load(force: true),
                        )
                      else if (hasData) ...<Widget>[
                        _SummaryCard(data: _month!),
                        if (_failed || _stale) ...<Widget>[
                          const SizedBox(height: 12),
                          V2StaleBanner(
                            text: '这一轮没读到最新能耗，下面是上次读到的数据',
                            detail: '下拉或点「重试」再试一次',
                            onRetry: () => _load(force: true),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          children: <Widget>[
                            Text(
                              '每日分布',
                              style: V2Type.text12.style(color: V2Color.text3),
                            ),
                            const Spacer(),
                            if (isCurrentMonth)
                              V2Segmented(
                                labels: const <String>['7 天', '30 天'],
                                selectedIndex: _windowDays == 30 ? 1 : 0,
                                width: 120,
                                onChanged: (int i) {
                                  final int days = i == 1 ? 30 : 7;
                                  if (days != _windowDays) {
                                    setState(() {
                                      _windowDays = days;
                                      _animationSeed++;
                                    });
                                    _load();
                                  }
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (_points(_window!, chartDays).isEmpty)
                          _TripsStateCard(
                            title: '这个时间段没有行程',
                            description: '换个月份或切到 30 天看看',
                            actionLabel: null,
                            onAction: null,
                          )
                        else ...<Widget>[
                          V2LinkedBarChart(
                            key: ValueKey<String>(
                              'trips-distance-$_selectedMonth-$_windowDays-$_animationSeed',
                            ),
                            title: '每日里程 (km)',
                            points: _points(
                              _window!,
                              chartDays,
                              energy: false,
                              days: _windowDays,
                            ),
                            days: chartDays,
                            decimals: 0,
                            unit: 'km',
                            tone: V2BarTone.mileage,
                            link: _link,
                          ),
                          const SizedBox(height: V2Metrics.dashGap),
                          V2LinkedBarChart(
                            key: ValueKey<String>(
                              'trips-energy-$_selectedMonth-$_windowDays-$_animationSeed',
                            ),
                            title: '每日电耗 (kWh)',
                            points: _points(
                              _window!,
                              chartDays,
                              energy: true,
                              days: _windowDays,
                            ),
                            days: chartDays,
                            decimals: 1,
                            unit: 'kWh',
                            tone: V2BarTone.energy,
                            baseDelay: 0.12,
                            link: _link,
                          ),
                        ],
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

  /// 补齐缺测日为 `.missing`（虚线占位），不把缺测当 0。
  List<V2BarPoint> _points(
    Map<String, dynamic> data,
    int daysCount, {
    bool energy = false,
    int days = 7,
  }) {
    final List<Map<String, dynamic>> series = <Map<String, dynamic>>[
      for (final Object? raw in (data['series'] as List? ?? const <Object?>[]))
        if (raw is Map) Map<String, dynamic>.from(raw),
    ];
    final Map<String, Map<String, dynamic>> byDate =
        <String, Map<String, dynamic>>{
          for (final Map<String, dynamic> item in series)
            if (item['date'] != null) item['date'].toString(): item,
        };
    final DateTime now = DateTime.now();
    final DateTime start;
    if (_selectedMonth == 'currentMonth') {
      if (days == 7) {
        start = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 6));
      } else {
        start = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 29));
      }
    } else {
      final (int y, int m) = _parseYearMonth(_selectedMonth, now);
      start = DateTime(y, m, 1);
    }
    final List<V2BarPoint> result = <V2BarPoint>[];
    for (var i = 0; i < daysCount; i++) {
      final DateTime d = start.add(Duration(days: i));
      final String key = v2DateKey(d);
      final Map<String, dynamic>? item = byDate[key];
      final String label = _selectedMonth != 'currentMonth'
          ? '${d.day}'
          : days == 30
          ? '${d.month}/${d.day}'
          : '${d.day}';
      if (item == null) {
        result.add(V2BarPoint.missing(label: label));
      } else {
        result.add(
          V2BarPoint(
            label: label,
            value: v2Num(item[energy ? 'energyKwh' : 'distanceKm']) ?? 0,
          ),
        );
      }
    }
    return result;
  }
}

class _MonthChip extends StatelessWidget {
  const _MonthChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '统计月份 $label',
      child: InkWell(
        borderRadius: BorderRadius.circular(V2Metrics.monthChipRadius),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: V2Metrics.monthChipMinWidth,
            minHeight: V2Metrics.monthChipHeight,
            maxHeight: V2Metrics.monthChipHeight,
          ),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[V2Color.tabBarInsetA, V2Color.tabBarInsetB],
              ),
              borderRadius: BorderRadius.circular(V2Metrics.monthChipRadius),
              border: Border.all(color: V2Color.glassEdge, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(label, style: V2Type.month13.style(color: V2Color.accent)),
                const SizedBox(width: 4),
                const V2Icon(
                  'assets/icons/ic-chevron.svg',
                  size: 12,
                  color: V2Color.accent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthWheel extends StatefulWidget {
  const _MonthWheel({required this.now, required this.selection});

  final DateTime now;
  final ValueNotifier<(int, int)> selection;

  @override
  State<_MonthWheel> createState() => _MonthWheelState();
}

class _MonthWheelState extends State<_MonthWheel> {
  late final List<int> _years;
  late int _yearIndex;
  late int _monthIndex;
  late FixedExtentScrollController _yearController;
  late FixedExtentScrollController _monthController;

  @override
  void initState() {
    super.initState();
    _years = <int>[
      for (int y = widget.now.year - 4; y <= widget.now.year; y++) y,
    ];
    final (int y, int m) = widget.selection.value;
    _yearIndex = _years.indexOf(y).clamp(0, _years.length - 1);
    _monthIndex = (m - 1).clamp(0, 11);
    _yearController = FixedExtentScrollController(initialItem: _yearIndex);
    _monthController = FixedExtentScrollController(initialItem: _monthIndex);
    widget.selection.value = (_years[_yearIndex], _monthIndex + 1);
  }

  @override
  void dispose() {
    _yearController.dispose();
    _monthController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 190,
      child: Row(
        children: <Widget>[
          Expanded(
            child: ListWheelScrollView.useDelegate(
              controller: _yearController,
              itemExtent: 40,
              perspective: 0.004,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: (int i) {
                setState(() => _yearIndex = i);
                widget.selection.value = (_years[i], _monthIndex + 1);
              },
              childDelegate: ListWheelChildBuilderDelegate(
                childCount: _years.length,
                builder: (BuildContext context, int i) => Center(
                  child: Text(
                    '${_years[i]}年',
                    style: V2Type.text13.style(
                      color: i == _yearIndex ? V2Color.accent : V2Color.text2,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListWheelScrollView.useDelegate(
              controller: _monthController,
              itemExtent: 40,
              perspective: 0.004,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: (int i) {
                setState(() => _monthIndex = i);
                widget.selection.value = (_years[_yearIndex], i + 1);
              },
              childDelegate: ListWheelChildBuilderDelegate(
                childCount: 12,
                builder: (BuildContext context, int i) => Center(
                  child: Text(
                    '${i + 1}月',
                    style: V2Type.text13.style(
                      color: i == _monthIndex ? V2Color.accent : V2Color.text2,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final List<(String, Object?, String, int)> cells =
        <(String, Object?, String, int)>[
          ('本月里程', data['distanceKm'], 'km', 0),
          ('总电耗', data['energyKwh'], 'kWh', 1),
          ('动态电耗', data['dynamicEnergyKwh'], 'kWh', 1),
          ('静态电耗', data['staticEnergyKwh'], 'kWh', 1),
          ('平均动态电耗', data['avgDynamicConsumption'], 'kWh/100km', 1),
          ('平均电耗', data['avgConsumption'], 'kWh/100km', 1),
        ];
    return V2GlassCard(
      child: Column(
        children: <Widget>[
          for (var row = 0; row < 3; row++) ...<Widget>[
            if (row > 0) const SizedBox(height: V2Metrics.sumRowGap),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: _cell(cells[row * 2])),
                const SizedBox(width: V2Metrics.sumColGap),
                Expanded(child: _cell(cells[row * 2 + 1])),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _cell((String, Object?, String, int) cell) {
    final double? value = v2Num(cell.$2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(cell.$1, style: V2Type.sumKey.style(color: V2Color.text2)),
        const SizedBox(height: 4),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 3,
          children: <Widget>[
            if (value == null)
              Text('--', style: V2Type.sumValue.style(color: V2Color.text2))
            else
              V2CountUpText(
                value: value,
                decimals: cell.$4,
                spec: V2Type.sumValue,
              ),
            Text(cell.$3, style: V2Type.sumKey.style(color: V2Color.text2)),
          ],
        ),
      ],
    );
  }
}

class _TripsSkeleton extends StatelessWidget {
  const _TripsSkeleton();

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text('本月里程', style: V2Type.title14.style()),
              const Spacer(),
              Text('加载中', style: V2Type.sumKey.style(color: V2Color.text2)),
            ],
          ),
          const SizedBox(height: 14),
          for (final double w in <double>[0.7, 0.35, 0.55])
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FractionallySizedBox(
                widthFactor: w,
                alignment: Alignment.centerLeft,
                child: Container(
                  height: 14,
                  decoration: BoxDecoration(
                    color: const Color(0x8CFFFFFF),
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TripsStateCard extends StatelessWidget {
  const _TripsStateCard({
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
      child: Column(
        children: <Widget>[
          const V2Icon(
            'assets/icons/ic-chart-bar.svg',
            size: 28,
            color: V2Color.text3,
          ),
          const SizedBox(height: 10),
          Text(title, style: V2Type.emptyTitle.style(color: V2Color.text2)),
          const SizedBox(height: 6),
          Text(
            description,
            textAlign: TextAlign.center,
            style: V2Type.emptyDesc.style(color: V2Color.text3),
          ),
          if (actionLabel != null) ...<Widget>[
            const SizedBox(height: 14),
            Material(
              color: V2Color.tintAccent,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: onAction,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Text(
                    actionLabel!,
                    style: V2Type.button14.style(color: V2Color.accent),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

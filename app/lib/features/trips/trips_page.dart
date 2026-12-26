import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:zeekr_core/app_state.dart' show ZeekrClient;

import '../../shared/formatters.dart';
import '../../state/app_scope.dart';
import '../../state/app_store.dart';
import '../../theme/app_palette.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../widgets/bar_chart.dart' show V2BarPoint;
import '../../widgets/bottom_sheet.dart';
import '../../widgets/count_up.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/login_wall.dart';
import '../../widgets/stale_banner.dart';
import '../../widgets/pill.dart';
import '../../widgets/page_activation.dart';
import '../../widgets/section_header.dart';
import '../../widgets/v2_icon.dart';
import 'trips_cache.dart';
import 'trips_repository.dart';

/// 行程页 —— 新版视觉（Ardot 02 行程 · 7 天 / 13 行程 · 30 天）：
/// 顶部大里程与区间 + 主题入口 → 月份/近30天胶囊 → 概览 4 指标卡 →
/// 每日里程（里程/电耗双系列柱图）→ 对比上月 → 驾驶与充电。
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
  bool _near30Mode = false;
  Map<String, dynamic>? _month;
  Map<String, dynamic>? _window;
  Map<String, dynamic>? _prevMonth;
  bool _loading = false;
  bool _failed = false;
  bool _stale = false;
  int _requestId = 0;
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
    super.dispose();
  }

  String get _prevMonthKey {
    final DateTime now = DateTime.now();
    final (int y, int m) = _parseYearMonth(_selectedMonth, now);
    final DateTime prev = DateTime(y, m - 1, 1);
    return '${prev.year}-${v2Pad2(prev.month)}';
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
      final TripsRepository repo = _repo!;
      final TripsEnergyResult result = await repo.load(
        selectedMonth: _selectedMonth,
        windowDays: _windowDays,
        force: force,
      );
      Map<String, dynamic>? prev;
      try {
        final TripsEnergyResult prevResult = await repo.load(
          selectedMonth: _prevMonthKey,
          windowDays: 30,
          force: force,
        );
        prev = prevResult.month;
      } catch (_) {
        prev = null;
      }
      if (!mounted || id != _requestId) return;
      setState(() {
        _month = result.month;
        _window = result.window;
        _prevMonth = prev;
        _loading = false;
        _stale = result.stale;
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
    setState(() {
      _selectedMonth = next;
      _near30Mode = false;
      _windowDays = next == 'currentMonth' ? _windowDays : 30;
    });
    await _load();
  }

  void _selectRecentMonth(int year, int month, DateTime now) {
    final String token = year == now.year && month == now.month
        ? 'currentMonth'
        : '$year-${v2Pad2(month)}';
    setState(() {
      _selectedMonth = token;
      _near30Mode = false;
      _windowDays = token == 'currentMonth' ? 7 : 30;
    });
    _load();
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
    final AppPalette palette = AppPalettes.byId(
      AppScope.settingsOf(context).themeId,
    );
    final DateTime now = DateTime.now();
    final (int year, int month) = _parseYearMonth(_selectedMonth, now);
    final bool isCurrentMonth = _selectedMonth == 'currentMonth';
    final bool hasData = _month != null && _window != null;
    final bool isLoadingState = _loading && !hasData;
    final bool isErrorState = _failed && !hasData;

    final int chartDays = isCurrentMonth
        ? _windowDays
        : (_month?['days'] as num?)?.toInt() ??
              DateTime(year, month + 1, 0).day;
    final List<V2BarPoint> bars = _window == null
        ? const <V2BarPoint>[]
        : _points(_window!, chartDays, days: _windowDays);
    final List<double?> kwhValues = _energyValues(chartDays, days: _windowDays);
    final List<String> fullDates = _fullDateLabels(
      chartDays,
      days: _windowDays,
    );
    final List<Map<String, dynamic>> series = _seriesInRange();

    double windowKm = 0;
    double windowKwh = 0;
    int recordedDays = 0;
    double maxDayKm = 0;
    double maxMinutes = 0;
    for (final Map<String, dynamic> item in series) {
      final double km = v2Num(item['distanceKm']) ?? 0;
      final double kwh = v2Num(item['energyKwh']) ?? 0;
      windowKm += km;
      windowKwh += kwh;
      if (v2Num(item['distanceKm']) != null) recordedDays++;
      if (km > maxDayKm) maxDayKm = km;
      final double mins = v2Num(item['minutes']) ?? 0;
      if (mins > maxMinutes) maxMinutes = mins;
    }
    final double heroKm = series.isEmpty
        ? (v2Num(_month?['distanceKm']) ?? 0)
        : windowKm;
    final double energyForAvg = windowKwh > 0
        ? windowKwh
        : (v2Num(_month?['energyKwh']) ?? 0);
    final double distForAvg = windowKm > 0
        ? windowKm
        : (v2Num(_month?['distanceKm']) ?? 0);
    final double? avgConsumption = distForAvg > 0
        ? energyForAvg / distForAvg * 100
        : v2Num(_month?['avgConsumption']);
    final double? avgDyn = v2Num(_month?['avgDynamicConsumption']);

    final String rangeSubtitle = _rangeSubtitle(now, isCurrentMonth, series);
    final String modelName =
        '${store.vehicleStatus?['modelName'] ?? store.vehicleStatus?['model'] ?? '极氪001'}';
    final String overviewTitle = _near30Mode && isCurrentMonth
        ? '近 30 天概览'
        : '$month月概览';
    final String overviewTag = _near30Mode && isCurrentMonth
        ? _shortRangeTag(now)
        : '$year-${v2Pad2(month)}';

    return Column(
      children: <Widget>[
        Expanded(
          child: store.needsLogin
              ? Column(
                  children: <Widget>[
                    V2TopBarFallback(store: store),
                    Expanded(
                      child: V2LoginWall(onGoSettings: widget.onGoSettings),
                    ),
                  ],
                )
              : RefreshIndicator(
                  onRefresh: () => _load(force: true),
                  child: ListView(
                    padding: EdgeInsets.zero,
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Row(
                                    children: <Widget>[
                                      Container(
                                        width: 3.5,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          color: palette.accent,
                                          borderRadius: BorderRadius.circular(
                                            2,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          '行程 · $modelName',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: V2Type.title14
                                              .copyWith(
                                                size: 12.5,
                                                weight: FontWeight.w700,
                                                tracking: 0.4,
                                              )
                                              .style(color: palette.accent),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  V2CountUpText(
                                    value: heroKm,
                                    groupThousands: true,
                                    suffix: ' km',
                                    style: V2Type.hero26
                                        .copyWith(
                                          size: 44,
                                          lineHeight: 50,
                                          weight: FontWeight.w800,
                                          tracking: -1.2,
                                        )
                                        .style(
                                          color: V2Color.text1,
                                          tabular: true,
                                        ),
                                  ),
                                  const SizedBox(height: 5),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      V2Icon.named(
                                        'ic-route',
                                        size: 12,
                                        color: V2Color.text3,
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          rangeSubtitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: V2Type.label12
                                              .copyWith(
                                                size: 11,
                                                weight: FontWeight.w500,
                                              )
                                              .style(color: V2Color.text2),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 34,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          children: _buildMonthCapsules(now),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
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
                              _OverviewCard(
                                title: overviewTitle,
                                tag: overviewTag,
                                km: series.isEmpty
                                    ? (v2Num(_month!['distanceKm']) ?? 0)
                                    : windowKm,
                                kwh: series.isEmpty
                                    ? (v2Num(_month!['energyKwh']) ?? 0)
                                    : windowKwh,
                                avg: avgConsumption,
                                avgDyn: avgDyn,
                              ),
                              if (_failed || _stale) ...<Widget>[
                                const SizedBox(height: 10),
                                V2StaleBanner(
                                  text: '这一轮没读到最新能耗，下面是上次读到的数据',
                                  detail: '下拉或点「重试」再试一次',
                                  onRetry: () => _load(force: true),
                                ),
                              ],
                              const SizedBox(height: 12),
                              _DailyMileageCard(
                                recordedDays: recordedDays,
                                isCurrentMonth: isCurrentMonth,
                                windowDays: _windowDays,
                                bars: bars,
                                kwhValues: kwhValues,
                                fullDates: fullDates,
                                onWindowChanged: (int days) {
                                  if (days == _windowDays) return;
                                  setState(() {
                                    _windowDays = days;
                                    _near30Mode = false;
                                  });
                                  _load();
                                },
                              ),
                              const SizedBox(height: 12),
                              _PrevMonthCard(
                                prevTag: _prevMonthKey,
                                data: _prevMonth,
                              ),
                              const SizedBox(height: 12),
                              _DriveChargeCard(
                                tag: isCurrentMonth
                                    ? _shortRangeTag(now)
                                    : '$year-${v2Pad2(month)}',
                                maxDayKm: series.isEmpty ? null : maxDayKm,
                                maxMinutes: series.isEmpty ? null : maxMinutes,
                                chargeCount: _chargeCount(),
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
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  int? _chargeCount() {
    final int? fast = v2Int(_month?['fastChargeCount']);
    final int? slow = v2Int(_month?['slowChargeCount']);
    if (fast == null && slow == null) return null;
    return (fast ?? 0) + (slow ?? 0);
  }

  String _shortRangeTag(DateTime now) {
    final DateTime end = DateTime(now.year, now.month, now.day);
    final DateTime start = end.subtract(Duration(days: _windowDays - 1));
    return '${start.month}/${start.day} – ${end.month}/${end.day}';
  }

  String _rangeSubtitle(
    DateTime now,
    bool isCurrentMonth,
    List<Map<String, dynamic>> series,
  ) {
    if (isCurrentMonth) {
      final DateTime end = DateTime(now.year, now.month, now.day);
      final DateTime start = end.subtract(Duration(days: _windowDays - 1));
      final int days = _near30Mode
          ? _windowDays
          : end.difference(start).inDays + 1;
      return '${start.month}月${start.day}日 – ${end.month}月${end.day}日 · $days 天';
    }
    final List<String> dates = <String>[
      for (final Map<String, dynamic> item in series)
        if (item['date'] != null) '${item['date']}',
    ]..sort();
    if (dates.isNotEmpty) {
      final DateTime first = DateTime.tryParse(dates.first) ?? now;
      final DateTime last = DateTime.tryParse(dates.last) ?? now;
      return '${first.month}月${first.day}日 – ${last.month}月${last.day}日 · ${dates.length} 天有记录';
    }
    final DateTime end = DateTime(
      _parseYearMonth(_selectedMonth, now).$1,
      _parseYearMonth(_selectedMonth, now).$2 + 1,
      0,
    );
    return '${end.month}月1日 – ${end.month}月${end.day}日';
  }

  List<Map<String, dynamic>> _seriesInRange() {
    final List<Map<String, dynamic>> raw = <Map<String, dynamic>>[
      for (final Object? item
          in ((_window?['series'] as List?) ?? const <Object?>[]))
        if (item is Map) Map<String, dynamic>.from(item),
    ];
    raw.sort(
      (Map<String, dynamic> a, Map<String, dynamic> b) =>
          '${a['date']}'.compareTo('${b['date']}'),
    );
    return raw;
  }

  List<Widget> _buildMonthCapsules(DateTime now) {
    final List<Widget> out = <Widget>[];
    final int cm = _parseYearMonth(_selectedMonth, now).$2;
    for (int i = 0; i < 4; i++) {
      final DateTime d = DateTime(now.year, now.month - i, 1);
      final String token = i == 0
          ? 'currentMonth'
          : '${d.year}-${v2Pad2(d.month)}';
      final bool active = !_near30Mode && _selectedMonth == token;
      out.add(
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: _MonthPill(
            label: '${d.month}月',
            active: active,
            onTap: () => _selectRecentMonth(d.year, d.month, now),
          ),
        ),
      );
    }
    out.add(
      Padding(
        padding: const EdgeInsets.only(right: 10),
        child: _MonthPill(
          label: '近 30 天',
          active: _near30Mode,
          onTap: () {
            setState(() {
              _selectedMonth = 'currentMonth';
              _windowDays = 30;
              _near30Mode = true;
            });
            _load();
          },
        ),
      ),
    );
    final Set<String> recentTokens = <String>{
      'currentMonth',
      for (int i = 1; i < 4; i++)
        '${DateTime(now.year, now.month - i, 1).year}-${v2Pad2(DateTime(now.year, now.month - i, 1).month)}',
    };
    final bool customMonth =
        _selectedMonth != 'currentMonth' &&
        !recentTokens.contains(_selectedMonth);
    if (customMonth) {
      out.add(
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: _MonthPill(label: '$cm月', active: true, onTap: _pickMonth),
        ),
      );
    }
    out.add(_MonthIconPill(onTap: _pickMonth));
    return out;
  }

  List<String> _fullDateLabels(int daysCount, {int days = 7}) {
    final DateTime now = DateTime.now();
    final DateTime start;
    if (_selectedMonth == 'currentMonth') {
      start = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: (days == 30 ? 30 : days) - 1));
    } else {
      final (int y, int m) = _parseYearMonth(_selectedMonth, now);
      start = DateTime(y, m, 1);
    }
    const List<String> weekNames = <String>[
      '周一',
      '周二',
      '周三',
      '周四',
      '周五',
      '周六',
      '周日',
    ];
    return <String>[
      for (var i = 0; i < daysCount; i++)
        () {
          final DateTime d = start.add(Duration(days: i));
          return '${d.month}月${d.day}日 · ${weekNames[d.weekday - 1]}';
        }(),
    ];
  }

  List<double?> _energyValues(int daysCount, {int days = 7}) {
    final List<V2BarPoint> pts = _points(
      _window ?? const <String, dynamic>{},
      daysCount,
      energy: true,
      days: days,
    );
    return <double?>[
      for (final V2BarPoint p in pts) p.missing ? null : p.value,
    ];
  }

  /// 补齐缺测日为缺失（不画柱），不把缺测当 0。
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
      start = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: (days == 30 ? 30 : days) - 1));
    } else {
      final (int y, int m) = _parseYearMonth(_selectedMonth, now);
      start = DateTime(y, m, 1);
    }
    final List<V2BarPoint> result = <V2BarPoint>[];
    for (var i = 0; i < daysCount; i++) {
      final DateTime d = start.add(Duration(days: i));
      final String key = v2DateKey(d);
      final Map<String, dynamic>? item = byDate[key];
      final String label = days == 30 || _selectedMonth != 'currentMonth'
          ? '${d.month}-${d.day}'
          : '${d.month}-${d.day}';
      if (item == null) {
        result.add(V2BarPoint.missing(label: label));
      } else {
        result.add(
          V2BarPoint(
            label: label,
            value: v2Num(energy ? item['energyKwh'] : item['distanceKm']) ?? 0,
          ),
        );
      }
    }
    return result;
  }
}

/// 行程未登录态顶栏（带模拟/真实徽标）。
class V2TopBarFallback extends StatelessWidget {
  const V2TopBarFallback({super.key, required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
      child: Row(
        children: <Widget>[
          Text('行程', style: V2Type.title14.style(color: V2Color.text1)),
          const Spacer(),
          V2SourcePill(source: store.badgeSource),
        ],
      ),
    );
  }
}

class _MonthPill extends StatelessWidget {
  const _MonthPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minWidth: 62),
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: active
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      V2Color.accent.withValues(alpha: 0.9),
                      V2Color.accent,
                    ],
                  )
                : null,
            color: active ? V2Color.accent : const Color(0xF5FFFFFF),
            borderRadius: BorderRadius.circular(17),
            border: Border.all(
              color: active ? Colors.transparent : V2Color.cardStroke,
            ),
            boxShadow: active
                ? <BoxShadow>[
                    BoxShadow(
                      color: V2Color.accent.withValues(alpha: 0.24),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                      spreadRadius: -2,
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: V2Type.text13
                .copyWith(
                  size: 12.5,
                  weight: active ? FontWeight.w700 : FontWeight.w500,
                )
                .style(color: active ? Colors.white : V2Color.text2),
          ),
        ),
      ),
    );
  }
}

class _MonthIconPill extends StatelessWidget {
  const _MonthIconPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '选择月份',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          borderRadius: BorderRadius.circular(17),
          onTap: onTap,
          child: Container(
            width: 36,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: V2Color.cardStroke),
            ),
            child: V2Icon.named('ic-clock', size: 16, color: V2Color.accent),
          ),
        ),
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.title,
    required this.tag,
    required this.km,
    required this.kwh,
    required this.avg,
    required this.avgDyn,
  });

  final String title;
  final String tag;
  final double km;
  final double kwh;
  final double? avg;
  final double? avgDyn;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          V2SectionHeader(
            title: title,
            trailing: V2MetaTag(
              label: tag,
              color: V2Color.text2,
              background: V2Color.tintMuted.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: _MetricCell(
                    label: '行驶里程',
                    icon: 'ic-route',
                    value: v2Fixed(
                      km,
                      digits: km >= 1000 ? 1 : 0,
                      thousands: true,
                    ),
                    number: km,
                    decimals: km >= 1000 ? 1 : 0,
                    thousands: true,
                    unit: 'km',
                    accent: true,
                  ),
                ),
                const VerticalDivider(
                  width: 11,
                  thickness: 1,
                  color: Color(0xFFEFF2F1),
                ),
                Expanded(
                  child: _MetricCell(
                    label: '用电',
                    icon: 'ic-bolt',
                    value: v2Fixed(kwh, digits: 1),
                    number: kwh,
                    decimals: 1,
                    unit: 'kWh',
                  ),
                ),
                const VerticalDivider(
                  width: 11,
                  thickness: 1,
                  color: Color(0xFFEFF2F1),
                ),
                Expanded(
                  child: _MetricCell(
                    label: '平均电耗',
                    icon: 'ic-chart-bar',
                    value: avg == null ? '--' : v2Fixed(avg, digits: 1),
                    number: avg,
                    decimals: 1,
                    unit: 'kWh/100km',
                  ),
                ),
                const VerticalDivider(
                  width: 11,
                  thickness: 1,
                  color: Color(0xFFEFF2F1),
                ),
                Expanded(
                  child: _MetricCell(
                    label: '动态电耗',
                    icon: 'ic-chart',
                    value: avgDyn == null ? '--' : v2Fixed(avgDyn, digits: 1),
                    number: avgDyn,
                    decimals: 1,
                    unit: 'kWh/100km',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.label,
    required this.value,
    required this.unit,
    this.accent = false,
    this.number,
    this.decimals = 0,
    this.thousands = false,
    this.formatNumber,
    this.icon,
  });

  final String label;

  /// 静态兜底文本（也是 [number] 为 null 时的占位）。
  final String value;
  final String unit;
  final bool accent;
  final double? number;
  final int decimals;
  final bool thousands;
  final String Function(double value)? formatNumber;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final Color valueColor = accent ? V2Color.accent : V2Color.text1;
    final TextStyle valueStyle = V2Type.title14
        .copyWith(size: 18, weight: FontWeight.w700, tracking: -0.2)
        .style(color: valueColor, tabular: true);
    final Widget valueWidget = (number != null || formatNumber != null)
        ? V2CountUpText(
            value: number,
            decimals: decimals,
            groupThousands: thousands,
            placeholder: value,
            formatter: formatNumber,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: valueStyle,
          )
        : Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: valueStyle,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          V2IconBadge(
            icon: icon!,
            size: 24,
            iconSize: 13,
            color: accent ? V2Color.accent : V2Color.text2,
            background: accent
                ? V2Color.tintAccent
                : V2Color.tintMuted.withValues(alpha: 0.6),
            radius: 8,
          ),
          const SizedBox(height: 6),
        ],
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: V2Type.label11.copyWith(size: 10).style(color: V2Color.text2),
        ),
        const SizedBox(height: 4),
        valueWidget,
        const SizedBox(height: 1),
        Text(
          unit,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 9,
            height: 1.4,
            color: Color(0xFF94A09B),
          ),
        ),
      ],
    );
  }
}

class _DailyMileageCard extends StatefulWidget {
  const _DailyMileageCard({
    required this.recordedDays,
    required this.isCurrentMonth,
    required this.windowDays,
    required this.bars,
    required this.kwhValues,
    required this.fullDates,
    required this.onWindowChanged,
  });

  final List<double?> kwhValues;
  final List<String> fullDates;
  final int recordedDays;
  final bool isCurrentMonth;
  final int windowDays;
  final List<V2BarPoint> bars;
  final ValueChanged<int> onWindowChanged;

  @override
  State<_DailyMileageCard> createState() => _DailyMileageCardState();
}

class _DailyMileageCardState extends State<_DailyMileageCard>
    with SingleTickerProviderStateMixin {
  static const double _growMs = _DualSeriesBarPainter.growMs;
  static const int _maxStaggerMs = _DualSeriesBarPainter.maxStaggerMs;

  late final AnimationController _anim;
  bool _startedEntrance = false;
  int? _lastActivation;
  int _selectedIndex = -1;

  static Duration _durationForCount(int n) {
    final int stagger = n <= 1
        ? 0
        : math.min((n - 1) * 40, _maxStaggerMs).toInt();
    return Duration(milliseconds: (_growMs + stagger).round());
  }

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: _durationForCount(widget.bars.length),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final int activation = V2PageActivationScope.of(context);
    final bool reactivated =
        _lastActivation != null && _lastActivation != activation;
    _lastActivation = activation;
    if (V2MotionPolicy.of(context).animationsDisabled) {
      _startedEntrance = true;
      _anim.value = 1;
    } else if (!_startedEntrance || reactivated) {
      _startEntrance();
    }
  }

  @override
  void didUpdateWidget(covariant _DailyMileageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.windowDays != widget.windowDays ||
        _selectedIndex >= widget.bars.length) {
      _selectedIndex = -1;
    }
    if (oldWidget.windowDays != widget.windowDays ||
        !_sameBars(oldWidget.bars, widget.bars)) {
      _startEntrance();
    }
  }

  bool _sameBars(List<V2BarPoint> a, List<V2BarPoint> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].label != b[i].label ||
          a[i].value != b[i].value ||
          a[i].missing != b[i].missing) {
        return false;
      }
    }
    return true;
  }

  void _startEntrance() {
    _startedEntrance = true;
    _anim.duration = _durationForCount(widget.bars.length);
    if (V2MotionPolicy.of(context).animationsDisabled) {
      _anim.value = 1;
      return;
    }
    _anim.forward(from: 0);
  }

  void _onChartTap(double dx, double width) {
    if (widget.bars.isEmpty || width <= 0) return;
    final double slotW = width / widget.bars.length;
    final int index = (dx / slotW).floor().clamp(0, widget.bars.length - 1);
    if (_selectedIndex != index) {
      setState(() => _selectedIndex = index);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<V2BarPoint> bars = widget.bars;
    final String startLabel = bars.isEmpty
        ? ''
        : bars.first.label.length > 5
        ? bars.first.label.substring(5)
        : bars.first.label;
    final int midIdx = bars.isEmpty ? 0 : bars.length ~/ 2;
    final String midLabel = bars.isEmpty
        ? ''
        : bars[midIdx].label.length > 5
        ? bars[midIdx].label.substring(5)
        : bars[midIdx].label;
    final String endLabel = bars.isEmpty
        ? ''
        : bars.last.label.length > 5
        ? bars.last.label.substring(5)
        : bars.last.label;

    return V2GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          V2SectionHeader(
            title: '每日里程',
            trailing: widget.isCurrentMonth
                ? _MiniWindowSwitch(
                    windowDays: widget.windowDays,
                    onChanged: widget.onWindowChanged,
                  )
                : null,
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              V2CountUpText(
                value: widget.recordedDays.toDouble(),
                formatter: (double v) => '${v.round()} 天有记录',
                style: V2Type.label11
                    .copyWith(size: 10.5, weight: FontWeight.w500)
                    .style(color: V2Color.text2),
              ),
              const Spacer(),
              Container(
                width: 10,
                height: 6,
                decoration: BoxDecoration(
                  color: V2Color.accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '里程',
                style: V2Type.label11
                    .copyWith(size: 10.5)
                    .style(color: V2Color.text2),
              ),
              const SizedBox(width: 14),
              Container(
                width: 10,
                height: 6,
                decoration: BoxDecoration(
                  color: const Color(0xFFD7A84E),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '电耗',
                style: V2Type.label11
                    .copyWith(size: 10.5)
                    .style(color: V2Color.text2),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 84,
            width: double.infinity,
            child: bars.isEmpty
                ? Center(
                    child: Text(
                      '这个时间段没有行程',
                      style: V2Type.label11.style(color: V2Color.text3),
                    ),
                  )
                : LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints c) {
                      final double chartW = c.maxWidth;
                      return GestureDetector(
                        key: const ValueKey<String>('trips-bars-chart'),
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (TapUpDetails details) =>
                            _onChartTap(details.localPosition.dx, chartW),
                        child: AnimatedBuilder(
                          animation: _anim,
                          builder: (BuildContext context, Widget? _) {
                            final double totalMs =
                                (_anim.duration ??
                                        Duration(
                                          milliseconds:
                                              (_growMs + _maxStaggerMs).round(),
                                        ))
                                    .inMilliseconds
                                    .toDouble();
                            return CustomPaint(
                              size: Size.infinite,
                              painter: _DualSeriesBarPainter(
                                bars: bars,
                                kwhValues: widget.kwhValues,
                                accent: V2Color.accent,
                                progressMs: _anim.value * totalMs,
                                selectedIndex: _selectedIndex,
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
          ),
          if (bars.isNotEmpty) ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: <Widget>[
                  Text(
                    startLabel,
                    style: V2Type.label11
                        .copyWith(size: 9)
                        .style(color: V2Color.text3),
                  ),
                  const Spacer(),
                  Text(
                    midLabel,
                    style: V2Type.label11
                        .copyWith(size: 9)
                        .style(color: V2Color.text3),
                  ),
                  const Spacer(),
                  Text(
                    endLabel,
                    style: V2Type.label11
                        .copyWith(size: 9)
                        .style(color: V2Color.text3),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _buildDetailPanel(bars),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailPanel(List<V2BarPoint> bars) {
    final int i = _selectedIndex;
    if (i < 0 || i >= bars.length) {
      return Container(
        key: const ValueKey<String>('trips-bar-hint'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: V2Color.tintAccent.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: <Widget>[
            V2Icon.named('ic-pin', size: 13, color: V2Color.accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '点击柱子查看当天电耗和里程',
                style: V2Type.label11.style(color: V2Color.text2),
              ),
            ),
          ],
        ),
      );
    }

    final bool missing = bars[i].missing;
    final double? km = missing ? null : bars[i].value;
    final double? kwh = missing
        ? null
        : (i < widget.kwhValues.length ? widget.kwhValues[i] : null);
    final double? avg = (km != null && km > 0 && kwh != null)
        ? kwh / km * 100
        : null;
    final String dateLabel = i < widget.fullDates.length
        ? widget.fullDates[i]
        : bars[i].label;

    return Container(
      key: const ValueKey<String>('trips-day-detail'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: V2Color.tintAccent.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: V2Color.cardStroke),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  dateLabel,
                  maxLines: 1,
                  style: V2Type.label12
                      .copyWith(weight: FontWeight.w700)
                      .style(color: V2Color.text1),
                ),
              ),
              Text(
                missing ? '当天无行程记录' : '当日详情',
                style: V2Type.label11
                    .copyWith(size: 10)
                    .style(color: missing ? V2Color.text3 : V2Color.accent),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: _MetricCell(
                  label: '当天里程',
                  value: km == null ? '--' : v2Fixed(km, digits: 1),
                  number: km,
                  decimals: 1,
                  unit: 'km',
                  accent: true,
                ),
              ),
              Expanded(
                child: _MetricCell(
                  label: '当天电耗',
                  value: kwh == null ? '--' : v2Fixed(kwh, digits: 1),
                  number: kwh,
                  decimals: 1,
                  unit: 'kWh',
                ),
              ),
              Expanded(
                child: _MetricCell(
                  label: '百公里电耗',
                  value: avg == null ? '--' : v2Fixed(avg, digits: 1),
                  number: avg,
                  decimals: 1,
                  unit: 'kWh/100km',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniWindowSwitch extends StatelessWidget {
  const _MiniWindowSwitch({required this.windowDays, required this.onChanged});

  final int windowDays;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget cell(String label, int days) {
      final bool on = windowDays == days;
      return Semantics(
        button: true,
        selected: on,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(days),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            width: 52,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              boxShadow: on
                  ? <BoxShadow>[
                      BoxShadow(
                        color: V2Color.accent.withValues(alpha: 0.14),
                        offset: const Offset(0, 2),
                        blurRadius: 6,
                      ),
                    ]
                  : null,
            ),
            child: Text(
              label,
              style: V2Type.label11
                  .copyWith(size: 10.5, weight: FontWeight.w600)
                  .style(color: on ? V2Color.accent : V2Color.text2),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: V2Color.tintAccent,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[cell('7 天', 7), cell('30 天', 30)],
      ),
    );
  }
}

class _DualSeriesBarPainter extends CustomPainter {
  _DualSeriesBarPainter({
    required this.bars,
    required this.kwhValues,
    required this.accent,
    required this.progressMs,
    required this.selectedIndex,
  });

  final List<V2BarPoint> bars;
  final List<double?> kwhValues;
  final Color accent;

  /// 从动画起点经过的毫秒数（含 stagger 编排）。
  final double progressMs;
  final int selectedIndex;

  static const double growMs = 560;
  static const int maxStaggerMs = 280;

  /// easeOutBack：从基线弹出并轻微过冲后回落（约 12%）。
  static const Cubic popCurve = Cubic(0.34, 1.56, 0.64, 1.0);

  double _scaleFor(int i) {
    final double stagger = math.min(i * 40.0, maxStaggerMs.toDouble());
    final double local = ((progressMs - stagger) / growMs).clamp(0.0, 1.0);
    if (local <= 0) return 0;
    if (local >= 1) return 1;
    return popCurve.transform(local);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    double maxKm = 0;
    double maxKwh = 0;
    for (var i = 0; i < bars.length; i++) {
      if (!bars[i].missing) {
        if (bars[i].value > maxKm) maxKm = bars[i].value;
        final double e = i < kwhValues.length ? (kwhValues[i] ?? 0) : 0;
        if (e > maxKwh) maxKwh = e;
      }
    }
    final double slot = size.width / bars.length;
    final double barKmW = (slot * 0.32).clamp(2.0, 9.0);
    final double barKwW = (slot * 0.25).clamp(1.5, 7.0);
    final double pairW = barKmW + 3.5 + barKwW;
    // 预留 14% 顶部空间给弹出过冲，避免过冲帧顶破画布。
    final double baseY = size.height - 1;
    final double plotH = size.height * 0.82;

    // 背景横向细网格与基线，让柱高有参照系。
    final Paint grid = Paint()
      ..color = const Color(0xFFEFF3F1)
      ..strokeWidth = 1;
    for (final double f in const <double>[0.34, 0.67, 1.0]) {
      final double y = (baseY - plotH * f).roundToDouble() + 0.5;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final Paint kwPaint = Paint()..color = const Color(0xFFD7A84E);

    for (var i = 0; i < bars.length; i++) {
      if (i == selectedIndex) {
        final RRect hi = RRect.fromRectAndRadius(
          Rect.fromLTWH(slot * i + 1.5, 0, math.max(2, slot - 3), size.height),
          const Radius.circular(10),
        );
        canvas.drawRRect(hi, Paint()..color = accent.withValues(alpha: 0.1));
      }

      final double scale = _scaleFor(i);
      if (scale <= 0.001) continue;
      final V2BarPoint b = bars[i];
      final double cx = slot * i + (slot - pairW) / 2;

      if (b.missing) {
        final double slotH = 3 * scale;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx, baseY - slotH, pairW, slotH),
            const Radius.circular(1.5),
          ),
          Paint()..color = accent.withValues(alpha: 0.18),
        );
        continue;
      }

      final double fullKmH = maxKm > 0
          ? (b.value / maxKm * plotH).clamp(3.0, plotH)
          : 3.0;
      final double e = i < kwhValues.length ? (kwhValues[i] ?? 0) : 0;
      final double fullKwH = maxKwh > 0
          ? (e / maxKwh * (plotH * 0.78)).clamp(3.0, plotH * 0.78)
          : 3.0;
      final double kmH = (fullKmH * scale).clamp(0.0, size.height);
      final double kwH = (fullKwH * scale).clamp(0.0, size.height);
      if (kmH > 0.2) {
        final Rect barRect = Rect.fromLTWH(cx, baseY - kmH, barKmW, kmH);
        canvas.drawRRect(
          RRect.fromRectAndRadius(barRect, const Radius.circular(4)),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[accent.withValues(alpha: 0.74), accent],
            ).createShader(barRect),
        );
      }
      if (kwH > 0.2) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx + barKmW + 3.5, baseY - kwH, barKwW, kwH),
            const Radius.circular(3.5),
          ),
          kwPaint..color = const Color(0xFFD7A84E).withValues(alpha: 0.72),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DualSeriesBarPainter oldDelegate) =>
      oldDelegate.bars != bars ||
      oldDelegate.kwhValues != kwhValues ||
      oldDelegate.accent != accent ||
      oldDelegate.progressMs != progressMs ||
      oldDelegate.selectedIndex != selectedIndex;
}

class _PrevMonthCard extends StatelessWidget {
  const _PrevMonthCard({required this.prevTag, required this.data});

  final String prevTag;
  final Map<String, dynamic>? data;

  @override
  Widget build(BuildContext context) {
    final double? km = v2Num(data?['distanceKm']);
    final double? kwh = v2Num(data?['energyKwh']);
    final double? avg =
        v2Num(data?['avgConsumption']) ??
        (km != null && km > 0 && kwh != null ? kwh / km * 100 : null);
    return V2GlassCard(
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          V2SectionHeader(
            title: '对比上月',
            trailing: V2MetaTag(
              label: prevTag,
              color: V2Color.text2,
              background: V2Color.tintMuted.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: _MetricCell(
                  label: '上月里程',
                  icon: 'ic-route',
                  value: km == null
                      ? '--'
                      : v2Fixed(km, digits: 0, thousands: true),
                  number: km,
                  thousands: true,
                  unit: 'km',
                ),
              ),
              Expanded(
                child: _MetricCell(
                  label: '上月用电',
                  icon: 'ic-bolt',
                  value: kwh == null ? '--' : v2Fixed(kwh, digits: 1),
                  number: kwh,
                  decimals: 1,
                  unit: 'kWh',
                ),
              ),
              Expanded(
                child: _MetricCell(
                  label: '上月电耗',
                  icon: 'ic-chart-bar',
                  value: avg == null ? '--' : v2Fixed(avg, digits: 1),
                  number: avg,
                  decimals: 1,
                  unit: 'kWh/100km',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DriveChargeCard extends StatelessWidget {
  const _DriveChargeCard({
    required this.tag,
    required this.maxDayKm,
    required this.maxMinutes,
    required this.chargeCount,
  });

  final String tag;
  final double? maxDayKm;
  final double? maxMinutes;
  final int? chargeCount;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          V2SectionHeader(
            title: '驾驶与充电',
            trailing: V2MetaTag(
              label: tag,
              color: V2Color.text2,
              background: V2Color.tintMuted.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: _MetricCell(
                  label: '最长单日',
                  icon: 'ic-route',
                  value: maxDayKm == null ? '--' : v2Fixed(maxDayKm, digits: 0),
                  number: maxDayKm,
                  unit: 'km',
                  accent: true,
                ),
              ),
              Expanded(
                child: _MetricCell(
                  label: '最长驾驶',
                  icon: 'ic-clock',
                  value: _durationShort(maxMinutes),
                  number: maxMinutes,
                  formatNumber: _durationShort,
                  unit: '单次最长',
                ),
              ),
              Expanded(
                child: _MetricCell(
                  label: '充电',
                  icon: 'ic-plug',
                  value: chargeCount == null ? '--' : '$chargeCount',
                  number: chargeCount?.toDouble(),
                  unit: '次',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _durationShort(double? minutes) {
    if (minutes == null || minutes <= 0) return '--';
    final int t = minutes.round();
    final int h = t ~/ 60;
    final int m = t % 60;
    if (h == 0) return '$m分';
    return m == 0 ? '$h小时' : '$h小时$m分';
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

class _TripsSkeleton extends StatelessWidget {
  const _TripsSkeleton();

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(children: <Widget>[Text('概览加载中', style: V2Type.title14.style())]),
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
                    color: V2Color.tintMuted,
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
          V2Icon(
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

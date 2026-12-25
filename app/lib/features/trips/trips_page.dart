import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:zeekr_core/app_state.dart' show ZeekrClient;

import '../../shared/formatters.dart';
import '../../state/app_scope.dart';
import '../../state/app_store.dart';
import '../../theme/app_palette.dart';
import '../../theme/tokens.dart';
import '../../widgets/bar_chart.dart' show V2BarPoint;
import '../../widgets/bottom_sheet.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/login_wall.dart';
import '../../widgets/stale_banner.dart';
import '../../widgets/pill.dart';
import '../../widgets/theme_picker_sheet.dart';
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
                        padding: const EdgeInsets.fromLTRB(20, 12, 16, 0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    '行程 · $modelName',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: V2Type.title14
                                        .copyWith(size: 15, weight: FontWeight.w700)
                                        .style(color: V2Color.text1),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${v2Fixed(heroKm, digits: 0)}km',
                                    style: const TextStyle(
                                      fontSize: 40,
                                      height: 1.15,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF13232E),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    rangeSubtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: V2Type.label12.style(
                                      color: const Color(0xFF6F8494),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            _ThemePill(
                              palette: palette,
                              onTap: () =>
                                  unawaited(showAppThemePickerSheet(context)),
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
                                maxMinutes: series.isEmpty
                                    ? null
                                    : maxMinutes,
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
      final int days = _near30Mode ? _windowDays : end.difference(start).inDays + 1;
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
    final DateTime end = DateTime(_parseYearMonth(_selectedMonth, now).$1,
        _parseYearMonth(_selectedMonth, now).$2 + 1, 0);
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
    final bool customMonth = _selectedMonth != 'currentMonth' &&
        !recentTokens.contains(_selectedMonth);
    if (customMonth) {
      out.add(
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: _MonthPill(label: '$cm月', active: true, onTap: _pickMonth),
        ),
      );
    }
    out.add(
      _MonthIconPill(onTap: _pickMonth),
    );
    return out;
  }

  List<double?> _energyValues(int daysCount, {int days = 7}) {
    final List<V2BarPoint> pts = _points(
      _window ?? const <String, dynamic>{},
      daysCount,
      energy: true,
      days: days,
    );
    return <double?>[for (final V2BarPoint p in pts) p.missing ? null : p.value];
  }

  /// 补齐缺测日为缺失（不画柱），不把缺测当 0。
  List<V2BarPoint> _points(
    Map<String, dynamic> data,
    int daysCount, {
    bool energy = false,
    int days = 7,
  }) {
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
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        elevation: 0,
        child: InkWell(
          borderRadius: BorderRadius.circular(17),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 62),
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(
                color: active ? V2Color.cardStroke : V2Color.cardStroke,
              ),
              boxShadow: active
                  ? const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x0D0F1F17),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              label,
              style: V2Type.text13.copyWith(
                weight: active ? FontWeight.w700 : FontWeight.w500,
              ).style(color: active ? V2Color.accent : V2Color.text2),
            ),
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

class _ThemePill extends StatelessWidget {
  const _ThemePill({required this.palette, required this.onTap});

  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: V2Color.cardStroke),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: palette.accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '主题 · ${palette.shortLabel}',
                style: V2Type.label11
                    .copyWith(weight: FontWeight.w500)
                    .style(color: V2Color.text1),
              ),
            ],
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
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: V2Type.title14
                      .copyWith(size: 15, weight: FontWeight.w700)
                      .style(color: V2Color.text1),
                ),
              ),
              Text(
                tag,
                style: V2Type.label11.copyWith(size: 10).style(color: V2Color.text3),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: _MetricCell(
                  label: '行驶里程',
                  value: v2Fixed(km, digits: km >= 1000 ? 1 : 0, thousands: true),
                  unit: 'km',
                  accent: true,
                ),
              ),
              Expanded(
                child: _MetricCell(
                  label: '用电',
                  value: v2Fixed(kwh, digits: 1),
                  unit: 'kWh',
                  accent: true,
                ),
              ),
              Expanded(
                child: _MetricCell(
                  label: '平均电耗',
                  value: avg == null ? '--' : v2Fixed(avg, digits: 1),
                  unit: 'kWh/100km',
                  accent: true,
                ),
              ),
              Expanded(
                child: _MetricCell(
                  label: '动态电耗',
                  value: avgDyn == null ? '--' : v2Fixed(avgDyn, digits: 1),
                  unit: 'kWh/100km',
                  accent: true,
                ),
              ),
            ],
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
  });

  final String label;
  final String value;
  final String unit;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: V2Type.label11.copyWith(size: 10).style(color: V2Color.text3),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: V2Type.title14.copyWith(size: 17, weight: FontWeight.w700).style(
            color: accent ? V2Color.accent : V2Color.text1,
          ),
        ),
        Text(
          unit,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 9, height: 1.4, color: Color(0xFF8A9891)),
        ),
      ],
    );
  }
}

class _DailyMileageCard extends StatelessWidget {
  const _DailyMileageCard({
    required this.recordedDays,
    required this.isCurrentMonth,
    required this.windowDays,
    required this.bars,
    required this.kwhValues,
    required this.onWindowChanged,
  });

  final List<double?> kwhValues;
  final int recordedDays;
  final bool isCurrentMonth;
  final int windowDays;
  final List<V2BarPoint> bars;
  final ValueChanged<int> onWindowChanged;

  @override
  Widget build(BuildContext context) {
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
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '每日里程',
                style: V2Type.title14
                    .copyWith(size: 15, weight: FontWeight.w700)
                    .style(color: V2Color.text1),
              ),
              const Spacer(),
              if (isCurrentMonth)
                _MiniWindowSwitch(
                  windowDays: windowDays,
                  onChanged: onWindowChanged,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              Text(
                '$recordedDays 天有记录',
                style: V2Type.label11.copyWith(size: 9).style(color: V2Color.text3),
              ),
              const Spacer(),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: V2Color.accent,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '里程',
                style: V2Type.label11.copyWith(size: 9).style(color: V2Color.text3),
              ),
              const SizedBox(width: 14),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: V2Color.accent.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '电耗',
                style: V2Type.label11.copyWith(size: 9).style(color: V2Color.text3),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 64,
            width: double.infinity,
            child: bars.isEmpty
                ? Center(
                    child: Text(
                      '这个时间段没有行程',
                      style: V2Type.label11.style(color: V2Color.text3),
                    ),
                  )
                : CustomPaint(
                    painter: _DualSeriesBarPainter(
                      bars: bars,
                      kwhValues: kwhValues,
                      accent: V2Color.accent,
                    ),
                  ),
          ),
          if (bars.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: <Widget>[
                  Text(
                    startLabel,
                    style: V2Type.label11.copyWith(size: 9).style(color: V2Color.text3),
                  ),
                  const Spacer(),
                  Text(
                    midLabel,
                    style: V2Type.label11.copyWith(size: 9).style(color: V2Color.text3),
                  ),
                  const Spacer(),
                  Text(
                    endLabel,
                    style: V2Type.label11.copyWith(size: 9).style(color: V2Color.text3),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniWindowSwitch extends StatelessWidget {
  const _MiniWindowSwitch({
    required this.windowDays,
    required this.onChanged,
  });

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
          child: Container(
            width: 54,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? V2Color.accent : V2Color.tintAccent,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Text(
              label,
              style: V2Type.label11
                  .copyWith(weight: FontWeight.w600)
                  .style(color: on ? Colors.white : V2Color.accent),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        cell('7 天', 7),
        const SizedBox(width: 6),
        cell('30 天', 30),
      ],
    );
  }
}

class _DualSeriesBarPainter extends CustomPainter {
  _DualSeriesBarPainter({
    required this.bars,
    required this.kwhValues,
    required this.accent,
  });

  final List<V2BarPoint> bars;
  final List<double?> kwhValues;
  final Color accent;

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
    final double barKmW = (slot * 0.3).clamp(2.0, 8.0);
    final double barKwW = (slot * 0.23).clamp(1.5, 6.0);
    final Paint kmPaint = Paint()..color = accent;
    final Paint kwPaint = Paint()..color = accent.withValues(alpha: 0.3);
    final double pairW = barKmW + 3 + barKwW;
    for (var i = 0; i < bars.length; i++) {
      final V2BarPoint b = bars[i];
      if (b.missing) continue;
      final double cx = slot * i + (slot - pairW) / 2;
      final double kmH = maxKm > 0 ? (b.value / maxKm * size.height).clamp(3, size.height) : 3;
      final double e = i < kwhValues.length ? (kwhValues[i] ?? 0) : 0;
      final double kwH = maxKwh > 0 ? (e / maxKwh * (size.height * 0.72)).clamp(3, size.height) : 3;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx, size.height - kmH, barKmW, kmH),
          const Radius.circular(4),
        ),
        kmPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx + barKmW + 3, size.height - kwH, barKwW, kwH),
          const Radius.circular(3),
        ),
        kwPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DualSeriesBarPainter oldDelegate) =>
      oldDelegate.bars != bars ||
      oldDelegate.kwhValues != kwhValues ||
      oldDelegate.accent != accent;
}

class _PrevMonthCard extends StatelessWidget {
  const _PrevMonthCard({required this.prevTag, required this.data});

  final String prevTag;
  final Map<String, dynamic>? data;

  @override
  Widget build(BuildContext context) {
    final double? km = v2Num(data?['distanceKm']);
    final double? kwh = v2Num(data?['energyKwh']);
    final double? avg = v2Num(data?['avgConsumption']) ??
        (km != null && km > 0 && kwh != null ? kwh / km * 100 : null);
    return V2GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '对比上月',
                  style: V2Type.title14
                      .copyWith(size: 15, weight: FontWeight.w700)
                      .style(color: V2Color.text1),
                ),
              ),
              Text(
                prevTag,
                style: V2Type.label11.copyWith(size: 10).style(color: V2Color.text3),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: _MetricCell(
                  label: '上月里程',
                  value: km == null ? '--' : v2Fixed(km, digits: 0, thousands: true),
                  unit: 'km',
                ),
              ),
              Expanded(
                child: _MetricCell(
                  label: '上月用电',
                  value: kwh == null ? '--' : v2Fixed(kwh, digits: 1),
                  unit: 'kWh',
                ),
              ),
              Expanded(
                child: _MetricCell(
                  label: '上月电耗',
                  value: avg == null ? '--' : v2Fixed(avg, digits: 1),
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
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '驾驶与充电',
                  style: V2Type.title14
                      .copyWith(size: 15, weight: FontWeight.w700)
                      .style(color: V2Color.text1),
                ),
              ),
              Text(
                tag,
                style: V2Type.label11.copyWith(size: 10).style(color: V2Color.text3),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: _MetricCell(
                  label: '最长单日',
                  value: maxDayKm == null ? '--' : v2Fixed(maxDayKm, digits: 0),
                  unit: 'km',
                  accent: true,
                ),
              ),
              Expanded(
                child: _MetricCell(
                  label: '最长驾驶',
                  value: _durationShort(maxMinutes),
                  unit: '单次最长',
                  accent: true,
                ),
              ),
              Expanded(
                child: _MetricCell(
                  label: '充电',
                  value: chargeCount == null ? '--' : '$chargeCount',
                  unit: '次',
                  accent: true,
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
          Row(
            children: <Widget>[
              Text('概览加载中', style: V2Type.title14.style()),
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

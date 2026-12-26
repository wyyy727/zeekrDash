import 'dart:async';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_core/app_state.dart'
    show
        AppConfig,
        VisionFailed,
        VisionOcrClient,
        VisionUnavailable,
        ZeekrClient;

import '../../shared/formatters.dart';
import '../../state/app_scope.dart';
import '../../state/app_store.dart';
import '../../theme/app_palette.dart';
import '../../theme/tokens.dart';
import '../../widgets/bottom_sheet.dart';
import '../../widgets/count_up.dart';
import '../../widgets/date_time_picker.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/login_wall.dart';
import '../../widgets/section_header.dart';
import '../../widgets/stale_banner.dart';
import '../../widgets/top_bar.dart';
import '../../widgets/v2_icon.dart';
import 'charges_engine.dart';
import 'charges_ledger.dart';
import 'nearby_stations_card.dart';
import 'ocr_review_sheet.dart';
import 'payments_sheet.dart';

/// 充电页 —— 以 `ZeekrDash/Features/Charges/ChargesView.swift` 为准。
///
/// 流水来自后端 / 模拟响应；金额只来自用户录入（识别账单确认 / 手工补录），
/// 绝不按电价编造。真链路经 `ChargesEngine → ChargesLedger` 落本地 SQLite
/// 并做配对；演示态（mock / web）没有本地存储，只保存在本页内存里。
class ChargesPage extends StatefulWidget {
  const ChargesPage({super.key, required this.onGoSettings});

  final VoidCallback onGoSettings;

  @override
  State<ChargesPage> createState() => _ChargesPageState();
}

class _ChargesPageState extends State<ChargesPage> {
  AppStore? _store;
  int _lastRefreshCount = -1;
  bool _lastNeedsLogin = false;
  String _month = 'currentMonth';
  int _topTab = 0; // 0 = 充电统计与记录，1 = 附近（Ardot 07）
  List<Map<String, dynamic>> _all = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _rows = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _months = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _payments = const <Map<String, dynamic>>[];
  Map<String, dynamic>? _monthSummary;
  final Map<String, double> _manualAmounts = <String, double>{};
  ChargesEngine? _engine;
  ChargesLedger? _ledger;
  ZeekrClient? _engineClient;
  bool _engineMock = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  int _nextOffset = 0;
  static const int _pageSize = 20;
  bool _failed = false;
  int _request = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppStore store = AppScope.of(context);
    if (!identical(store, _store)) {
      _store?.removeListener(_listener);
      _store = store;
      store.addListener(_listener);
      _lastRefreshCount = store.refreshCount;
      _lastNeedsLogin = store.needsLogin;
      if (!store.needsLogin) {
        WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_load()));
      }
    }
  }

  void _listener() {
    final AppStore? store = _store;
    if (store == null) return;
    if (store.refreshCount != _lastRefreshCount ||
        store.needsLogin != _lastNeedsLogin) {
      _lastRefreshCount = store.refreshCount;
      _lastNeedsLogin = store.needsLogin;
      if (!store.needsLogin) {
        unawaited(_load(forceSync: true));
      } else if (mounted) {
        setState(() {
          _all = const <Map<String, dynamic>>[];
          _rows = const <Map<String, dynamic>>[];
          _months = const <Map<String, dynamic>>[];
          _payments = const <Map<String, dynamic>>[];
          _monthSummary = null;
          _hasMore = false;
          _nextOffset = 0;
          _loadingMore = false;
          _loading = false;
          _failed = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_listener);
    _engine?.dispose();
    super.dispose();
  }

  String _ymOf(String token) {
    if (token != 'currentMonth') return token;
    final DateTime now = DateTime.now();
    return '${now.year}-${v2Pad2(now.month)}';
  }

  String get _ym => _ymOf(_month);

  List<Map<String, dynamic>> _rowsFor(String token) {
    final String ym = _ymOf(token);
    return _all
        .where(
          (Map<String, dynamic> r) => '${r['startTime'] ?? ''}'.startsWith(ym),
        )
        .toList();
  }

  Future<void> _load({bool forceSync = false}) async {
    final AppStore? store = _store;
    if (store == null || store.needsLogin) return;
    final int id = ++_request;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _failed = false;
    });
    try {
      var created = false;
      if (_engine == null ||
          !identical(_engineClient, store.activeClient) ||
          _engineMock != store.usesMockClient) {
        _engine?.dispose();
        final bool mock = store.usesMockClient;
        final ChargesLedger? ledger = mock
            ? null
            : await openChargesLedger(store.activeClient);
        _engine = ChargesEngine(
          client: store.activeClient,
          ledger: ledger,
          mock: mock,
        );
        _ledger = ledger;
        _engineClient = store.activeClient;
        _engineMock = mock;
        created = true;
      }
      final ChargesSnapshot snap = await _engine!.load(
        forceSync: forceSync || created,
        month: _month,
        pageSize: _pageSize,
      );
      if (!mounted || id != _request) return;
      setState(() {
        _all = snap.all;
        _months = snap.months;
        _payments = snap.payments;
        _monthSummary = snap.month;
        _rows = _engineMock ? _rowsFor(_month) : snap.all;
        _hasMore = snap.hasMore;
        _nextOffset = snap.nextOffset;
        _loading = false;
        _failed = snap.failed;
      });
    } catch (_) {
      if (!mounted || id != _request) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _selectMonth(String next) {
    if (next == _month) return;
    setState(() {
      _month = next;
      _all = const <Map<String, dynamic>>[];
      _rows = const <Map<String, dynamic>>[];
      _monthSummary = null;
      _hasMore = false;
      _nextOffset = 0;
      _loadingMore = false;
      _loading = true;
      _failed = false;
    });
    unawaited(_load());
  }

  Future<void> _loadMore() async {
    final ChargesEngine? engine = _engine;
    final AppStore? store = _store;
    if (engine == null ||
        store == null ||
        _engineMock ||
        !_hasMore ||
        _loadingMore ||
        _loading) {
      return;
    }
    final int id = _request;
    final String month = _month;
    final int offset = _nextOffset;
    setState(() => _loadingMore = true);
    try {
      final ChargesPageSlice slice = await engine.loadPage(
        month: month,
        limit: _pageSize,
        offset: offset,
      );
      if (!mounted || id != _request || month != _month) return;
      final Set<String> seen = <String>{
        for (final Map<String, dynamic> r in _all) _sessionId(r),
      };
      final List<Map<String, dynamic>> added = <Map<String, dynamic>>[
        for (final Map<String, dynamic> r in slice.rows)
          if (seen.add(_sessionId(r))) r,
      ];
      setState(() {
        _all = <Map<String, dynamic>>[..._all, ...added];
        _rows = <Map<String, dynamic>>[..._rows, ...added];
        _hasMore = slice.hasMore;
        _nextOffset = slice.nextOffset;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || id != _request) return;
      setState(() => _loadingMore = false);
      store.showToast('加载更多失败，请稍后再试');
    }
  }

  double? _amountOf(Map<String, dynamic> row) {
    final String id = _sessionId(row);
    final double? manual = _manualAmounts[id];
    if (manual != null) return manual;
    final Object? raw = row['amount'];
    if (raw is num && raw > 0) return raw.toDouble();
    return null;
  }

  String _sessionId(Map<String, dynamic> row) =>
      '${row['sessionId'] ?? row['id'] ?? row['startTime'] ?? row.hashCode}';

  Map<String, dynamic> get _stat {
    final Map<String, dynamic>? summary = _monthSummary;
    if (summary != null) {
      return <String, dynamic>{
        'totalKwh': v2Num(summary['totalKwh']) ?? 0.0,
        'count': v2Int(summary['count']) ?? 0,
        'amountTotal': v2Num(summary['amountTotal']),
        'amountCount': v2Int(summary['amountCount']) ?? 0,
        'unpricedCount': v2Int(summary['unpricedCount']) ?? 0,
        'unpricedKwh': v2Num(summary['unpricedKwh']) ?? 0.0,
        'avgPowerKw': v2Num(summary['avgPowerKw']),
        'unitPrice': v2Num(summary['unitPrice']),
      };
    }
    double totalKwh = 0;
    double amountTotal = 0;
    double unpricedKwh = 0;
    double pricedKwh = 0;
    double totalMinutes = 0;
    int amountCount = 0;
    int unpricedCount = 0;
    for (final Map<String, dynamic> row in _rows) {
      final double kwh = v2Num(row['energyKwh']) ?? 0;
      final double minutes = v2Num(row['durationMin']) ?? 0;
      totalKwh += kwh;
      totalMinutes += minutes;
      final double? amount = _amountOf(row);
      if (amount != null) {
        amountTotal += amount;
        amountCount++;
        pricedKwh += kwh;
      } else {
        unpricedCount++;
        unpricedKwh += kwh;
      }
    }
    return <String, dynamic>{
      'totalKwh': totalKwh,
      'count': _rows.length,
      'amountTotal': amountCount > 0 ? amountTotal : null,
      'amountCount': amountCount,
      'unpricedCount': unpricedCount,
      'unpricedKwh': unpricedKwh,
      'avgPowerKw': totalMinutes > 0 ? totalKwh / (totalMinutes / 60) : null,
      'unitPrice': pricedKwh > 0 && amountCount > 0
          ? amountTotal / pricedKwh
          : null,
    };
  }

  // ignore: unused_element
  double? get _accumulatedAmount {
    if (!_engineMock && _months.isNotEmpty) {
      double sum = 0;
      for (final Map<String, dynamic> m in _months) {
        final double? amount = v2Num(m['amount']);
        if (amount != null) sum += amount;
      }
      return sum > 0 ? sum : null;
    }
    double sum = 0;
    int count = 0;
    for (final Map<String, dynamic> row in _all) {
      final double? amount = _amountOf(row);
      if (amount != null) {
        sum += amount;
        count++;
      }
    }
    return count > 0 ? sum : null;
  }

  @override
  Widget build(BuildContext context) {
    final AppStore store = AppScope.of(context);
    final AppPalette palette = AppPalettes.byId(
      AppScope.settingsOf(context).themeId,
    );
    final DateTime now = DateTime.now();
    final String ym = _ym;
    final bool hasLoaded = _monthSummary != null || _all.isNotEmpty;
    final bool firstLoad = _loading && !hasLoaded;
    final bool hasData =
        hasLoaded && !(_failed && _all.isEmpty && _monthSummary == null);
    final Map<String, dynamic> stat = _stat;
    final int count = stat['count'] as int;
    final int amountCount = stat['amountCount'] as int? ?? 0;
    final int pending = _payments
        .where((Map<String, dynamic> p) => p['status'] != 'matched')
        .length;
    final Map<String, dynamic> yearTotals = _yearTotals();

    return Column(
      children: <Widget>[
        if (store.needsLogin)
          V2TopBar(source: store.badgeSource, updatedAt: store.lastRefresh),
        Expanded(
          child: store.needsLogin
              ? V2LoginWall(onGoSettings: widget.onGoSettings)
              : RefreshIndicator(
                  onRefresh: () async {
                    await store.refresh(reason: 'charges-pull');
                    await _load(forceSync: true);
                  },
                  child: _topTab == 0
                      ? _buildHomeList(
                          context,
                          store: store,
                          palette: palette,
                          stat: stat,
                          count: count,
                          amountCount: amountCount,
                          pending: pending,
                          yearTotals: yearTotals,
                          firstLoad: firstLoad,
                          hasData: hasData,
                          ym: ym,
                          now: now,
                        )
                      : _buildNearbyList(
                          context,
                          stat: stat,
                          count: count,
                          amountCount: amountCount,
                          pending: pending,
                          ym: ym,
                        ),
                ),
        ),
      ],
    );
  }

  Map<String, dynamic> _yearTotals() {
    final DateTime now = DateTime.now();
    final int thisYear = now.year;
    double yearKwh = 0, lastKwh = 0, allKwh = 0;
    int yearCount = 0, lastCount = 0, allCount = 0;
    void add(int y, double kwh, int cnt) {
      if (y == thisYear) {
        yearKwh += kwh;
        yearCount += cnt;
      } else if (y == thisYear - 1) {
        lastKwh += kwh;
        lastCount += cnt;
      }
      allKwh += kwh;
      allCount += cnt;
    }

    if (_months.isNotEmpty) {
      for (final Map<String, dynamic> m in _months) {
        final String ymRaw = '${m['yearMonth'] ?? ''}';
        final String ym = ymRaw == 'currentMonth'
            ? '${now.year}-${v2Pad2(now.month)}'
            : ymRaw;
        final int y = int.tryParse(ym.split('-').first) ?? thisYear;
        add(y, v2Num(m['kwh']) ?? 0, v2Int(m['count']) ?? 0);
      }
    } else {
      for (final Map<String, dynamic> r in _all) {
        final String start = '${r['startTime'] ?? ''}';
        final int y = int.tryParse(start.substring(0, 4)) ?? thisYear;
        add(y, v2Num(r['energyKwh']) ?? 0, 1);
      }
    }
    return <String, dynamic>{
      'yearKwh': yearKwh,
      'yearCount': yearCount,
      'lastKwh': lastKwh,
      'lastCount': lastCount,
      'allKwh': allKwh,
      'allCount': allCount,
    };
  }

  Widget _buildHomeList(
    BuildContext context, {
    required AppStore store,
    required AppPalette palette,
    required Map<String, dynamic> stat,
    required int count,
    required int amountCount,
    required int pending,
    required Map<String, dynamic> yearTotals,
    required bool firstLoad,
    required bool hasData,
    required String ym,
    required DateTime now,
  }) {
    final double monthKwh = (stat['totalKwh'] as num?)?.toDouble() ?? 0;
    final double yearKwh = (yearTotals['yearKwh'] as num?)?.toDouble() ?? 0;
    final int share = yearKwh > 0 ? (monthKwh / yearKwh * 100).round() : 0;
    final String updatedText = store.lastRefresh == null
        ? '--:--'
        : v2Hm(store.lastRefresh!);

    return ListView(
      padding: EdgeInsets.zero,
      physics: const AlwaysScrollableScrollPhysics(),
      children: <Widget>[
        _buildHomeHero(
          palette: palette,
          kwh: monthKwh,
          count: count,
          share: share,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_failed && hasData)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: V2StaleBanner(
                    text: '这一轮没读到最新流水，下面是上次读到的数据',
                    detail: null,
                    onRetry: () => unawaited(_load()),
                  ),
                ),
              _buildMonthCapsules(now),
              const SizedBox(height: 12),
              if (firstLoad)
                const _ChargesSkeleton()
              else ...<Widget>[
                _buildMonthChargeCard(stat, count, monthKwh, now, updatedText),
                const SizedBox(height: 12),
                _buildYearCard(yearTotals, now.year),
                const SizedBox(height: 12),
                if (!hasData || count == 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _EmptyOrError(
                      failed: _failed,
                      error: store.errorMessage,
                      onRetry: () async {
                        await store.refresh(reason: 'charges-retry');
                        await _load(forceSync: true);
                      },
                    ),
                  ),
                _buildRecordsCard(count, ym),
                const SizedBox(height: 12),
                _buildCostCard(stat, count, amountCount, pending),
                const SizedBox(height: 8),
                Text(
                  '数据来自非官方接口，仅供参考',
                  textAlign: TextAlign.center,
                  style: V2Type.foot11.style(color: V2Color.text3),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHomeHero({
    required AppPalette palette,
    required double kwh,
    required int count,
    required int share,
  }) {
    return SizedBox(
      height: 284,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image.asset(
            palette.heroAsset,
            key: ValueKey<String>('charge-hero-${palette.id}'),
            fit: BoxFit.cover,
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Color(0x6B0B1210),
                  Color(0x290B1210),
                  Color(0xB80B1210),
                ],
                stops: <double>[0, 0.45, 1],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 28,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      V2Color.bgTop.withValues(alpha: 0),
                      V2Color.bgTop.withValues(alpha: 0.85),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            top: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: const Color(0x33FFFFFF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0x3DFFFFFF),
                          width: 0.8,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: const V2Icon(
                        'assets/icons/ic-bolt.svg',
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '充电 · 极氪001',
                      style: V2Type.title14
                          .copyWith(
                            size: 13,
                            weight: FontWeight.w600,
                            tracking: 0.6,
                          )
                          .style(color: const Color(0xF2FFFFFF)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Flexible(
                      child: V2CountUpText(
                        value: kwh,
                        decimals: 2,
                        groupThousands: true,
                        maxLines: 1,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontFamilyFallback: kV2FontFallback,
                          fontSize: 46,
                          height: 1.05,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.0,
                          color: Colors.white,
                          shadows: <Shadow>[
                            Shadow(
                              color: Color(0x4D081410),
                              blurRadius: 18,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 6, bottom: 4),
                      child: Text(
                        '度',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Color(0xE6FFFFFF),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: const Color(0x7A14261F),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: const Color(0x2EFFFFFF),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      V2CountUpText(
                        value: count.toDouble(),
                        suffix: ' 次 · 占全年 ',
                        style: V2Type.label12
                            .copyWith(size: 11.5, weight: FontWeight.w500)
                            .style(color: const Color(0xFFF2F4F2)),
                      ),
                      V2CountUpText(
                        value: share.toDouble(),
                        suffix: '%',
                        style: V2Type.label12
                            .copyWith(size: 11.5, weight: FontWeight.w600)
                            .style(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 12,
            child: Row(
              children: <Widget>[
                _HeroSegmentSwitch(
                  nearby: false,
                  onCharge: () {},
                  onNearby: () => setState(() => _topTab = 1),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<_MonthToken> _monthTokens(DateTime now) {
    final List<_MonthToken> out = <_MonthToken>[];
    final Set<String> seen = <String>{};
    final Set<String> seenLabels = <String>{'${now.month}月'};
    for (final Map<String, dynamic> m in _months) {
      final String raw = '${m['yearMonth'] ?? ''}';
      if (raw.isEmpty || raw == 'currentMonth') continue;
      final String token = raw == _ym ? 'currentMonth' : raw;
      final String label = '${int.tryParse(raw.split('-').last) ?? now.month}月';
      if (seen.add(token) && seenLabels.add(label)) {
        out.add(_MonthToken(token: token, label: label));
      }
      if (out.length >= 4) break;
    }
    if (out.isEmpty || out.first.token != 'currentMonth') {
      out.insert(0, _MonthToken(token: 'currentMonth', label: '${now.month}月'));
    }
    for (int i = 1; out.length < 5 && i < 12; i++) {
      final DateTime d = DateTime(now.year, now.month - i, 1);
      final String token = '${d.year}-${v2Pad2(d.month)}';
      if (seen.add(token) && seenLabels.add('${d.month}月')) {
        out.add(_MonthToken(token: token, label: '${d.month}月'));
      }
    }
    return out;
  }

  Widget _buildMonthCapsules(DateTime now) {
    final List<_MonthToken> tokens = _monthTokens(now);
    final String currentYm = '${now.year}-${v2Pad2(now.month)}';
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: <Widget>[
          for (final _MonthToken t in tokens)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Builder(
                builder: (BuildContext context) {
                  final bool active =
                      _month == t.token ||
                      (_month == currentYm && t.token == 'currentMonth');
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _selectMonth(t.token),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      constraints: const BoxConstraints(minWidth: 62),
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: active
                            ? LinearGradient(
                                colors: <Color>[
                                  V2Color.accent.withValues(alpha: 0.9),
                                  V2Color.accent,
                                ],
                              )
                            : null,
                        color: active
                            ? V2Color.accent
                            : const Color(0xF5FFFFFF),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: active
                              ? Colors.transparent
                              : V2Color.cardStroke,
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
                        t.label,
                        style: V2Type.label12
                            .copyWith(
                              size: 12.5,
                              weight: active
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            )
                            .style(
                              color: active ? Colors.white : V2Color.text2,
                            ),
                      ),
                    ),
                  );
                },
              ),
            ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _pickMonth,
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: V2Color.cardStroke),
              ),
              child: V2Icon.named('ic-clock', size: 15, color: V2Color.accent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthChargeCard(
    Map<String, dynamic> stat,
    int count,
    double kwh,
    DateTime now,
    String updatedText,
  ) {
    final int daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final bool isCur = _month == 'currentMonth';
    final int elapsed = isCur ? now.day : daysInMonth;
    final double avgDay = elapsed > 0 ? kwh / elapsed : 0;
    final double avgOnce = count > 0 ? kwh / count : 0;
    return V2GlassCard(
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          V2SectionHeader(
            title: isCur ? '本月充电' : '${_ym.split('-').last}月充电',
            trailing: Text(
              '$_ym · $updatedText 更新',
              style: V2Type.label11
                  .copyWith(size: 10, weight: FontWeight.w400)
                  .style(color: V2Color.text3),
            ),
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: _ChargeStatCol(
                    label: '充电量',
                    icon: 'ic-bolt',
                    value: v2Fixed(kwh, digits: 2),
                    number: kwh,
                    decimals: 2,
                    unit: 'kWh',
                    accent: true,
                  ),
                ),
                const VerticalDivider(
                  width: 12,
                  thickness: 1,
                  color: Color(0xFFEFF2F1),
                ),
                Expanded(
                  child: _ChargeStatCol(
                    label: '次数',
                    icon: 'ic-plug',
                    value: '$count',
                    number: count.toDouble(),
                    unit: '次',
                  ),
                ),
                const VerticalDivider(
                  width: 12,
                  thickness: 1,
                  color: Color(0xFFEFF2F1),
                ),
                Expanded(
                  child: _ChargeStatCol(
                    label: '日均',
                    icon: 'ic-chart',
                    value: v2Fixed(avgDay, digits: 1),
                    number: avgDay,
                    decimals: 1,
                    unit: 'kWh',
                  ),
                ),
                const VerticalDivider(
                  width: 12,
                  thickness: 1,
                  color: Color(0xFFEFF2F1),
                ),
                Expanded(
                  child: _ChargeStatCol(
                    label: '单次均',
                    icon: 'ic-chart-bar',
                    value: v2Fixed(avgOnce, digits: 1),
                    number: avgOnce,
                    decimals: 1,
                    unit: 'kWh',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildYearCard(Map<String, dynamic> totals, int year) {
    Widget cell(String label, Object? kwhRaw, Object? cntRaw, bool accent) {
      final double kwh = v2Num(kwhRaw) ?? 0;
      final int cnt = v2Int(cntRaw) ?? 0;
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: V2Type.label11
                  .copyWith(size: 10.5, weight: FontWeight.w500)
                  .style(color: V2Color.text2),
            ),
            const SizedBox(height: 4),
            V2CountUpText(
              value: kwh,
              decimals: 2,
              groupThousands: true,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: V2Type.title14
                  .copyWith(size: 18, weight: FontWeight.w700)
                  .style(
                    color: accent ? V2Color.accent : V2Color.text1,
                    tabular: true,
                  ),
            ),
            V2CountUpText(
              value: cnt.toDouble(),
              formatter: (double v) => '度 · ${v.round()} 次',
              style: V2Type.label11
                  .copyWith(size: 9.5, weight: FontWeight.w400)
                  .style(color: V2Color.text3),
            ),
          ],
        ),
      );
    }

    return V2GlassCard(
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          V2SectionHeader(
            title: '年度与累计',
            trailing: V2MetaTag(
              label: '$year',
              color: V2Color.text2,
              background: V2Color.tintMuted.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              children: <Widget>[
                cell('今年', totals['yearKwh'], totals['yearCount'], false),
                const VerticalDivider(
                  width: 14,
                  thickness: 1,
                  color: Color(0xFFEFF2F1),
                ),
                cell('去年', totals['lastKwh'], totals['lastCount'], false),
                const VerticalDivider(
                  width: 14,
                  thickness: 1,
                  color: Color(0xFFEFF2F1),
                ),
                cell('累计', totals['allKwh'], totals['allCount'], true),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordsCard(int count, String ym) {
    return V2GlassCard(
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          V2SectionHeader(
            title: '充电记录',
            trailing: V2MetaTag(
              label: '$ym · $count 次',
              color: V2Color.text2,
              background: V2Color.tintMuted.withValues(alpha: 0.65),
            ),
          ),
          if (_rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                '当前页暂无流水',
                style: V2Type.label11
                    .copyWith(weight: FontWeight.w400)
                    .style(color: V2Color.text3),
              ),
            )
          else ...<Widget>[
            const SizedBox(height: 4),
            for (var i = 0; i < _rows.length; i++)
              _ChargeRowLine(
                row: _rows[i],
                amount: _amountOf(_rows[i]),
                showDivider: i < _rows.length - 1 || _hasMore,
              ),
            if (_hasMore)
              Center(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _loadingMore ? null : _loadMore,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Text(
                      _loadingMore ? '加载中…' : '加载更多',
                      style: V2Type.label12.style(color: V2Color.accent),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildCostCard(
    Map<String, dynamic> stat,
    int count,
    int amountCount,
    int pending,
  ) {
    final bool ocrOn = AppScope.settingsOf(context).ocrEnabled;
    return V2GlassCard(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          V2SectionHeader(
            title: '金额补录',
            trailing: count > 0
                ? V2MetaTag(label: '已补录 $amountCount/$count 笔')
                : null,
          ),
          const SizedBox(height: 6),
          Text(
            '极氪只给电量，不给金额 —— 截图识别或手写补录',
            style: V2Type.label11
                .copyWith(size: 10, weight: FontWeight.w400)
                .style(color: V2Color.text3),
          ),
          if (!ocrOn)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '截图识别当前未开启，可在设置中打开',
                style: V2Type.label11
                    .copyWith(size: 10, weight: FontWeight.w400)
                    .style(color: V2Color.warn),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: _CostActionBtn(
                  label: '截图识别',
                  primary: true,
                  onTap: _pickOcr,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CostActionBtn(
                  label: '手写录入',
                  primary: false,
                  enabled: _rows.isNotEmpty,
                  onTap: _openManualEntry,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CostActionBtn(
                  label: pending > 0 ? '待确认 $pending' : '待确认',
                  primary: false,
                  muted: pending == 0,
                  onTap: () {
                    if (_payments.isEmpty) {
                      AppScope.of(context).showToast('当前没有待确认的金额记录');
                      return;
                    }
                    _showPayments();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNearbyList(
    BuildContext context, {
    required Map<String, dynamic> stat,
    required int count,
    required int amountCount,
    required int pending,
    required String ym,
  }) {
    final AppStore store = AppScope.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      physics: const AlwaysScrollableScrollPhysics(),
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '附近充电站',
                    style: V2Type.title14
                        .copyWith(size: 22, weight: FontWeight.w700)
                        .style(color: V2Color.text1),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${store.nearbyStations.length} 站 · 位置仅用于本次查询，不落盘',
                    style: V2Type.label11
                        .copyWith(size: 11, weight: FontWeight.w400)
                        .style(color: V2Color.text3),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          height: 38,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: V2Color.cardStroke),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _topTab = 0),
                  child: Center(
                    child: Text(
                      '充电',
                      style: V2Type.label12.style(color: V2Color.text2),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: V2Color.accent,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '附近',
                    style: V2Type.label12
                        .copyWith(weight: FontWeight.w700)
                        .style(color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const NearbyStationsPanel(),
        const SizedBox(height: 12),
        _buildCostCard(stat, count, amountCount, pending),
        const SizedBox(height: 12),
        _buildRecordsCard(count, ym),
      ],
    );
  }

  Future<void> _pickMonth() async {
    final DateTime now = DateTime.now();
    final String currentYm = '${now.year}-${v2Pad2(now.month)}';
    final List<Map<String, dynamic>> options = _months.isNotEmpty
        ? _months
        : <Map<String, dynamic>>[
            <String, dynamic>{
              'yearMonth': _ym,
              'label': '${now.year}年${now.month}月',
            },
          ];
    int initial = 0;
    for (var i = 0; i < options.length; i++) {
      final String key = '${options[i]['yearMonth']}';
      if (key == _month ||
          key == _ym ||
          (key == 'currentMonth' && _month == 'currentMonth')) {
        initial = i;
        break;
      }
    }
    final ValueNotifier<int> selection = ValueNotifier<int>(initial);
    final ScrollController wheel = ScrollController(
      initialScrollOffset: initial * 44.0,
    );
    final int? picked = await showV2BottomSheet<int>(
      context: context,
      title: '选择月份',
      closeTitle: '取消',
      trailingTitle: '确定',
      heightRatio: 0.46,
      hugContent: true,
      onTrailing: () =>
          Navigator.of(context, rootNavigator: true).pop(selection.value),
      child: SizedBox(
        height: 220,
        child: ListWheelScrollView.useDelegate(
          itemExtent: 44,
          physics: const FixedExtentScrollPhysics(),
          diameterRatio: 1.34,
          controller: wheel,
          onSelectedItemChanged: (int i) => selection.value = i,
          childDelegate: ListWheelChildBuilderDelegate(
            childCount: options.length,
            builder: (BuildContext context, int i) {
              final Map<String, dynamic> m = options[i];
              final String ym = '${m['yearMonth']}';
              final String raw = '${m['label'] ?? ''}';
              final List<String> p = ym.split('-');
              final String label = ym == 'currentMonth'
                  ? '${now.year}年${now.month}月'
                  : (raw.isNotEmpty
                        ? raw
                        : '${p[0]}年${int.tryParse(p.length > 1 ? p[1] : '') ?? now.month}月');
              return Center(
                child: Text(
                  label,
                  style: V2Type.title14.style(color: V2Color.text1),
                ),
              );
            },
          ),
        ),
      ),
    );
    selection.dispose();
    wheel.dispose();
    if (picked == null || !mounted) return;
    final String token = '${options[picked]['yearMonth']}';
    _selectMonth(token == currentYm ? 'currentMonth' : token);
  }

  Future<void> _openManualEntry() async {
    if (_rows.isEmpty) return;
    final List<_SessionOption> options = _rows.map(_optionOf).toList();
    final _SessionOption? selected = await showV2BottomSheet<_SessionOption>(
      context: context,
      title: '选择要补录的流水',
      closeTitle: '取消',
      heightRatio: 0.62,
      hugContent: true,
      child: SizedBox(
        height: 220,
        child: ListView(
          children: <Widget>[
            for (final _SessionOption option in options)
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () =>
                      Navigator.of(context, rootNavigator: true).pop(option),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            option.label,
                            style: V2Type.body14m.style(),
                          ),
                        ),
                        Text(
                          '${v2Fmt(option.kwh, '%.1f')} kWh',
                          style: V2Type.label12.style(color: V2Color.text2),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    final Map<String, dynamic>? result =
        await showV2BottomSheet<Map<String, dynamic>>(
          context: context,
          title: '补录支付记录',
          closeTitle: '取消',
          heightRatio: 0.9,
          hugContent: true,
          child: Material(
            color: Colors.transparent,
            child: _ManualPaymentSheet(options: options, initial: selected),
          ),
        );
    if (result == null || !mounted) return;
    final AppStore? store = _store;
    final bool livePersisted = _engineMock == false && _ledger != null;
    if (!livePersisted) {
      if (!_engineMock) {
        store?.showToast('本地账本不可用，本次补录未保存；请稍后重试');
        return;
      }
      setState(() {
        _manualAmounts[result['sessionId'] as String] =
            result['amount'] as double;
      });
      store?.showToast('已保存补录金额（本次运行内存）');
      return;
    }
    try {
      final Map<String, dynamic> res = await _ledger!.addManualPayment(
        _manualPayload(result),
      );
      final Map<String, dynamic> data = _unwrap(res);
      final int unmatched = v2Int(data['unmatched']) ?? 0;
      final int invalid = v2Int(data['invalid']) ?? 0;
      final int linked = v2Int(data['linked']) ?? 0;
      if (invalid > 0 && linked == 0) {
        store?.showToast('金额无效或没识别出来，补录没有保存');
        return;
      }
      if (unmatched > 0) {
        store?.showToast('已记录，但没找到对应的充电 —— 去「待确认」指定一下');
      } else {
        store?.showToast('已记录');
      }
      await _load();
    } catch (_) {
      store?.showToast('保存失败，请稍后再试');
    }
  }

  _SessionOption _optionOf(Map<String, dynamic> row) {
    final String start = '${row['startTime'] ?? ''}';
    final String full = start.length >= 16 ? start.substring(0, 16) : '';
    return _SessionOption(
      id: _sessionId(row),
      label: _shortWhen(row),
      kwh: v2Num(row['energyKwh']) ?? 0,
      startAt: full.isEmpty
          ? DateTime.tryParse(start)
          : DateTime.tryParse(full),
    );
  }

  Future<void> _pickOcr() async {
    final AppStore? store = _store;
    if (store == null) return;
    if (store.usesMockClient) {
      await _seedDemoOcr();
      return;
    }
    if (_ledger == null) {
      store.showToast('本地账本不可用，暂时不能核对补录');
      return;
    }
    if (!AppScope.settingsOf(context).ocrEnabled) {
      store.showToast('截图识别未开启，请先在设置中开启');
      return;
    }
    final AppConfig config = store.config;
    if (config.deepseekApiKey.trim().isEmpty) {
      store.showToast('未配置截图识别密钥，暂不能识别账单；可先手工补录');
      return;
    }
    Uint8List? bytes;
    String mime = 'image/jpeg';
    try {
      final XFile? file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2000,
        imageQuality: 85,
      );
      if (file == null) return;
      bytes = await file.readAsBytes();
      mime = file.mimeType ?? _guessMime(file.name);
    } catch (_) {
      store.showToast('没有读取到图片，请重试或手工补录');
      return;
    }
    if (!mounted || bytes.isEmpty) return;
    final VisionOcrClient client = VisionOcrClient(
      apiUrl: config.visionApiUrl,
      apiKey: config.deepseekApiKey,
      model: config.deepseekVisionModel,
    );
    Map<String, dynamic> result;
    try {
      store.showToast('正在识别账单…');
      result = await client.extractReceipts(bytes, mime: mime);
    } on VisionUnavailable catch (error) {
      store.showToast(error.message);
      return;
    } on VisionFailed catch (error) {
      store.showToast(error.message);
      return;
    } catch (_) {
      store.showToast('账单识别失败，请稍后重试或手工补录');
      return;
    } finally {
      client.close();
    }
    if (!mounted) return;
    final List<Map<String, dynamic>> drafts = <Map<String, dynamic>>[
      for (final Object? row
          in (result['rows'] as List<Object?>? ?? const <Object?>[]))
        if (row is Map) Map<String, dynamic>.from(row),
    ];
    if (drafts.isEmpty) {
      store.showToast('没有识别到带金额的账单行，可换一张截图或手工补录');
      return;
    }
    final DateTime recognizedAt = DateTime.now();
    final String imageSha8 = '${result['imageSha8'] ?? ''}';
    await _showOcrReview(
      drafts: enrichOcrDrafts(drafts, _all),
      recognizedAt: recognizedAt,
      imageSha8: imageSha8,
      isDemo: false,
    );
  }

  Future<void> _seedDemoOcr() async {
    final DateTime now = DateTime.now();
    final DateTime day = now.subtract(const Duration(days: 1));
    final DateTime first = DateTime(day.year, day.month, day.day, 20, 15);
    final DateTime second = DateTime(day.year, day.month, day.day, 9, 30);
    String text(DateTime d) =>
        '${d.year}-${v2Pad2(d.month)}-${v2Pad2(d.day)} ${v2Pad2(d.hour)}:${v2Pad2(d.minute)}';
    final List<Map<String, dynamic>> drafts = <Map<String, dynamic>>[
      <String, dynamic>{
        'amount': 48.50,
        'energyKwh': 36.2,
        'paidAt': text(first),
        'stationName': '演示充电站 A 站 · 快充',
        'confidence': 0.96,
      },
      <String, dynamic>{
        'amount': 12.00,
        'paidAt': text(second),
        'stationName': '演示停车占位费',
        'confidence': 0.42,
      },
    ];
    await _showOcrReview(
      drafts: enrichOcrDrafts(drafts, _all),
      recognizedAt: now,
      imageSha8: 'demo',
      isDemo: true,
    );
  }

  Future<void> _showOcrReview({
    required List<Map<String, dynamic>> drafts,
    required DateTime recognizedAt,
    required String imageSha8,
    required bool isDemo,
  }) async {
    if (!mounted) return;
    final String? action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x8C1B2233),
      builder: (BuildContext sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: OcrReviewSheet(
            drafts: drafts,
            records: _all,
            recognizedAt: recognizedAt,
            imageSha8: imageSha8,
            isDemo: isDemo,
            onCommit: (List<Map<String, dynamic>> rows) =>
                _commitOcr(rows, imageSha8: imageSha8, isDemo: isDemo),
            onReselectImage: () =>
                Navigator.of(sheetContext, rootNavigator: true).pop('reselect'),
            onManualEntry: () =>
                Navigator.of(sheetContext, rootNavigator: true).pop('manual'),
          ),
        );
      },
    );
    if (!mounted || action == null) return;
    if (action == 'reselect') {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      if (isDemo) {
        await _seedDemoOcr();
      } else {
        await _pickOcr();
      }
    } else if (action == 'manual') {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      await _openManualEntry();
    }
  }

  Future<bool> _commitOcr(
    List<Map<String, dynamic>> rows, {
    required String imageSha8,
    required bool isDemo,
  }) async {
    final AppStore? store = _store;
    if (store == null) return false;
    if (isDemo) {
      store.showToast('演示数据：已确认 ${rows.length} 笔补录（不落库）');
      return true;
    }
    final ChargesLedger? ledger = _ledger;
    if (ledger == null) {
      store.showToast('本地账本不可用，补录没有保存');
      return false;
    }
    try {
      final Map<String, dynamic> res = await ledger.commitReceipts(
        rows,
        imageSha8: imageSha8,
      );
      final Map<String, dynamic> data = _unwrap(res);
      final int inserted = v2Int(data['inserted']) ?? 0;
      final int linked = v2Int(data['linked']) ?? 0;
      final int unmatched = v2Int(data['unmatched']) ?? 0;
      final int invalid = v2Int(data['invalid']) ?? 0;
      if (invalid > 0 && inserted == 0) {
        store.showToast('金额无效或没识别出来，补录没有保存');
        return false;
      }
      if (unmatched > 0) {
        store.showToast('已记录 $inserted 笔，有 $unmatched 笔没找到对应充电 —— 去「待确认」指定一下');
      } else {
        store.showToast('已收下 $inserted 笔 · 已绑定 $linked 笔');
      }
      await _load();
      return true;
    } catch (_) {
      store.showToast('保存失败，请稍后再试');
      return false;
    }
  }

  Future<void> _showPayments() async {
    if (_payments.isEmpty || !mounted) return;
    final bool? changed = await showV2BottomSheet<bool>(
      context: context,
      title: '待确认金额',
      closeTitle: '完成',
      heightRatio: 0.74,
      hugContent: true,
      child: PaymentsSheet(
        payments: _payments,
        isDemo: _engineMock,
        onLink: _linkPayment,
        onUnlink: _unlinkPayment,
      ),
    );
    if (changed == true && mounted) await _load();
  }

  Future<bool> _linkPayment(String paymentId, String sessionId) async {
    final AppStore? store = _store;
    final ChargesLedger? ledger = _ledger;
    if (store == null || _engineMock || ledger == null) return false;
    try {
      await ledger.linkPayment(paymentId, sessionId);
      store.showToast('已绑定到这次充电');
      return true;
    } catch (_) {
      store.showToast('绑定失败，请稍后再试');
      return false;
    }
  }

  Future<bool> _unlinkPayment(String paymentId) async {
    final AppStore? store = _store;
    final ChargesLedger? ledger = _ledger;
    if (store == null || _engineMock || ledger == null) return false;
    try {
      await ledger.unlinkPayment(paymentId);
      store.showToast('已解绑，金额退回待确认');
      return true;
    } catch (_) {
      store.showToast('解绑失败，请稍后再试');
      return false;
    }
  }

  Map<String, dynamic> _manualPayload(Map<String, dynamic> result) {
    final Map<String, dynamic> payload = <String, dynamic>{
      'sessionId': result['sessionId'],
      'amount': result['amount'],
      'paidAt': result['paidAt'],
      'source': 'manual',
    };
    if (result['energyKwh'] != null) {
      payload['energyKwh'] = result['energyKwh'];
    }
    if (result['stationName'] != null) {
      payload['stationName'] = result['stationName'];
    }
    return payload;
  }

  Map<String, dynamic> _unwrap(Map<String, dynamic> response) {
    final Object? data = response['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    return response;
  }
}

String _guessMime(String name) {
  final String lower = name.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.heic') || lower.endsWith('.heif')) return 'image/heic';
  return 'image/jpeg';
}

class _SessionOption {
  const _SessionOption({
    required this.id,
    required this.label,
    required this.kwh,
    required this.startAt,
  });

  final String id;
  final String label;
  final double kwh;
  final DateTime? startAt;
}

/// 手写补录：金额、支付时间、电量、站点，字段与 Swift `ManualPaymentSheet` 对齐。
/// 保存后返回 `{sessionId, amount, paidAt, energyKwh, stationName}`（由调用方写入内存态）。
class _ManualPaymentSheet extends StatefulWidget {
  const _ManualPaymentSheet({required this.options, required this.initial});

  final List<_SessionOption> options;
  final _SessionOption initial;

  @override
  State<_ManualPaymentSheet> createState() => _ManualPaymentSheetState();
}

class _ManualPaymentSheetState extends State<_ManualPaymentSheet> {
  late _SessionOption _option = widget.initial;
  late final TextEditingController _amount = TextEditingController();
  late final TextEditingController _energy = TextEditingController(
    text: _option.kwh > 0 ? _option.kwh.toStringAsFixed(2) : '',
  );
  final TextEditingController _station = TextEditingController();
  late String _when = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _when = _dateText(_option.startAt ?? DateTime.now());
  }

  @override
  void dispose() {
    _amount.dispose();
    _energy.dispose();
    _station.dispose();
    super.dispose();
  }

  void _selectOption(_SessionOption next) {
    setState(() {
      _option = next;
      _energy.text = next.kwh > 0 ? next.kwh.toStringAsFixed(2) : '';
      if (next.startAt != null) _when = _dateText(next.startAt!);
    });
  }

  Future<void> _pickDateTime() async {
    String? picked;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) => V2DateTimePickerSheet(
        title: '支付时间',
        initialText: _when,
        onDone: (String text) => picked = text,
        onCancel: () => picked = null,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _when = picked!);
  }

  void _save() {
    final double? amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _error = '请填写大于 0 的实际支付金额');
      return;
    }
    final double? kwh = _energy.text.trim().isEmpty
        ? null
        : double.tryParse(_energy.text.trim());
    Navigator.of(context, rootNavigator: true).pop(<String, dynamic>{
      'sessionId': _option.id,
      'amount': amount,
      'paidAt': _when,
      'energyKwh': kwh,
      'stationName': _station.text.trim().isEmpty ? null : _station.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('对应流水', style: V2Type.label12.style(color: V2Color.text2)),
          const SizedBox(height: 6),
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: <Widget>[
                for (final _SessionOption option in widget.options)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _ChoiceChip(
                      label: option.label,
                      selected: option.id == _option.id,
                      onTap: () => _selectOption(option),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _FieldLabel('实际支付金额（元）'),
          _SheetField(
            controller: _amount,
            hint: '例如 68.50',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              _error!,
              style: V2Type.foot11.style(color: const Color(0xFFD14343)),
            ),
          ],
          const SizedBox(height: 12),
          _FieldLabel('支付时间'),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _pickDateTime,
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                color: const Color(0x99FFFFFF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(child: Text(_when, style: V2Type.body14m.style())),
                  V2Icon.named('ic-clock', size: 16, color: V2Color.text3),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _FieldLabel('本次电量（kWh）'),
                    _SheetField(
                      controller: _energy,
                      hint: '可留空',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _FieldLabel('站点名称'),
                    _SheetField(controller: _station, hint: '可留空'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(
                backgroundColor: V2Color.accent,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
              child: Text(
                '保存补录',
                style: V2Type.title14.style(color: Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '金额只保存在本次运行内存，不会上传账单图片到非识别服务。',
            style: V2Type.foot11.style(color: V2Color.text3),
          ),
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Text(text, style: V2Type.label12.style(color: V2Color.text2)),
    );
  }
}

class _SheetField extends StatelessWidget {
  const _SheetField({
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      onChanged: onChanged,
      style: V2Type.body14m.style(),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: V2Type.body14.style(color: V2Color.text3),
        filled: true,
        fillColor: const Color(0x99FFFFFF),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? V2Color.tintAccent : const Color(0x80FFFFFF),
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? V2Color.accent : V2Color.separator,
          width: selected ? 1 : 0.5,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          child: Text(
            label,
            style: V2Type.label12.style(
              color: selected ? V2Color.accent : V2Color.text2,
            ),
          ),
        ),
      ),
    );
  }
}

String _dateText(DateTime date) =>
    '${date.year}-${v2Pad2(date.month)}-${v2Pad2(date.day)} '
    '${v2Pad2(date.hour)}:${v2Pad2(date.minute)}';

class _ChargesSkeleton extends StatelessWidget {
  const _ChargesSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '正在获取充电流水',
      child: Column(
        children: <Widget>[
          for (int i = 0; i < 2; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: V2GlassCard(
                padding: const EdgeInsets.all(16),
                child: Container(
                  height: 56,
                  decoration: BoxDecoration(
                    color: V2Color.tintMuted,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyOrError extends StatelessWidget {
  const _EmptyOrError({
    required this.failed,
    required this.error,
    required this.onRetry,
  });

  final bool failed;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 22),
      child: Column(
        children: <Widget>[
          Text(
            failed ? '充电流水没有读到' : '这个月还没有充电记录',
            style: V2Type.emptyTitle.style(),
          ),
          const SizedBox(height: 6),
          Text(
            failed ? '可以稍后重试；也可以先看下面的附近充电站' : '充完电后，记录会自动出现在这里',
            textAlign: TextAlign.center,
            style: V2Type.emptyDesc.style(color: V2Color.text3),
          ),
          if (failed && error != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              error!,
              textAlign: TextAlign.center,
              style: V2Type.foot11.style(color: V2Color.text3),
            ),
          ],
          const SizedBox(height: 14),
          Material(
            color: V2Color.tintAccent,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: onRetry,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Text(
                  '重试',
                  style: V2Type.button14.style(color: V2Color.accent),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _shortWhen(Map<String, dynamic> row) {
  final String start = '${row['startTime'] ?? ''}';
  final String whenText = start.length >= 16
      ? '${start.substring(5, 10)} ${start.substring(11, 16)}'
      : start;
  final double minutes = v2Num(row['durationMin']) ?? 0;
  return minutes > 0 ? '$whenText · ${v2DurationText(minutes)}' : whenText;
}

class _MonthToken {
  const _MonthToken({required this.token, required this.label});
  final String token;
  final String label;
}

class _HeroSegmentSwitch extends StatelessWidget {
  const _HeroSegmentSwitch({
    required this.nearby,
    required this.onCharge,
    required this.onNearby,
  });

  final bool nearby;
  final VoidCallback onCharge;
  final VoidCallback onNearby;

  @override
  Widget build(BuildContext context) {
    Widget cell(String label, bool active, VoidCallback onTap) {
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(13),
              boxShadow: active
                  ? const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x240B1210),
                        offset: Offset(0, 2),
                        blurRadius: 6,
                      ),
                    ]
                  : null,
            ),
            child: Text(
              label,
              style: V2Type.label11
                  .copyWith(size: 11.5, weight: FontWeight.w600)
                  .style(
                    color: active ? V2Color.accent : const Color(0xFF2A3630),
                  ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 150,
      height: 32,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xE6F4F8F5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x40FFFFFF)),
      ),
      child: Row(
        children: <Widget>[
          cell('充电', !nearby, onCharge),
          cell('附近', nearby, onNearby),
        ],
      ),
    );
  }
}

class _ChargeStatCol extends StatelessWidget {
  const _ChargeStatCol({
    required this.label,
    required this.value,
    required this.unit,
    this.accent = false,
    this.number,
    this.decimals = 0,
    this.icon,
  });

  final String label;
  final String value;
  final String unit;
  final bool accent;
  final double? number;
  final int decimals;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final TextStyle valueStyle = V2Type.title14
        .copyWith(size: 18, weight: FontWeight.w700, tracking: -0.2)
        .style(color: accent ? V2Color.accent : V2Color.text1, tabular: true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          V2IconBadge(
            icon: icon!,
            size: 22,
            iconSize: 12,
            color: accent ? V2Color.accent : V2Color.text2,
            background: accent
                ? V2Color.tintAccent
                : V2Color.tintMuted.withValues(alpha: 0.6),
            radius: 7,
          ),
          const SizedBox(height: 6),
        ],
        Text(
          label,
          style: V2Type.label11
              .copyWith(size: 10, weight: FontWeight.w400)
              .style(color: V2Color.text2),
        ),
        const SizedBox(height: 4),
        if (number != null)
          V2CountUpText(
            value: number,
            decimals: decimals,
            placeholder: value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: valueStyle,
          )
        else
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: valueStyle,
          ),
        const SizedBox(height: 1),
        Text(
          unit,
          style: V2Type.label11
              .copyWith(size: 9.5, weight: FontWeight.w400)
              .style(color: V2Color.text3),
        ),
      ],
    );
  }
}

class _CostActionBtn extends StatelessWidget {
  const _CostActionBtn({
    required this.label,
    required this.primary,
    required this.onTap,
    this.enabled = true,
    this.muted = false,
  });

  final String label;
  final bool primary;
  final bool enabled;
  final bool muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Container(
        decoration: BoxDecoration(
          gradient: primary
              ? LinearGradient(
                  colors: <Color>[
                    V2Color.accent.withValues(alpha: 0.9),
                    V2Color.accent,
                  ],
                )
              : null,
          color: primary ? V2Color.accent : V2Color.tintAccent,
          borderRadius: BorderRadius.circular(14),
          boxShadow: primary
              ? <BoxShadow>[
                  BoxShadow(
                    color: V2Color.accent.withValues(alpha: 0.24),
                    offset: const Offset(0, 4),
                    blurRadius: 10,
                    spreadRadius: -2,
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: enabled ? onTap : null,
            child: SizedBox(
              height: 36,
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V2Type.label11
                      .copyWith(size: 11.5, weight: FontWeight.w600)
                      .style(
                        color: primary
                            ? Colors.white
                            : muted
                            ? V2Color.text3
                            : V2Color.accent,
                      ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChargeRowLine extends StatelessWidget {
  const _ChargeRowLine({
    required this.row,
    required this.amount,
    this.showDivider = true,
  });

  final Map<String, dynamic> row;
  final double? amount;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final double kwh = v2Num(row['energyKwh']) ?? 0;
    final double minutes = v2Num(row['durationMin']) ?? 0;
    final DateTime? st = v2ParseTime(row['startTime']);
    String line1;
    if (st != null) {
      final String s =
          '${v2Pad2(st.month)}-${v2Pad2(st.day)} ${v2Pad2(st.hour)}:${v2Pad2(st.minute)}';
      if (minutes > 0) {
        final DateTime en = st.add(Duration(minutes: minutes.round()));
        line1 =
            '$s ~ ${v2Pad2(en.month)}-${v2Pad2(en.day)} ${v2Pad2(en.hour)}:${v2Pad2(en.minute)}';
      } else {
        line1 = s;
      }
    } else {
      line1 = '${row['startTime'] ?? '--'}';
    }
    final String type = '${row['chargeTypeName'] ?? row['kindText'] ?? ''}'
        .trim();
    final String durText = v2DurationText(minutes);
    final String station = '${row['stationName'] ?? ''}'.trim();
    final String sub = <String>[
      if (durText != '--') durText,
      if (type.isNotEmpty) type else if (station.isNotEmpty) station,
      if (amount == null) '未补录',
    ].join(' · ');
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: showDivider
            ? Border(bottom: BorderSide(color: V2Color.separator, width: 1))
            : null,
      ),
      child: Row(
        children: <Widget>[
          V2IconBadge(
            icon: 'ic-bolt',
            size: 34,
            iconSize: 16,
            radius: 11,
            color: V2Color.accent,
            background: V2Color.tintAccent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  line1,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V2Type.label12
                      .copyWith(size: 11.5, weight: FontWeight.w600)
                      .style(color: V2Color.text1),
                ),
                const SizedBox(height: 4),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V2Type.label11
                      .copyWith(size: 10, weight: FontWeight.w400)
                      .style(
                        color: amount == null ? V2Color.warn : V2Color.text2,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              V2CountUpText(
                value: kwh,
                decimals: 2,
                suffix: ' kWh',
                style: V2Type.label12
                    .copyWith(size: 13, weight: FontWeight.w700)
                    .style(color: V2Color.text1, tabular: true),
              ),
              if (amount != null)
                V2CountUpText(
                  value: amount,
                  decimals: 2,
                  prefix: '¥',
                  style: V2Type.label11
                      .copyWith(size: 10.5, weight: FontWeight.w600)
                      .style(color: V2Color.accent),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

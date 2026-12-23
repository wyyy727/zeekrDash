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
import '../../theme/tokens.dart';
import '../../widgets/bottom_sheet.dart';
import '../../widgets/date_time_picker.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/login_wall.dart';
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
  bool _persisted = false;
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
        _persisted = snap.ledger;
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
    final DateTime now = DateTime.now();
    final String ym = _ym;
    final String label =
        '${ym.split('-')[0]}年${int.tryParse(ym.split('-')[1]) ?? now.month}月';
    final bool hasLoaded = _monthSummary != null || _all.isNotEmpty;
    final bool firstLoad = _loading && !hasLoaded;
    final bool hasData =
        hasLoaded && !(_failed && _all.isEmpty && _monthSummary == null);
    final Map<String, dynamic> stat = _stat;
    final int count = stat['count'] as int;
    final int pending = _payments
        .where((Map<String, dynamic> p) => p['status'] != 'matched')
        .length;

    return Column(
      children: <Widget>[
        V2TopBar(
          source: store.badgeSource,
          updatedAt: store.lastRefresh,
          trailing: store.needsLogin
              ? null
              : _MonthChip(label: label, onTap: _pickMonth),
        ),
        Expanded(
          child: store.needsLogin
              ? V2LoginWall(onGoSettings: widget.onGoSettings)
              : RefreshIndicator(
                  onRefresh: () async {
                    await store.refresh(reason: 'charges-pull');
                    await _load(forceSync: true);
                  },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: <Widget>[
                      if (firstLoad)
                        const _ChargesSkeleton()
                      else ...<Widget>[
                        if (hasData && count > 0)
                          _SumCard(stat: stat, accumulated: _accumulatedAmount),
                        if (!hasData || count == 0)
                          _EmptyOrError(
                            failed: _failed,
                            error: store.errorMessage,
                            onRetry: () async {
                              await store.refresh(reason: 'charges-retry');
                              await _load(forceSync: true);
                            },
                          ),
                        if (hasData && _failed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: V2StaleBanner(
                              text: '这一轮没读到最新流水，下面是上次读到的数据',
                              detail: null,
                              onRetry: () => unawaited(_load()),
                            ),
                          ),
                        const V2NearbyStationsCard(),
                        if (hasData && count > 0) ...<Widget>[
                          _CostCard(
                            stat: stat,
                            mock: store.usesMockClient,
                            ocrEnabled: AppScope.settingsOf(context).ocrEnabled,
                            persisted: _persisted,
                            pending: pending,
                            onManual: _openManualEntry,
                            onOcr: _pickOcr,
                            onPayments: _showPayments,
                          ),
                          const SizedBox(height: 12),
                          _RecordCard(
                            rows: _rows,
                            amountOf: _amountOf,
                            totalCount: count,
                            hasMore: _hasMore,
                            loadingMore: _loadingMore,
                            onLoadMore: _loadMore,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            store.lastRefresh == null
                                ? '更新于 --:--'
                                : '更新于 ${v2Hm(store.lastRefresh!)}',
                            style: V2Type.foot11.style(color: V2Color.text3),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '数据来自非官方接口，仅供参考',
                            style: V2Type.foot11.style(color: V2Color.text3),
                          ),
                        ],
                      ],
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
        ),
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

class _MonthChip extends StatelessWidget {
  const _MonthChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '选择月份，当前 $label',
      child: Material(
        color: V2Color.tintAccent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(label, style: V2Type.label12.style(color: V2Color.accent)),
                const SizedBox(width: 3),
                V2Icon.named('ic-chevron', size: 12, color: V2Color.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
                    color: const Color(0x8CFFFFFF),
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

class _SumCard extends StatelessWidget {
  const _SumCard({required this.stat, required this.accumulated});

  final Map<String, dynamic> stat;
  final double? accumulated;

  @override
  Widget build(BuildContext context) {
    final double kwh = (stat['totalKwh'] as num?)?.toDouble() ?? 0;
    final double? amount = (stat['amountTotal'] as num?)?.toDouble();
    final int count = stat['count'] as int? ?? 0;
    final int amountCount = stat['amountCount'] as int? ?? 0;
    final int unpriced = stat['unpricedCount'] as int? ?? 0;
    final double? avg = (stat['avgPowerKw'] as num?)?.toDouble();
    final int unpricedShow = amountCount > 0 ? unpriced : 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: V2GlassCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '本月充入电量',
                        style: V2Type.label12.style(color: V2Color.text2),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              v2Fmt(kwh, '%.1f'),
                              maxLines: 1,
                              style: V2Type.hero34.style(color: V2Color.text1),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'kWh',
                            style: V2Type.body14m.style(color: V2Color.text3),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          '本月金额',
                          style: V2Type.label12.style(color: V2Color.text2),
                        ),
                        const SizedBox(width: 6),
                        _AmountChip(amount: amount),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          '累计',
                          style: V2Type.label12.style(color: V2Color.text2),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          accumulated == null
                              ? '--'
                              : '¥${v2Fmt(accumulated!, '%.2f')}',
                          style: V2Type.stat15.style(color: V2Color.text1),
                        ),
                      ],
                    ),
                    if (unpricedShow > 0) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        '含 $unpricedShow 笔未补录',
                        style: V2Type.label11.style(color: V2Color.text3),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Text(
                  '$count 次充电',
                  style: V2Type.stat15.style(color: V2Color.info),
                ),
                const SizedBox(width: 20),
                Text(
                  avg == null ? '均值 -- kW' : '均值 ${v2Fmt(avg, '%.1f')} kW',
                  style: V2Type.stat15.style(color: V2Color.text1),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AmountChip extends StatelessWidget {
  const _AmountChip({required this.amount});

  final double? amount;

  @override
  Widget build(BuildContext context) {
    if (amount == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: V2Color.tintWarn,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text('未补录', style: V2Type.label11.style(color: V2Color.warn)),
      );
    }
    return Text(
      '¥${v2Fmt(amount!, '%.2f')}',
      style: V2Type.amt19.style(color: V2Color.text1),
    );
  }
}

class _CostCard extends StatelessWidget {
  const _CostCard({
    required this.stat,
    required this.mock,
    required this.ocrEnabled,
    required this.persisted,
    required this.pending,
    required this.onManual,
    required this.onOcr,
    required this.onPayments,
  });

  final Map<String, dynamic> stat;
  final bool mock;
  final bool ocrEnabled;
  final bool persisted;
  final int pending;
  final VoidCallback onManual;
  final VoidCallback onOcr;
  final VoidCallback onPayments;

  @override
  Widget build(BuildContext context) {
    final int amountCount = stat['amountCount'] as int? ?? 0;
    final int unpriced = stat['unpricedCount'] as int? ?? 0;
    final double? unit = (stat['unitPrice'] as num?)?.toDouble();
    final String badge = amountCount == 0
        ? '未补录'
        : unpriced > 0
        ? '已补录部分'
        : '已补全';
    return V2GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text('金额补录', style: V2Type.title14.style())),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Color(0x1F7B61FF),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badge,
                  style: V2Type.label11.style(color: V2Color.accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            amountCount == 0
                ? '极氪只给电量，不给金额 —— 车不知道电价，站点也不在充电记录里。补录后上面的「当月金额 / 累计」才会有数。'
                : '已补录 $amountCount 笔${unit == null ? '' : '，每度约 ¥${v2Fmt(unit, '%.2f')}'}；还有 $unpriced 笔未补。',
            style: V2Type.label12
                .copyWith(lineHeight: 19)
                .style(color: V2Color.text2),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              _PillButton(
                label: '识别账单',
                icon: 'ic-scan',
                primary: true,
                enabled: ocrEnabled,
                onTap: onOcr,
              ),
              const SizedBox(width: 8),
              _PillButton(label: '手写录入', icon: 'ic-money', onTap: onManual),
            ],
          ),
          if (pending > 0) ...<Widget>[
            const SizedBox(height: 10),
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onPayments,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      V2Icon.named('ic-money', size: 14, color: V2Color.accent),
                      const SizedBox(width: 4),
                      Text(
                        '待确认 $pending 笔金额 · 点此指定或解绑',
                        style: V2Type.label12.style(color: V2Color.accent),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (mock) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              '当前是演示数据：示例流水同样没有金额，补录只保存在本次运行内存里。',
              style: V2Type.label11
                  .copyWith(lineHeight: 17)
                  .style(color: V2Color.text3),
            ),
          ] else if (!persisted) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              '本机账本不可用：补录只保存在本次运行内存里，重启后会丢失。',
              style: V2Type.label11
                  .copyWith(lineHeight: 17)
                  .style(color: V2Color.ocrWarnText),
            ),
          ],
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.primary = false,
    this.enabled = true,
  });

  final String label;
  final String icon;
  final VoidCallback onTap;
  final bool primary;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final Color fg = primary ? Colors.white : V2Color.text1;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: primary ? V2Color.accent : const Color(0x80FFFFFF),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                V2Icon.named(icon, size: 14, color: fg),
                const SizedBox(width: 4),
                Text(label, style: V2Type.label12.style(color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({
    required this.rows,
    required this.amountOf,
    required this.totalCount,
    required this.hasMore,
    required this.loadingMore,
    required this.onLoadMore,
  });

  final List<Map<String, dynamic>> rows;
  final double? Function(Map<String, dynamic>) amountOf;
  final int totalCount;
  final bool hasMore;
  final bool loadingMore;
  final Future<void> Function() onLoadMore;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text('充电流水', style: V2Type.title14.style())),
              Text(
                '共 $totalCount 笔',
                style: V2Type.label11.style(color: V2Color.text3),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (int i = 0; i < rows.length; i++)
            _ChargeRecordRow(
              row: rows[i],
              last: i == rows.length - 1,
              amount: amountOf(rows[i]),
            ),
          if (hasMore) ...<Widget>[
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                onPressed: loadingMore ? null : onLoadMore,
                style: OutlinedButton.styleFrom(
                  foregroundColor: V2Color.accent,
                  side: BorderSide(
                    color: V2Color.accent.withValues(alpha: 0.35),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: loadingMore
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: V2Color.accent,
                        ),
                      )
                    : Text(
                        '加载更多（已显示 ${rows.length} / $totalCount）',
                        style: V2Type.label12.style(color: V2Color.accent),
                      ),
              ),
            ),
          ] else if (rows.isNotEmpty && totalCount > rows.length) ...<Widget>[
            const SizedBox(height: 8),
            Center(
              child: Text(
                '已显示 ${rows.length} / $totalCount 笔',
                style: V2Type.label11.style(color: V2Color.text3),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ChargeRecordRow extends StatelessWidget {
  const _ChargeRecordRow({
    required this.row,
    required this.last,
    required this.amount,
  });

  final Map<String, dynamic> row;
  final bool last;
  final double? amount;

  @override
  Widget build(BuildContext context) {
    final double kwh = v2Num(row['energyKwh']) ?? 0;
    final double minutes = v2Num(row['durationMin']) ?? 0;
    final double? power = minutes > 0 ? kwh / (minutes / 60) : null;
    final String name =
        '${row['stationName'] ?? row['chargeTypeName'] ?? row['kindText'] ?? '充电站'}';
    final bool estimated = row['amountSource'] == 'estimate';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: last
          ? null
          : BoxDecoration(
              border: Border(
                bottom: BorderSide(color: V2Color.separator, width: 0.5),
              ),
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _shortWhen(row),
                  style: V2Type.label12.style(color: V2Color.text3),
                ),
                const SizedBox(height: 4),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V2Type.label12.style(color: V2Color.text1),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    v2Fmt(kwh, '%.1f'),
                    style: V2Type.body15.style(color: V2Color.text1),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    'kWh',
                    style: V2Type.label11.style(color: V2Color.text3),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (power != null) ...<Widget>[
                    _MiniChip(text: '均 ${v2Fmt(power, '%.0f')} kW'),
                    const SizedBox(width: 4),
                  ],
                  if (amount != null)
                    Text(
                      '¥${v2Fmt(amount!, '%.2f')}${estimated ? ' 估算' : ''}',
                      style: V2Type.label11.style(color: V2Color.text2),
                    )
                  else
                    const _MiniChip(text: '未补录'),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: V2Color.tintWarn,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: V2Type.label11.style(color: V2Color.warn)),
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

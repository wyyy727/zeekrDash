import '../../shared/formatters.dart';
import 'charges_ledger.dart';

import 'package:zeekr_core/app_state.dart' show ZeekrClient;

/// 一页充电流水（汇总仍按所选月份的全部流水计算）。
class ChargesPageSlice {
  const ChargesPageSlice({
    required this.rows,
    required this.summary,
    required this.hasMore,
    required this.nextOffset,
  });

  final List<Map<String, dynamic>> rows;
  final Map<String, dynamic> summary;
  final bool hasMore;
  final int nextOffset;
}

/// 一次充电页加载的完整快照。
class ChargesSnapshot {
  const ChargesSnapshot({
    required this.all,
    required this.months,
    required this.payments,
    this.month,
    this.hasMore = false,
    this.nextOffset = 0,
    this.failed = false,
    this.ledger = false,
  });

  /// 已加载的流水（真链路只含第一页，后续页由 [ChargesEngine.loadPage] 追加）。
  final List<Map<String, dynamic>> all;
  final List<Map<String, dynamic>> months;
  final List<Map<String, dynamic>> payments;

  /// 真链路下服务端整月汇总（不含 `records`）；mock 为 null，由页面本地汇总。
  final Map<String, dynamic>? month;
  final bool hasMore;
  final int nextOffset;
  final bool failed;

  /// 是否来自 SQLite 账本（真链路）；false 表示页面内存的演示态。
  final bool ledger;
}

/// 充电数据装配：真链路走 `ChargesLedger`（SQLite + 服务端同步），
/// 演示走 `MockZeekrClient`，只读不落库。
class ChargesEngine {
  ChargesEngine({
    required this.client,
    required this.ledger,
    required this.mock,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ZeekrClient client;
  final ChargesLedger? ledger;
  final bool mock;
  final DateTime Function() _clock;

  bool _syncedOnce = false;
  String? _lastSyncDay;

  String _ym(String token) {
    if (token != 'currentMonth') return token;
    final DateTime now = _clock();
    return '${now.year}-${v2Pad2(now.month)}';
  }

  Future<ChargesSnapshot> load({
    bool forceSync = false,
    String month = 'currentMonth',
    int pageSize = 20,
  }) async {
    final ChargesLedger? l = ledger;
    // 只有演示数据源才允许读 MockZeekrClient；真链路账本打开失败时
    // 绝不能回退成演示流水，否则用户会把编的流水当成自己车的记录。
    if (l == null) {
      if (mock) return _loadMock();
      return const ChargesSnapshot(
        all: [],
        months: [],
        payments: [],
        failed: true,
        ledger: false,
      );
    }
    final DateTime now = _clock();
    final String today = '${now.year}-${v2Pad2(now.month)}-${v2Pad2(now.day)}';
    if (forceSync || !_syncedOnce || _lastSyncDay != today) {
      try {
        await l.syncSessions();
        _syncedOnce = true;
        _lastSyncDay = today;
      } catch (_) {
        // 同步冷却 / 网络失败不影响读本地账本；下次进页面再试。
      }
    }
    try {
      final Map<String, dynamic> monthsRes = await l.getMonths();
      final Map<String, dynamic> monthsData = _data(monthsRes);
      final List<Map<String, dynamic>> months = <Map<String, dynamic>>[];
      final Object? rawMonths = monthsData['months'];
      if (rawMonths is List) {
        for (final Object? m in rawMonths) {
          if (m is! Map) continue;
          final Map<String, dynamic> copy = Map<String, dynamic>.from(m);
          if ('${copy['yearMonth'] ?? ''}'.isEmpty) continue;
          months.add(copy);
        }
      }
      if (months.isNotEmpty) {
        String target = month.isEmpty ? 'currentMonth' : month;
        if (!months.any((Map<String, dynamic> m) => m['yearMonth'] == target)) {
          target =
              months.any(
                (Map<String, dynamic> m) => m['yearMonth'] == 'currentMonth',
              )
              ? 'currentMonth'
              : '${months.first['yearMonth']}';
        }
        final ChargesPageSlice slice = await loadPage(
          month: target,
          limit: pageSize,
          offset: 0,
        );
        List<Map<String, dynamic>> payments = const <Map<String, dynamic>>[];
        try {
          final Map<String, dynamic> p = _data(await l.listPayments());
          final Object? raw = p['payments'];
          if (raw is List) {
            payments = raw
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList(growable: false);
          }
        } catch (_) {}
        return ChargesSnapshot(
          all: slice.rows,
          months: months,
          payments: payments,
          month: slice.summary,
          hasMore: slice.hasMore,
          nextOffset: slice.nextOffset,
          ledger: true,
        );
      }
    } catch (_) {
      return const ChargesSnapshot(
        all: [],
        months: [],
        payments: [],
        failed: true,
        ledger: true,
      );
    }
    return const ChargesSnapshot(
      all: [],
      months: [],
      payments: [],
      failed: true,
      ledger: true,
    );
  }

  /// 取某月的一页流水。调用方负责把返回行追加到已加载列表。
  Future<ChargesPageSlice> loadPage({
    required String month,
    int limit = 20,
    int offset = 0,
  }) async {
    final ChargesLedger? l = ledger;
    if (l == null) {
      throw StateError('充电流水账本不可用');
    }
    final String token = month.isEmpty ? 'currentMonth' : month;
    final Map<String, dynamic> res = await l.getSessionsPage(
      yearMonth: token,
      limit: limit,
      offset: offset,
    );
    final Map<String, dynamic> d = _data(res);
    final String ym = _ym(token);
    final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
    final Object? records = d['records'];
    if (records is List) {
      for (final Object? item in records) {
        if (item is! Map) continue;
        final Map<String, dynamic> row = Map<String, dynamic>.from(item);
        row['yearMonth'] = ym;
        rows.add(row);
      }
    }
    final summary = Map<String, dynamic>.from(d)..remove('records');
    final int next = offset + rows.length;
    final bool hasMore = d['hasMore'] is bool
        ? d['hasMore'] as bool
        : (v2Int(d['totalCount']) ?? next) > next;
    return ChargesPageSlice(
      rows: rows,
      summary: summary,
      hasMore: hasMore,
      nextOffset: next,
    );
  }

  Future<ChargesSnapshot> _loadMock() async {
    try {
      final List<Map<String, dynamic>> raw = await client.getChargeSessions();
      final DateTime now = _clock();
      final String currentYm = '${now.year}-${v2Pad2(now.month)}';
      final Set<String> yms = <String>{
        currentYm,
        for (final Map<String, dynamic> r in raw)
          '${r['startTime'] ?? ''}'.length >= 7
              ? '${r['startTime']}'.substring(0, 7)
              : '',
      }..remove('');
      final List<String> sorted = yms.toList()..sort((a, b) => b.compareTo(a));
      final List<Map<String, dynamic>> months = <Map<String, dynamic>>[
        for (final String ym in sorted)
          <String, dynamic>{
            'yearMonth': ym == currentYm ? 'currentMonth' : ym,
            'label': ym == currentYm
                ? '本月'
                : '${ym.split('-')[0]}年${int.parse(ym.split('-')[1])}月',
          },
      ];
      return ChargesSnapshot(
        all: raw,
        months: months,
        payments: const <Map<String, dynamic>>[],
        ledger: false,
      );
    } catch (_) {
      return const ChargesSnapshot(
        all: [],
        months: [],
        payments: [],
        failed: true,
        ledger: false,
      );
    }
  }

  static Map<String, dynamic> _data(Map<String, dynamic> res) {
    final Object? d = res['data'];
    if (d is Map) return Map<String, dynamic>.from(d);
    return res;
  }

  void dispose() {
    ledger?.dispose();
  }
}

import 'dart:io' show Directory, File, Platform;

import 'package:path_provider/path_provider.dart';
import 'package:zeekr_core/zeekr_core.dart';

import 'trips_cache_base.dart';

/// 非 web 实现：仅此文件 import 全量 barrel（含 sqlite3 FFI）。
/// 条件导入保证 web 构建的可达图里没有本文件。
class _EnergyServiceCache implements TripsCache {
  _EnergyServiceCache(this._service, this._store);

  final EnergyService _service;
  final SqliteStore _store;

  @override
  Future<TripsFetch> getDailyEnergy({
    required int days,
    required String scope,
  }) async {
    final Map<String, dynamic> res = await _service.getDailyEnergy(
      days: days,
      scope: scope,
    );
    final Object? raw = res['data'];
    final Map<String, dynamic> data = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    return TripsFetch(
      data: data,
      cached: res['cached'] == true || data['fromCache'] == true,
    );
  }

  @override
  Future<TripsFetch> getMonthEnergy(String yearMonth) async {
    final Map<String, dynamic> res = await _service.getMonthEnergy(yearMonth);
    final Object? raw = res['data'];
    final Map<String, dynamic> data = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    return TripsFetch(data: data, cached: false);
  }

  @override
  void dispose() {
    _store.close();
  }
}

Future<TripsCache?> openTripsCache(ZeekrClient client) async {
  try {
    final Directory dir = await getApplicationSupportDirectory();
    final String sep = Platform.pathSeparator;
    final File file = File('${dir.path}${sep}zeekr_dash_ledger.sqlite');
    await file.parent.create(recursive: true);
    final SqliteStore store = SqliteStore(file.path);
    return _EnergyServiceCache(EnergyService(client, store), store);
  } catch (_) {
    // 桌面真机才有 SQLite；测试 / 无插件环境降级为内存缓存。
    return null;
  }
}

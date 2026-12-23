import 'dart:io' show Directory, File, Platform;

import 'package:path_provider/path_provider.dart';
import 'package:zeekr_core/zeekr_core.dart';

import 'charges_ledger_base.dart';

/// 非 web 实现：仅此文件 import 全量 barrel（含 sqlite3 FFI）。
/// 条件导入保证 web 构建的可达图里没有本文件。
class _SqliteLedger implements ChargesLedger {
  _SqliteLedger(this._service, this._store);

  final ChargesService _service;
  final SqliteStore _store;

  @override
  Future<Map<String, dynamic>> syncSessions() => _service.syncSessions();

  @override
  Future<Map<String, dynamic>> getSessions({String? yearMonth}) =>
      _service.getSessions(yearMonth: yearMonth);

  @override
  Future<Map<String, dynamic>> getSessionsPage({
    String? yearMonth,
    int limit = 20,
    int offset = 0,
  }) => _service.getSessionsPage(
    yearMonth: yearMonth,
    limit: limit,
    offset: offset,
  );

  @override
  Future<Map<String, dynamic>> getMonths() => _service.getMonths();

  @override
  Future<Map<String, dynamic>> listPayments() => _service.listPayments();

  @override
  Future<Map<String, dynamic>> commitReceipts(
    List<Map<String, dynamic>> rows, {
    String imageSha8 = '',
  }) => _service.commitReceipts(rows: rows, imageSha8: imageSha8);

  @override
  Future<Map<String, dynamic>> addManualPayment(Map<String, dynamic> payload) =>
      _service.addManualPayment(payload);

  @override
  Future<Map<String, dynamic>> linkPayment(
    String paymentId,
    String sessionId,
  ) => _service.linkPayment(paymentId, sessionId);

  @override
  Future<Map<String, dynamic>> unlinkPayment(String paymentId) =>
      _service.unlinkPayment(paymentId);

  @override
  void dispose() {
    _store.close();
  }
}

Future<ChargesLedger?> openChargesLedger(ZeekrClient client) async {
  try {
    final Directory dir = await getApplicationSupportDirectory();
    final String sep = Platform.pathSeparator;
    final File file = File('${dir.path}${sep}zeekr_dash_ledger.sqlite');
    await file.parent.create(recursive: true);
    final SqliteStore store = SqliteStore(file.path);
    return _SqliteLedger(ChargesService(client, store), store);
  } catch (_) {
    // 测试环境 / 缺少 SQLite 库：交给页面内存态兜底并显示提示。
    return null;
  }
}

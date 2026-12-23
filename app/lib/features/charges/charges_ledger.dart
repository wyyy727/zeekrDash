import 'package:zeekr_core/app_state.dart' show ZeekrClient;

import 'charges_ledger_base.dart';
import 'charges_ledger_stub.dart'
    if (dart.library.io) 'charges_ledger_io.dart'
    as impl;

export 'charges_ledger_base.dart';

/// 真链路（非 web）下打开本地 SQLite 账本；web 或不支持时返回 null，
/// 调用方降级为页面内存态，不阻塞其他页面。
Future<ChargesLedger?> openChargesLedger(ZeekrClient client) =>
    impl.openChargesLedger(client);

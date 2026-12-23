import 'package:zeekr_core/app_state.dart' show ZeekrClient;

import 'trips_cache_base.dart';

/// web / 测试环境没有 SQLite：只靠仓库层的内存 TTL 缓存。
Future<TripsCache?> openTripsCache(ZeekrClient client) async => null;

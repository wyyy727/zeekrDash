import 'package:zeekr_core/app_state.dart' show ZeekrClient;

import 'trips_cache_base.dart';
import 'trips_cache_stub.dart'
    if (dart.library.io) 'trips_cache_io.dart'
    as impl;
export 'trips_cache_base.dart';

/// 非 web 下打开能耗落库缓存（吃 `EnergyService` 的 SQLite 旧数据降级）；
/// web 返回 null，只用内存 TTL 缓存，不编造数据。
Future<TripsCache?> openTripsCache(ZeekrClient client) =>
    impl.openTripsCache(client);

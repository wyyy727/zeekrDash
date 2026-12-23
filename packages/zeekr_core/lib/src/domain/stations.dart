import 'dart:math' as math;

import '../adapters/haohan.dart';
import '../gateway/client_base.dart';
import '../store/sqlite_store.dart';

/// 球面距离（km）：气泡接口不返回距离，也不保证按距离排序。
double haversineKm(double lat1, double lng1, double lat2, double lng2) {
  const earthRadius = 6371.0;
  final phi1 = lat1 * math.pi / 180.0;
  final phi2 = lat2 * math.pi / 180.0;
  final dPhi = (lat2 - lat1) * math.pi / 180.0;
  final dLambda = (lng2 - lng1) * math.pi / 180.0;
  final a =
      math.pow(math.sin(dPhi / 2), 2) +
      math.cos(phi1) * math.cos(phi2) * math.pow(math.sin(dLambda / 2), 2);
  return 2 * earthRadius * math.asin(math.sqrt(a.toDouble()));
}

double _round2(num v) => (v * 100).round() / 100;

/// 附近充电站：极氪气泡拿列表（坐标只发极氪），浩汉只按 stationId 取价。
class StationsService {
  StationsService(
    this.client,
    this.store, {
    this.haohan,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ZeekrClient client;
  final SqliteStore store;
  final HaohanClient? haohan;
  final DateTime Function() _clock;

  static const cacheTtl = Duration(seconds: 300);
  static const priceConcurrency = 6;
  static const cacheMaxEntries = 256;
  static const priceBatchDefault = 20;
  static const priceScanMax = 30;

  final Map<String, (DateTime, List<Map<String, dynamic>>)> _stationCache = {};
  final Map<String, (DateTime, Map<String, dynamic>)> _priceCache = {};

  T? _cacheGet<T>(Map<String, (DateTime, T)> cache, String key) {
    final hit = cache[key];
    if (hit == null) return null;
    if (!hit.$1.isAfter(_clock())) {
      cache.remove(key);
      return null;
    }
    return hit.$2;
  }

  void _cachePut<T>(Map<String, (DateTime, T)> cache, String key, T value) {
    if (cache.length >= cacheMaxEntries) {
      final now = _clock();
      cache.removeWhere((_, entry) => !entry.$1.isAfter(now));
      if (cache.length >= cacheMaxEntries) {
        final keys = cache.keys.toList()
          ..sort((a, b) => cache[a]!.$1.compareTo(cache[b]!.$1));
        for (final k in keys.take(cacheMaxEntries ~/ 4)) {
          cache.remove(k);
        }
      }
    }
    cache[key] = (_clock().add(cacheTtl), value);
  }

  Future<List<Map<String, dynamic>>> _loadStations(
    double lat,
    double lng,
  ) async {
    final key = '${lat.toStringAsFixed(3)},${lng.toStringAsFixed(3)}';
    final cached = _cacheGet(_stationCache, key);
    if (cached != null) {
      return cached.map((e) => Map<String, dynamic>.from(e)).toList();
    }
    final raw = await client.getNearbyStations(lat, lng);
    final stations = raw.map((e) => Map<String, dynamic>.from(e)).toList();
    _cachePut(_stationCache, key, stations);
    return stations.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<bool> _enrich(List<Map<String, dynamic>> stations) async {
    if (client.isMock) {
      return stations.every(
        (item) => item['price'] is Map && (item['price'] as Map).isNotEmpty,
      );
    }
    final haohanClient = haohan;
    if (haohanClient == null || stations.isEmpty) return false;
    var priceOk = false;
    Future<void> enrichOne(Map<String, dynamic> item) async {
      final stationId = '${item['stationId'] ?? ''}';
      if (stationId.isEmpty) return;
      var detail = _cacheGet(_priceCache, stationId);
      if (detail == null) {
        try {
          detail = await haohanClient.getStationDetail(stationId);
        } catch (_) {
          detail = null;
        }
        if (detail != null) _cachePut(_priceCache, stationId, detail);
      }
      if (detail == null) return;
      item.addAll(mapHaohanStationInfo(detail));
      item['price'] = mapHaohanPrice(detail);
      priceOk = true;
    }

    var index = 0;
    Future<void> worker() async {
      while (index < stations.length) {
        final current = index++;
        await enrichOne(stations[current]);
      }
    }

    final workers = math.min(priceConcurrency, stations.length);
    await Future.wait(List.generate(workers, (_) => worker()));
    return priceOk;
  }

  bool _passesBasic(
    Map<String, dynamic> item,
    String? connector,
    bool selfOnly,
  ) {
    if (connector == 'dc' && ((item['dcCount'] as num?) ?? 0) == 0) {
      return false;
    }
    if (connector == 'ac' && ((item['acCount'] as num?) ?? 0) == 0) {
      return false;
    }
    if (selfOnly && item['selfOperate'] != true) return false;
    return true;
  }

  bool _passesPrice(
    Map<String, dynamic> item,
    double? maxPrice,
    bool parkFree,
  ) {
    if (maxPrice == null && !parkFree) return true;
    final price = item['price'];
    if (price is! Map) return false;
    if (maxPrice != null) {
      final total = price['totalPrice'];
      if (total is! num || total > maxPrice) return false;
    }
    if (parkFree && price['parkFree'] != true) return false;
    return true;
  }

  /// 附近站（距离升序；基本筛选先过滤，价格筛选后逐批扫描，最多扫 30 个候选）。
  Future<Map<String, dynamic>> getNearby({
    required double lat,
    required double lng,
    int limit = priceBatchDefault,
    int offset = 0,
    String? connector,
    bool selfOnly = false,
    double? maxPrice,
    bool parkFree = false,
  }) async {
    if (lat < -90 || lat > 90) throw ArgumentError('lat 取值范围为 -90–90');
    if (lng < -180 || lng > 180) throw ArgumentError('lng 取值范围为 -180–180');
    if (limit < 1 || limit > 50) throw ArgumentError('limit 取值范围为 1–50');
    if (offset < 0) throw ArgumentError('offset 不能为负');
    if (connector != null && connector != 'dc' && connector != 'ac') {
      throw ArgumentError('connector 只能为 dc 或 ac');
    }
    if (maxPrice != null && (maxPrice <= 0 || maxPrice > 20)) {
      throw ArgumentError('maxPrice 取值范围为 (0, 20]');
    }
    final stations = await _loadStations(lat, lng);
    final located = <Map<String, dynamic>>[];
    for (final item in stations) {
      final itemLat = item['lat'];
      final itemLng = item['lng'];
      if (itemLat is! num || itemLng is! num) continue;
      item['distanceKm'] = _round2(
        haversineKm(lat, lng, itemLat.toDouble(), itemLng.toDouble()),
      );
      located.add(item);
    }
    located.sort(
      (a, b) =>
          (a['distanceKm'] as double).compareTo(b['distanceKm'] as double),
    );
    final candidates = located
        .where((i) => _passesBasic(i, connector, selfOnly))
        .toList();
    final total = candidates.length;
    final needsPrice = maxPrice != null || parkFree;
    var priceAvailable = false;
    var nextOffset = offset;
    final picked = <Map<String, dynamic>>[];
    if (!needsPrice) {
      picked.addAll(candidates.skip(offset).take(limit));
      priceAvailable = await _enrich(picked);
      nextOffset = offset + picked.length;
    } else {
      var cursor = offset;
      final scanEnd = math.min(total, offset + priceScanMax);
      while (cursor < scanEnd && picked.length < limit) {
        final batch = candidates.skip(cursor).take(limit).toList();
        if (batch.isEmpty) break;
        final ok = await _enrich(batch);
        priceAvailable = priceAvailable || ok;
        var consumed = 0;
        for (final item in batch) {
          consumed++;
          if (_passesPrice(item, maxPrice, parkFree)) {
            picked.add(item);
            if (picked.length >= limit) break;
          }
        }
        cursor += consumed;
      }
      nextOffset = cursor;
    }
    return {
      'data': {
        'location': {'lat': lat, 'lng': lng},
        'total': total,
        'offset': offset,
        'nextOffset': nextOffset,
        'hasMore': nextOffset < total,
        'count': picked.length,
        'priceAvailable': priceAvailable,
        'priceFilterApplied': needsPrice,
        'stations': picked,
      },
    };
  }

  /// 单个站点详情（价格 + 实时动态）。
  Future<Map<String, dynamic>> getStation(String stationId) async {
    if (client.isMock) {
      final stations = await client.getNearbyStations(31.2304, 121.4737);
      final hit = stations.where((s) => s['stationId'] == stationId).toList();
      if (hit.isEmpty) throw StoreNotFound('站点不存在');
      return {
        'data': {'station': hit.first, 'dynamic': null},
      };
    }
    final haohanClient = haohan;
    if (haohanClient == null) throw StateError('获取站点详情失败');
    Map<String, dynamic>? detail;
    try {
      detail = await haohanClient.getStationDetail(stationId);
    } catch (_) {
      detail = null;
    }
    if (detail == null) throw StateError('获取站点详情失败');
    Map<String, dynamic>? live;
    try {
      live = await haohanClient.getStationDynamic(stationId);
    } catch (_) {
      live = null;
    }
    return {
      'data': {
        'station': <String, dynamic>{
          'stationId': stationId,
          ...mapHaohanStationInfo(detail),
          'price': mapHaohanPrice(detail),
        },
        'dynamic': live,
      },
    };
  }
}

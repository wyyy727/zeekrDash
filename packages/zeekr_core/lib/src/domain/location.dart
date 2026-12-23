import 'dart:io';
import 'dart:typed_data';

import '../adapters/tencent_map.dart';
import '../gateway/client_base.dart';
import '../store/sqlite_store.dart';

/// 车辆位置 / 当地天气 / 静态地图：坐标只来自极氪车况，第三方 key 缺失或用户关闭即降级。
class LocationService {
  LocationService(
    this.client,
    this.store, {
    this.mapClient,
    this.mapEnabled = true,
    this.mapCacheDir = '',
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ZeekrClient client;
  final SqliteStore store;
  final TencentMapClient? mapClient;
  final bool mapEnabled;
  final String mapCacheDir;
  final DateTime Function() _clock;

  static const positionTtl = Duration(seconds: 60);
  static const mapCacheMax = 20;

  DateTime? _posAt;
  Map<String, dynamic>? _posData;
  String _posVin = '';
  final Map<String, (Uint8List, String, DateTime)> _memoryMapCache = {};

  bool get mapAvailable =>
      mapEnabled && mapClient != null && mapClient!.available;

  /// 测试用：清掉内存里的位置缓存。
  void resetPositionCache() {
    _posAt = null;
    _posData = null;
    _posVin = '';
  }

  String coordKey(double lat, double lng, {int digits = 5}) =>
      '${lat.toStringAsFixed(digits)},${lng.toStringAsFixed(digits)}';

  Future<Map<String, dynamic>> _currentPosition(String? vin) async {
    final now = _clock();
    final key = vin ?? '';
    final cached = _posData;
    final at = _posAt;
    if (cached != null &&
        _posVin == key &&
        at != null &&
        now.difference(at) < positionTtl) {
      return cached;
    }
    final status = await client.getVehicleStatus(vin);
    final lat = status['latitude'];
    final lng = status['longitude'];
    final available = lat != null && lng != null;
    final data = <String, dynamic>{
      'available': available,
      'lat': lat,
      'lng': lng,
      'reportedAt': status['lastUpdateTs'],
    };
    if (!available) data['reason'] = '车辆尚未上报位置';
    _posAt = now;
    _posData = data;
    _posVin = key;
    return data;
  }

  Future<(Map<String, dynamic>?, bool)> _addressFor(
    double lat,
    double lng,
  ) async {
    final client = mapClient;
    if (!mapAvailable || client == null) return (null, false);
    final key = coordKey(lat, lng);
    Map<String, dynamic>? cached;
    try {
      cached = store.getGeocode(key);
    } catch (_) {
      cached = null;
    }
    if (cached != null &&
        cached['address'] is String &&
        (cached['address'] as String).isNotEmpty) {
      return (cached, true);
    }
    Map<String, dynamic>? data;
    try {
      data = await client.reverseGeocode(lat, lng);
    } catch (_) {
      data = null;
    }
    if (data != null &&
        data['address'] is String &&
        (data['address'] as String).isNotEmpty) {
      try {
        store.saveGeocode(key, data);
      } catch (_) {
        // 缓存写失败不影响返回。
      }
    }
    return (data, false);
  }

  /// 车辆位置（最后上报坐标 + 地址；无 key 时 address 为 null，mapAvailable=false）。
  Future<Map<String, dynamic>> getLocation({String? vin}) async {
    final position = await _currentPosition(vin);
    if (position['available'] != true) {
      return {
        'data': {...position, 'mapAvailable': false},
      };
    }
    Map<String, dynamic>? address;
    var fromCache = false;
    if (mapAvailable) {
      final lat = (position['lat'] as num).toDouble();
      final lng = (position['lng'] as num).toDouble();
      final (addr, cached) = await _addressFor(lat, lng);
      address = addr;
      fromCache = cached;
    }
    return {
      'data': {
        ...position,
        'address': address,
        'mapAvailable': mapAvailable,
        'addressFromCache': fromCache,
      },
    };
  }

  /// 车辆所在地的实时天气（「当地气温」，不是车外实测）；失败一律 available:false。
  Future<Map<String, dynamic>> getWeather({String? vin}) async {
    final position = await _currentPosition(vin);
    if (position['available'] != true) {
      return {
        'data': {'available': false, 'reason': '车辆尚未上报位置'},
      };
    }
    final client = mapClient;
    if (!mapAvailable || client == null) {
      return {
        'data': {'available': false, 'reason': '未配置 TENCENT_MAP_KEY'},
      };
    }
    Map<String, dynamic>? weather;
    try {
      weather = await client.weather(
        (position['lat'] as num).toDouble(),
        (position['lng'] as num).toDouble(),
      );
    } catch (_) {
      weather = null;
    }
    if (weather == null) {
      return {
        'data': {'available': false, 'reason': '天气查询失败'},
      };
    }
    return {
      'data': {'available': true, ...weather},
    };
  }

  String _mapStem(double lat, double lng, int width, int height, int zoom) {
    final key = coordKey(
      lat,
      lng,
      digits: 6,
    ).replaceAll(',', '_').replaceAll('.', 'p').replaceAll('-', 'm');
    return '${key}_${width}x$height'
        '_z$zoom';
  }

  (Uint8List, String)? _cachedMap(
    double lat,
    double lng,
    int width,
    int height,
    int zoom,
  ) {
    if (mapCacheDir.isEmpty) {
      final stem = _mapStem(lat, lng, width, height, zoom);
      for (final entry in _memoryMapCache.entries) {
        if (entry.key == '$stem.png' || entry.key == '$stem.jpg') {
          return (entry.value.$1, entry.value.$2);
        }
      }
      return null;
    }
    final stem = _mapStem(lat, lng, width, height, zoom);
    for (final (ext, mediaType) in [
      ('png', 'image/png'),
      ('jpg', 'image/jpeg'),
    ]) {
      final file = File('$mapCacheDir${Platform.pathSeparator}$stem.$ext');
      try {
        if (file.existsSync() && file.lengthSync() > 0) {
          return (file.readAsBytesSync(), mediaType);
        }
      } catch (_) {
        // 缓存读失败按未命中处理。
      }
    }
    return null;
  }

  void _storeMap(
    double lat,
    double lng,
    int width,
    int height,
    int zoom,
    Uint8List body,
    String contentType,
  ) {
    final ext = contentType.toLowerCase().contains('png') ? 'png' : 'jpg';
    final mediaType = ext == 'png' ? 'image/png' : 'image/jpeg';
    final stem = _mapStem(lat, lng, width, height, zoom);
    if (mapCacheDir.isEmpty) {
      if (_memoryMapCache.length >= mapCacheMax) {
        final oldest = _memoryMapCache.entries
            .reduce((a, b) => a.value.$3.isBefore(b.value.$3) ? a : b)
            .key;
        _memoryMapCache.remove(oldest);
      }
      _memoryMapCache['$stem.$ext'] = (body, mediaType, _clock());
      return;
    }
    try {
      final dir = Directory(mapCacheDir);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final file = File('$mapCacheDir${Platform.pathSeparator}$stem.$ext');
      file.writeAsBytesSync(body, flush: true);
      final files =
          dir
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.png') || f.path.endsWith('.jpg'))
              .toList()
            ..sort(
              (a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()),
            );
      if (files.length > mapCacheMax) {
        for (final old in files.take(files.length - mapCacheMax)) {
          try {
            old.deleteSync();
          } catch (_) {}
        }
      }
    } catch (_) {
      // 写缓存失败不影响出图。
    }
  }

  /// 静态地图缩略图；不可用或失败返回 null。命中本地缓存时不再外发坐标。
  Future<(Uint8List, String)?> getMapImage({
    String? vin,
    int width = 640,
    int height = 280,
    int zoom = 16,
  }) async {
    final position = await _currentPosition(vin);
    if (position['available'] != true) return null;
    final client = mapClient;
    if (!mapAvailable || client == null) return null;
    final lat = (position['lat'] as num).toDouble();
    final lng = (position['lng'] as num).toDouble();
    final w = width.clamp(50, 1680);
    final h = height.clamp(50, 1200);
    final z = zoom.clamp(4, 18);
    final cached = _cachedMap(lat, lng, w, h, z);
    if (cached != null) return cached;
    (Uint8List, String)? image;
    try {
      image = await client.staticMap(lat, lng, width: w, height: h, zoom: z);
    } catch (_) {
      image = null;
    }
    if (image == null) return null;
    _storeMap(lat, lng, w, h, z, image.$1, image.$2);
    return image;
  }
}

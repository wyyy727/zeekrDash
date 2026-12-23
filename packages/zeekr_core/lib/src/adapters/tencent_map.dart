import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// 腾讯位置服务（车辆位置卡）：逆地理编码、天气、静态地图。
///
/// 坐标就是 GCJ-02，与极氪返回同系，**不做任何坐标转换**。
/// 这是全项目唯一把「车在哪」发给第三方的地方：key 只留在 App 内，日志绝不打印坐标/地址。
/// 任何失败返回 null，由界面降级。
class TencentMapClient {
  TencentMapClient(this.key, {http.Client? httpClient})
    : _http = httpClient ?? http.Client(),
      _ownsHttp = httpClient == null;

  static const geocoderUrl = 'https://apis.map.qq.com/ws/geocoder/v1/';
  static const staticMapUrl = 'https://apis.map.qq.com/ws/staticmap/v2/';
  static const weatherUrl = 'https://apis.map.qq.com/ws/weather/v1/';
  static const _timeout = Duration(seconds: 10);
  static const _ttlSeconds = 600;
  static const _weatherTtlSeconds = 300;
  static const _maxImageEntries = 12;

  final String key;
  final http.Client _http;
  final bool _ownsHttp;
  final Map<String, (DateTime, Map<String, dynamic>?)> _addressCache = {};
  final Map<String, (DateTime, Map<String, dynamic>?)> _weatherCache = {};
  final Map<String, (DateTime, (Uint8List, String)?)> _imageCache = {};

  /// 未配置 key 时整体不可用（不请求、不报错）。
  bool get available => key.trim().isNotEmpty;

  String _grid(num? value, [int digits = 5]) =>
      value == null ? '-' : value.toStringAsFixed(digits);

  /// 坐标 → 地址（只保界面要用的字段），失败返回 null。
  Future<Map<String, dynamic>?> reverseGeocode(double lat, double lng) async {
    if (!available) return null;
    final cacheKey = '${_grid(lat)},${_grid(lng)}';
    final hit = _addressCache[cacheKey];
    if (hit != null && hit.$1.isAfter(DateTime.now())) return hit.$2;
    try {
      final payload = await _getJson(geocoderUrl, {
        'location': '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}',
        'key': key,
        'get_poi': '0',
      });
      if (payload == null) return null;
      final result =
          (payload['result'] as Map?)?.cast<String, dynamic>() ?? const {};
      final component =
          (result['address_component'] as Map?)?.cast<String, dynamic>() ??
          const {};
      final formatted =
          (result['formatted_addresses'] as Map?)?.cast<String, dynamic>() ??
          const {};
      final data = <String, dynamic>{
        'address': result['address'],
        'recommend': formatted['recommend'],
        'province': component['province'],
        'city': component['city'],
        'district': component['district'],
        'street': component['street'],
      };
      _addressCache[cacheKey] = (
        DateTime.now().add(const Duration(seconds: _ttlSeconds)),
        data,
      );
      return data;
    } catch (_) {
      return null; // 只吞异常，不打印文本（可能包含 key 与坐标）
    }
  }

  /// 坐标 → 当地实时天气。⚠️ 文案写「当地气温」，不是车外实测温度。
  Future<Map<String, dynamic>?> weather(double lat, double lng) async {
    if (!available) return null;
    final cacheKey = '${_grid(lat)},${_grid(lng)}';
    final hit = _weatherCache[cacheKey];
    if (hit != null && hit.$1.isAfter(DateTime.now())) return hit.$2;
    try {
      final payload = await _getJson(weatherUrl, {
        'location': '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}',
        'key': key,
      });
      if (payload == null) return null;
      final realtime =
          ((payload['result'] as Map?)?['realtime'] as List?) ?? const [];
      final current = realtime.isNotEmpty && realtime.first is Map
          ? (realtime.first as Map).cast<String, dynamic>()
          : const <String, dynamic>{};
      final infos =
          (current['infos'] as Map?)?.cast<String, dynamic>() ?? const {};
      final temperature = infos['temperature'];
      if (temperature == null) return null; // 「--」比 0℃ 诚实
      final data = <String, dynamic>{
        'temperature': temperature,
        'weather': infos['weather'],
        'humidity': infos['humidity'],
        'windDirection': infos['wind_direction'],
        'windPower': infos['wind_power'],
        'city': current['city'],
        'district': current['district'],
        'updateTime': current['update_time'],
      };
      _weatherCache[cacheKey] = (
        DateTime.now().add(const Duration(seconds: _weatherTtlSeconds)),
        data,
      );
      return data;
    } catch (_) {
      return null;
    }
  }

  /// 静态地图（含大号红点标记）。返回 (字节, content-type)，失败 null。
  Future<(Uint8List, String)?> staticMap(
    double lat,
    double lng, {
    int width = 640,
    int height = 280,
    int zoom = 16,
    int scale = 2,
  }) async {
    if (!available) return null;
    width = width.clamp(50, 1680);
    height = height.clamp(50, 1200);
    zoom = zoom.clamp(4, 18);
    scale = scale >= 2 ? 2 : 1;
    final cacheKey =
        '${_grid(lat, 6)},${_grid(lng, 6)}|${width}x$height|$zoom|$scale';
    final hit = _imageCache[cacheKey];
    if (hit != null && hit.$1.isAfter(DateTime.now())) return hit.$2;
    final params = {
      'center': '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}',
      'zoom': '$zoom',
      'size': '$width*$height',
      'scale': '$scale',
      'maptype': 'roadmap',
      'markers':
          'size:large|color:red|${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}',
      'key': key,
    };
    try {
      final uri = Uri.parse(staticMapUrl).replace(queryParameters: params);
      final resp = await _http.get(uri).timeout(_timeout);
      if (resp.statusCode < 200 || resp.statusCode >= 300) return null;
      final contentType = (resp.headers['content-type'] ?? '')
          .split(';')
          .first
          .trim();
      if (!contentType.startsWith('image/')) return null; // 出错时腾讯返回 JSON
      final image = (Uint8List.fromList(resp.bodyBytes), contentType);
      if (_imageCache.length >= _maxImageEntries) {
        final oldest = _imageCache.entries
            .reduce((a, b) => a.value.$1.isBefore(b.value.$1) ? a : b)
            .key;
        _imageCache.remove(oldest);
      }
      _imageCache[cacheKey] = (
        DateTime.now().add(const Duration(seconds: _ttlSeconds)),
        image,
      );
      return image;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _getJson(
    String url,
    Map<String, String> params,
  ) async {
    final uri = Uri.parse(url).replace(queryParameters: params);
    final resp = await _http.get(uri).timeout(_timeout);
    if (resp.statusCode < 200 || resp.statusCode >= 300) return null;
    final payload = jsonDecode(utf8.decode(resp.bodyBytes));
    if (payload is! Map || payload['status'] != 0) return null;
    return payload.cast<String, dynamic>();
  }

  void close() {
    if (_ownsHttp) _http.close();
  }
}

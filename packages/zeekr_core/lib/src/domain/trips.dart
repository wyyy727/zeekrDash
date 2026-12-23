import '../gateway/client_base.dart';
import '../gateway/live_client.dart';
import '../store/sqlite_store.dart';

/// 行程列表：300s TTL 缓存 + 回源失败降级旧缓存；mock 永不落库。
class TripsService {
  TripsService(this.client, this.store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final ZeekrClient client;
  final SqliteStore store;
  final DateTime Function() _clock;

  static const cacheTtl = Duration(seconds: 300);
  final Map<String, DateTime> _lastRefresh = {};

  String _resolveVin(String? vin) {
    if (vin != null && vin.isNotEmpty) return vin;
    if (client is LiveZeekrClient) {
      return (client as LiveZeekrClient).activeVin ?? '';
    }
    return '';
  }

  bool _isFresh(String? vin, int days) {
    final at = _lastRefresh['${_resolveVin(vin)}:$days'];
    if (at == null) return false;
    return _clock().difference(at) < cacheTtl;
  }

  Future<Map<String, dynamic>> getTrips({
    int days = 30,
    String? vin,
    bool force = false,
  }) async {
    if (days < 1 || days > 365) throw ArgumentError('days 取值范围为 1–365');
    final cached = client.isMock
        ? <Map<String, dynamic>>[]
        : store.listTrips(days: days);
    if (cached.isNotEmpty && !force && _isFresh(vin, days)) {
      return {'data': cached, 'cached': true};
    }
    List<Map<String, dynamic>> trips;
    try {
      trips = await client.getTrips(vin: vin, days: days);
    } catch (_) {
      if (cached.isNotEmpty) {
        return {'data': cached, 'cached': true, 'stale': true};
      }
      rethrow;
    }
    if (trips.isNotEmpty && !client.isMock) {
      try {
        store.saveTrips(trips);
      } catch (_) {
        // 落库失败不影响本次展示。
      }
    }
    _lastRefresh['${_resolveVin(vin)}:$days'] = _clock();
    return {'data': trips.isNotEmpty ? trips : cached};
  }
}

import 'dart:math' as math;

const double _a = 6378245.0;
const double _ee = 0.00669342162296594323;

bool outOfChina(double lng, double lat) {
  return !(lng > 73.66 && lng < 135.05 && lat > 3.86 && lat < 53.55);
}

double _transformLat(double x, double y) {
  var ret =
      -100.0 +
      2.0 * x +
      3.0 * y +
      0.2 * y * y +
      0.1 * x * y +
      0.2 * math.sqrt(x.abs());
  ret +=
      (20.0 * math.sin(6.0 * x * math.pi) +
          20.0 * math.sin(2.0 * x * math.pi)) *
      2.0 /
      3.0;
  ret +=
      (20.0 * math.sin(y * math.pi) + 40.0 * math.sin(y / 3.0 * math.pi)) *
      2.0 /
      3.0;
  ret +=
      (160.0 * math.sin(y / 12.0 * math.pi) +
          320.0 * math.sin(y * math.pi / 30.0)) *
      2.0 /
      3.0;
  return ret;
}

double _transformLng(double x, double y) {
  var ret =
      300.0 +
      x +
      2.0 * y +
      0.1 * x * x +
      0.1 * x * y +
      0.1 * math.sqrt(x.abs());
  ret +=
      (20.0 * math.sin(6.0 * x * math.pi) +
          20.0 * math.sin(2.0 * x * math.pi)) *
      2.0 /
      3.0;
  ret +=
      (20.0 * math.sin(x * math.pi) + 40.0 * math.sin(x / 3.0 * math.pi)) *
      2.0 /
      3.0;
  ret +=
      (150.0 * math.sin(x / 12.0 * math.pi) +
          300.0 * math.sin(x / 30.0 * math.pi)) *
      2.0 /
      3.0;
  return ret;
}

double _round6(double value) => (value * 1e6).roundToDouble() / 1e6;

/// WGS-84 → GCJ-02，返回 (纬度, 经度)。
(double, double) wgs84ToGcj02(double lat, double lng) {
  if (outOfChina(lng, lat)) return (lat, lng);
  var dlat = _transformLat(lng - 105.0, lat - 35.0);
  var dlng = _transformLng(lng - 105.0, lat - 35.0);
  final radlat = lat / 180.0 * math.pi;
  var magic = math.sin(radlat);
  magic = 1 - _ee * magic * magic;
  final sqrtmagic = math.sqrt(magic);
  dlat = (dlat * 180.0) / ((_a * (1 - _ee)) / (magic * sqrtmagic) * math.pi);
  dlng = (dlng * 180.0) / (_a / sqrtmagic * math.cos(radlat) * math.pi);
  return (_round6(lat + dlat), _round6(lng + dlng));
}

/// GCJ-02 → WGS-84 近似反解（与 Python 的一次迭代公式一致）。
(double, double) gcj02ToWgs84(double lat, double lng) {
  if (outOfChina(lng, lat)) return (lat, lng);
  final (glat, glng) = wgs84ToGcj02(lat, lng);
  return (_round6(lat * 2 - glat), _round6(lng * 2 - glng));
}

import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;

import '../coords.dart';
import '../json_types.dart';
import '../numeric.dart';

// ───────────────────────── 通用小工具（对齐 Python float/bool 容错语义） ─────────────────────────

double _roundTo(double value, int digits) =>
    value.isFinite ? roundHalfEven(value, digits) : value;

/// Python `float(value)` 的常见情形；不可转返回 null。
double? tryFloat(Object? value) {
  if (value == null) return null;
  if (value is bool) return value ? 1.0 : 0.0;
  if (value is num) return value.toDouble();
  if (value is String) {
    final t = value.trim();
    if (t.isEmpty) return null;
    final lower = t.toLowerCase();
    if (lower == 'true') return 1.0;
    if (lower == 'false') return 0.0;
    return double.tryParse(t) ?? _parseSpecialFloat(lower);
  }
  return null;
}

double? _parseSpecialFloat(String lower) {
  if (lower == 'nan') return double.nan;
  if (lower == 'inf' || lower == '+inf' || lower == 'infinity') {
    return double.infinity;
  }
  if (lower == '-inf' || lower == '-infinity') return double.negativeInfinity;
  return null;
}

double? asFloat(Object? value, {int digits = 2}) {
  final parsed = tryFloat(value);
  if (parsed == null) return null;
  if (parsed.isNaN || parsed.isInfinite) return parsed;
  return _roundTo(parsed, digits);
}

bool? asBool(Object? value) {
  if (value == null) return null;
  if (value is bool) return value;
  if (value is num) return value != 0;
  final text = pyStr(value).toLowerCase();
  if (const {'true', '1', 'yes', 'on'}.contains(text)) return true;
  if (const {'false', '0', 'no', 'off'}.contains(text)) return false;
  return null;
}

double? _rawFloat(Object? value) => tryFloat(value);

double _numOrZero(Object? value) => tryFloat(value) ?? 0.0;

Object? _at(List<dynamic>? list, int index) =>
    list != null && index < list.length ? list[index] : null;

List<dynamic>? _asList(Object? value) => value is List ? value : null;

// ───────────────────────── 车辆列表 ─────────────────────────

const Map<String, String> _seriesNames = {
  'BX1E': '极氪 X',
  'DC1E': '极氪 001',
  'EX1E': '极氪 007',
  'CM1E': '极氪 009',
  'BC1E': '极氪 7X',
};

List<JsonMap> extractVehicleList(Object? payload) {
  if (payload is! Map) return const [];
  var data = payload['data'];
  if (!pyTruthy(data)) data = payload;
  Object? source;
  if (data is Map) {
    for (final key in const [
      'list',
      'records',
      'vehicleList',
      'vehicles',
      'items',
    ]) {
      final candidate = data[key];
      if (candidate is List) {
        source = candidate;
        break;
      }
    }
  } else if (data is List) {
    source = data;
  }
  if (source is! List) return const [];
  return [
    for (final item in source)
      if (item is Map) normalizeVehicle(item),
  ];
}

JsonMap normalizeVehicle(Map raw) {
  final entry = raw['entry'] is Map ? raw['entry'] as Map : raw;
  var model = entry['modelName'] is String ? entry['modelName'] as String : '';
  if (model.endsWith('-')) model = model.substring(0, model.length - 1);

  String series = '';
  for (final key in const [
    'appModelCode',
    'appInnerCode',
    'appYearCode',
    'seriesCodeVs',
  ]) {
    final v = entry[key];
    if (pyTruthy(v)) {
      series = pyStr(v).split('-').first;
      break;
    }
  }
  return {
    'vin': pyTruthy(entry['vin'])
        ? pyStr(entry['vin'])
        : (pyTruthy(entry['vehicleId']) ? pyStr(entry['vehicleId']) : ''),
    'nickname': pyTruthy(entry['nickName'])
        ? pyStr(entry['nickName'])
        : (pyTruthy(entry['nickname']) ? pyStr(entry['nickname']) : ''),
    'plateNo': pyTruthy(entry['plateNo']) ? pyStr(entry['plateNo']) : '',
    'modelName': _seriesNames[series] ?? (model.isNotEmpty ? model : '极氪'),
    'isOwner': entry['isOwner'] is bool
        ? entry['isOwner'] as bool
        : pyTruthy(entry['isOwner']),
  };
}

// ───────────────────────── 车况归一化（别名 / 叶子索引） ─────────────────────────

String _compact(String path) => path.replaceAll(RegExp(r'[^a-z0-9]'), '');

Map<String, dynamic> _walkLeaves(Object? node, [String prefix = '']) {
  final leaves = <String, dynamic>{};
  void walk(Object? value, String path) {
    if (value is Map) {
      value.forEach((k, v) {
        final key = pyStr(k).toLowerCase();
        walk(v, path.isEmpty ? key : '$path.$key');
      });
    } else if (value is List) {
      for (var i = 0; i < value.length; i++) {
        walk(value[i], '$path[$i]');
      }
    } else {
      // Python: node not in (None, "", []) —— false / 0 保留。
      if (path.isNotEmpty && value != null && value != '') {
        leaves.putIfAbsent(path, () => value);
      }
    }
  }

  walk(node, prefix);
  return leaves;
}

class _StatusCodec {
  _StatusCodec(Map payload)
    : leaves = _walkLeaves(
        pyTruthy(payload['data']) ? payload['data'] : payload,
      ) {
    compactLeaves = {for (final e in leaves.entries) _compact(e.key): e.value};
  }

  final Map<String, dynamic> leaves;
  late final Map<String, dynamic> compactLeaves;

  Object? pick(List<String> aliases, {List<String> exclude = const []}) {
    final excluded = exclude.map(_compact).toList();
    for (final alias in aliases) {
      final key = _compact(alias);
      if (key.isEmpty) continue;
      if (compactLeaves.containsKey(key)) return compactLeaves[key];
      for (final entry in compactLeaves.entries) {
        if (excluded.any(entry.key.endsWith)) continue;
        if (entry.key.endsWith(key)) return entry.value;
      }
    }
    return null;
  }
}

/// 逐字段对照 Python `_normalize_status`。返回 JSON 可编码的 Map。
JsonMap normalizeStatus(Map payload, String vin) {
  final c = _StatusCodec(payload);

  final soc = asFloat(
    c.pick(
      ['electricvehiclestatuschargelevel', 'chargelevel'],
      exclude: const ['mainbatterystatuschargelevel'],
    ),
  );
  final battery12vLevel = asFloat(
    c.pick([
      'maintenancestatusmainbatterystatuschargelevel',
      'mainbatterystatuschargelevel',
    ]),
  );
  final chargeCurrent = asFloat(c.pick(['chargeiact', 'chargecurrent']));
  final chargeVoltage = asFloat(c.pick(['chargeuact', 'chargevoltage']));

  final latRaw = _rawFloat(c.pick(['latitude', 'poslat']));
  final lonRaw = _rawFloat(c.pick(['longitude', 'poslon']));
  double? lat;
  double? lon;
  if (latRaw != null && lonRaw != null) {
    for (final divisor in const [3600000.0, 10000000.0, 1000000.0, 1.0]) {
      final candidateLat = latRaw / divisor;
      if (candidateLat.abs() > 3.0 && candidateLat.abs() < 54.0) {
        lat = _roundTo(candidateLat, 6);
        lon = _roundTo(lonRaw / divisor, 6);
        break;
      }
    }
  }
  if (lat != null && lon != null) {
    final marsFlag = asBool(c.pick(['marscoordinates']));
    if (marsFlag == false) {
      final (convertedLat, convertedLon) = wgs84ToGcj02(lat, lon);
      lat = convertedLat;
      lon = convertedLon;
    }
  }

  bool? isLocked;
  final lockRaw = c.pick(['lockstatus', 'centrallockingstatus']);
  if (lockRaw != null) {
    final parsed = tryFloat(lockRaw);
    isLocked = parsed != null ? parsed != 0 : asBool(lockRaw);
  }

  final ttc = asFloat(c.pick(['timetofullycharged']));
  final double? minutesToFull = ttc == null || ttc >= 2047 ? null : ttc;

  bool? isCharging;
  if (chargeCurrent != null && chargeVoltage != null) {
    isCharging = chargeCurrent * chargeVoltage > 500;
  }
  double? chargePowerKw = _normalizePower(
    c.pick(['chargepowerkw', 'chargepower']),
  );
  if (chargePowerKw == null && chargeCurrent != null && chargeVoltage != null) {
    chargePowerKw = _roundTo(chargeCurrent * chargeVoltage / 1000, 2);
  }

  Map<String, bool?>? windows;
  final doors = {
    'frontLeft': asBool(
      c.pick([
        'dooropenstatusdriver',
        'leftfrontdoorstatus',
        'doorstatusfrontleft',
      ]),
    ),
    'frontRight': asBool(
      c.pick([
        'dooropenstatuspassenger',
        'rightfrontdoorstatus',
        'doorstatusfrontright',
      ]),
    ),
    'rearLeft': asBool(
      c.pick([
        'dooropenstatusdriverrear',
        'leftbackdoorstatus',
        'leftbehinddoorstatus',
      ]),
    ),
    'rearRight': asBool(
      c.pick([
        'dooropenstatuspassengerrear',
        'rightbackdoorstatus',
        'rightbehinddoorstatus',
      ]),
    ),
  };
  final windowsAll = {
    'driver': asBool(c.pick(['winstatusdriver', 'leftfrontwindowstatus'])),
    'passenger': asBool(
      c.pick(['winstatuspassenger', 'rightfrontwindowstatus']),
    ),
    'rearLeft': asBool(
      c.pick([
        'winstatusdriverrear',
        'leftbackwindowstatus',
        'leftbehindwindowstatus',
      ]),
    ),
    'rearRight': asBool(
      c.pick([
        'winstatuspassengerrear',
        'rightbackwindowstatus',
        'rightbehindwindowstatus',
      ]),
    ),
  };
  windows = windowsAll.values.any((v) => v == null) ? null : windowsAll;

  final tyreWarnings = [
    asBool(c.pick(['tyreprewarningdriver', 'leftfronttyrepressurealert'])),
    asBool(c.pick(['tyreprewarningpassenger', 'rightfronttyrepressurealert'])),
    asBool(
      c.pick([
        'tyreprewarningdriverrear',
        'leftbacktyrepressurealert',
        'leftbehindtyrepressurealert',
      ]),
    ),
    asBool(
      c.pick([
        'tyreprewarningpassengerrear',
        'rightbacktyrepressurealert',
        'rightbehindtyrepressurealert',
      ]),
    ),
  ];
  final meaningfulWarnings = tyreWarnings.where((v) => v != null).toList();
  final bool? tyreWarning = meaningfulWarnings.isEmpty
      ? null
      : meaningfulWarnings.any((v) => v!);

  final lastUpdateRaw = asFloat(c.pick(['updatetime']));
  final lastUpdateTs = lastUpdateRaw != null && lastUpdateRaw > 1e12
      ? pyLocalDateTime(lastUpdateRaw.round())
      : pyLocalDateTime(DateTime.now().millisecondsSinceEpoch);

  // 官方 APK VehicleStatusManagerExtKt.isAcOpen：environmentStatus.ACState == 1
  // （不是 preClimateActive，后者只是预约/预空调激活标志）。
  final acStateRaw = c.pick(['environmentstatusacstate', 'acstate']);
  final bool? acStateOn = acStateRaw == null
      ? null
      : (acStateRaw is num
            ? acStateRaw == 1
            : (acStateRaw == true || pyStr(acStateRaw).trim() == '1'));
  // 官方 isAcUpdateTimeOut 依据 environmentStatus.temperatureUpdateTime（epoch ms）。
  final climateUpdateTime = tryFloat(
    c.pick(['environmentstatustemperatureupdatetime', 'temperatureupdatetime']),
  );
  // 顺带提取车机 OS 版本（若有 displayVersion 字段），供 ZAF/RCE 选路。
  final displayVersionRaw = c.pick([
    'displayversion',
    'osversion',
    'vehicleosversion',
  ]);
  final displayVersion =
      (displayVersionRaw is String && displayVersionRaw.isNotEmpty)
      ? displayVersionRaw
      : null;

  return {
    'vin': vin,
    'nickname': '',
    'plateNo': '',
    'modelName': '极氪 001',
    'soc': soc,
    'rangeKm': asFloat(
      c.pick(['distancetoemptyonbatteryonly', 'distancetoempty']),
    ),
    'odometerKm': asFloat(c.pick(['odometer', 'totalmileage'])),
    'battery12vVoltage': asFloat(
      c.pick(['mainbatterystatusvoltage', '12vvoltage']),
    ),
    'battery12vLevel': battery12vLevel,
    'isCharging': isCharging,
    'isPlugged': asBool(
      c.pick(['statusofchargerconnection', 'chargegunstatus']),
    ),
    'chargePowerKw': chargePowerKw,
    'chargeVoltage': chargeVoltage,
    'chargeCurrent': chargeCurrent,
    'minutesToFull': minutesToFull,
    'chargeLimit': asFloat(c.pick(['chargelimit', 'soclimit'])),
    'isLocked': isLocked,
    'doors': doors,
    'windows': windows,
    'trunkOpen': asBool(
      c.pick([
        'trunkstatus',
        'trunkopenstatus',
        'trunkupperopenstatus',
        'trunkloweropenstatus',
      ]),
    ),
    'frunkOpen': asBool(c.pick(['enginehoodopenstatus', 'frunkopenstatus'])),
    'tyreFrontLeft': asFloat(
      c.pick([
        'leftfronttyrepressure',
        'tyrestatusdriver',
        'tyrepressurefrontleft',
      ]),
    ),
    'tyreFrontRight': asFloat(
      c.pick([
        'rightfronttyrepressure',
        'tyrestatuspassenger',
        'tyrepressurefrontright',
      ]),
    ),
    'tyreRearLeft': asFloat(
      c.pick([
        'leftbacktyrepressure',
        'leftbehindtyrepressure',
        'tyrestatusdriverrear',
      ]),
    ),
    'tyreRearRight': asFloat(
      c.pick([
        'rightbacktyrepressure',
        'rightbehindtyrepressure',
        'tyrestatuspassengerrear',
      ]),
    ),
    'tyreTempFrontLeft': _roundedRaw(
      c.pick(['tyretempdriver', 'leftfronttyretemp']),
    ),
    'tyreTempFrontRight': _roundedRaw(
      c.pick(['tyretemppassenger', 'rightfronttyretemp']),
    ),
    'tyreTempRearLeft': _roundedRaw(
      c.pick(['tyretempdriverrear', 'leftbacktyretemp', 'leftbehindtyretemp']),
    ),
    'tyreTempRearRight': _roundedRaw(
      c.pick([
        'tyretemppassengerrear',
        'rightbacktyretemp',
        'rightbehindtyretemp',
      ]),
    ),
    'tyreWarning': tyreWarning,
    'climateOn':
        acStateOn ??
        asBool(
          c.pick([
            'preclimateactive',
            'climatestatuspreclimateactive',
            'climateon',
          ]),
        ),
    'climateUpdateTime': ?climateUpdateTime,
    'displayVersion': ?displayVersion,
    'climateTargetTemp': asFloat(
      c.pick(['climatetargettemperature', 'actemperaturesetting']),
    ),
    'interiorTemp': asFloat(
      c.pick(['climatestatusinteriortemp', 'interiortemp', 'teminterior']),
    ),
    'exteriorTemp': asFloat(
      c.pick(['climatestatusexteriortemp', 'exteriortemp', 'temexterior']),
    ),
    'latitude': lat,
    'longitude': lon,
    'positionTrusted': asBool(c.pick(['poscanbetrusted'])),
    'speedKmh': asFloat(c.pick(['speed', 'vehiclespeed'])),
    'avgConsumption': asFloat(
      c.pick([
        'averpowerconsumption',
        'avertrapowerconsumption',
        'electricconsumption',
        'averageenergyconsumption',
      ]),
    ),
    'serviceDistanceKm': asFloat(
      c.pick(['maintaindistance', 'servicedistance']),
    ),
    'serviceDays': null,
    'lastUpdateTs': lastUpdateTs,
  };
}

/// Python 中 `as_float(pick(...))` 的原始值再 round 2；若 pick 返回非数值则 None。
double? _roundedRaw(Object? value) => asFloat(value);

double? _normalizePower(Object? raw) {
  final value = tryFloat(raw);
  if (value == null) return null;
  if (value <= 0) return 0.0;
  if (value > 1000) return _roundTo(value / 1000, 2);
  return _roundTo(value, 2);
}

// ───────────────────────── 行程 ID ─────────────────────────

String buildTripId(
  Object? rawId,
  Object? start,
  Object? end,
  Object? distance,
) {
  final idText = rawId == null ? '' : pyStr(rawId).trim();
  if (idText.isNotEmpty) return idText;
  final fingerprint = [
    start,
    end,
    distance,
  ].map((p) => p == null ? '' : pyStr(p)).join('|');
  final hex = crypto.md5.convert(utf8.encode(fingerprint)).toString();
  return 'derived-${hex.substring(0, 16)}';
}

// ───────────────────────── 日 / 月能耗 ─────────────────────────

JsonMap _energyPoint({
  required String date,
  required double distance,
  required double dynamic,
  required double staticEnergy,
  required Object? minutes,
}) {
  final energy = dynamic + staticEnergy;
  return {
    'date': date,
    'distanceKm': _roundTo(distance, 1),
    'energyKwh': _roundTo(energy, 2),
    'dynamicKwh': _roundTo(dynamic, 2),
    'staticKwh': _roundTo(staticEnergy, 2),
    'minutes': _numOrZero(minutes).toInt(),
    'consumption': distance > 0 ? _roundTo(energy / distance * 100, 1) : null,
  };
}

JsonMap normalizeDailyEnergy(Object? data, int days) {
  final m = data is Map ? data : const {};
  final xs = _asList(m['dailyMileageX']) ?? _asList(m['ecx']) ?? const [];
  final mileageY = _asList(m['dailyMileageY']) ?? const [];
  final minutesY = _asList(m['drivingTimeY']) ?? const [];
  final dynamicY = _asList(m['dynamicEcY']) ?? const [];
  final staticY = _asList(m['staticEcY']) ?? const [];

  final series = <JsonMap>[];
  for (var i = 0; i < xs.length; i++) {
    final rawDate = xs[i];
    final date = (rawDate == null ? 'null' : pyStr(rawDate)).replaceAll(
      '/',
      '-',
    );
    series.add(
      _energyPoint(
        date: date,
        distance: _numOrZero(_at(mileageY, i)),
        dynamic: _numOrZero(_at(dynamicY, i)),
        staticEnergy: _numOrZero(_at(staticY, i)),
        minutes: _at(minutesY, i),
      ),
    );
  }
  series.sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));

  final totalDynamic = tryFloat(m['dynamicEc']);
  final totalEnergy = tryFloat(m['electricityConsumed']);
  return {
    'days': days,
    'startDate': m['startDate'],
    'endDate': m['endDate'],
    'distanceKm': m['totalMileage'] != null
        ? _roundTo(_numOrZero(m['totalMileage']), 1)
        : null,
    'energyKwh': m['electricityConsumed'] != null
        ? _roundTo(_numOrZero(m['electricityConsumed']), 2)
        : null,
    'dynamicEnergyKwh': m['dynamicEc'] != null
        ? _roundTo(_numOrZero(m['dynamicEc']), 2)
        : null,
    'staticEnergyKwh': totalDynamic != null && totalEnergy != null
        ? _roundTo((totalEnergy - totalDynamic).clamp(0.0, double.infinity), 2)
        : null,
    'avgConsumption': _roundTo(_numOrZero(m['avgEc']), 1),
    'avgDynamicConsumption': _roundTo(_numOrZero(m['dynamicAvgEc']), 1),
    'fastChargeCount': _numOrZero(m['fastChargeNum']).toInt(),
    'slowChargeCount': _numOrZero(m['normalChargeNum']).toInt(),
    'series': series,
  };
}

JsonMap normalizeMonthEnergy(Object? data, String yearMonth) {
  final parts = yearMonth.split('-');
  if (parts.length != 2) throw FormatException('yearMonth 格式应为 YYYY-MM');
  final year = int.parse(parts[0]);
  final month = int.parse(parts[1]);
  final m = data is Map ? data : const {};

  final xs = _asList(m['dailyMileageX']) ?? const [];
  final mileageY = _asList(m['dailyMileageY']) ?? const [];
  final minutesY = _asList(m['drivingTimeY']) ?? const [];
  final dynamicY = _asList(m['dynamicEcY']) ?? const [];
  final staticY = _asList(m['staticEcY']) ?? const [];

  final daysInMonth = DateTime(year, month + 1, 0).day;
  final mm = month.toString().padLeft(2, '0');
  final series = <JsonMap>[];
  for (var i = 0; i < xs.length; i++) {
    final dayText = (xs[i] == null ? 'None' : pyStr(xs[i])).padLeft(2, '0');
    series.add(
      _energyPoint(
        date: '$year-$mm-$dayText',
        distance: _numOrZero(_at(mileageY, i)),
        dynamic: _numOrZero(_at(dynamicY, i)),
        staticEnergy: _numOrZero(_at(staticY, i)),
        minutes: _at(minutesY, i),
      ),
    );
  }
  series.sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));

  final distance = _numOrZero(m['mileage']);
  final energy = _numOrZero(m['electricityConsumed']);
  final dynamicRaw = tryFloat(m['dynamicEc']);
  final dynamicEnergy = dynamicRaw != null ? _roundTo(dynamicRaw, 2) : null;
  final staticEnergy = dynamicRaw != null
      ? _roundTo((energy - dynamicRaw).clamp(0.0, double.infinity), 2)
      : null;

  return {
    'days': daysInMonth,
    'startDate': '$year年$mm月01日',
    'endDate': '$year年$mm月${daysInMonth.toString().padLeft(2, '0')}日',
    'distanceKm': _roundTo(distance, 1),
    'energyKwh': _roundTo(energy, 2),
    'dynamicEnergyKwh': dynamicEnergy,
    'staticEnergyKwh': staticEnergy,
    'avgConsumption': distance > 0 ? _roundTo(energy / distance * 100, 1) : 0.0,
    'avgDynamicConsumption': _roundTo(_numOrZero(m['dynamicAvgEc']), 1),
    'fastChargeCount': _numOrZero(m['fastChargeNum']).toInt(),
    'slowChargeCount': _numOrZero(m['normalChargeNum']).toInt(),
    'series': series,
  };
}

/// `/h5/mileageBaseInfo` → 可用月份列表与当月总量。
JsonMap mapEnergyMonths(Object? payloadData) {
  final data = payloadData is Map ? payloadData : const {};
  final rawMonths = data['existingMonth'];
  final months = <JsonMap>[];
  if (rawMonths is List) {
    for (final item in rawMonths) {
      if (item is! Map) continue;
      final key = item['yearMonth'];
      if (!pyTruthy(key)) continue;
      months.add({
        'yearMonth': pyStr(key),
        'label': pyTruthy(item['label']) ? pyStr(item['label']) : pyStr(key),
      });
    }
  }
  return {
    'months': months,
    'monthMileageKm': _roundTo(_numOrZero(data['monthTotalMileage']), 1),
    'monthEnergyKwh': _roundTo(_numOrZero(data['monthElectricityConsumed']), 2),
  };
}

// ───────────────────────── 充电流水 ─────────────────────────

List<JsonMap> normalizeChargeSessions(Object? raw) {
  if (raw is! List) return [];
  final sessions = <JsonMap>[];
  for (final yearGroup in raw) {
    if (yearGroup is! Map) continue;
    final monthList = yearGroup['monthList'];
    if (monthList is! List) continue;
    for (final month in monthList) {
      if (month is! Map) continue;
      final records = month['records'];
      if (records is! List) continue;
      for (final rec in records) {
        if (rec is! Map) continue;
        final startNum = rec['startTime'];
        if (startNum is! num || startNum <= 0) continue;
        final startMs = startNum.round();
        final endNum = rec['endTime'];
        final endMs = endNum is num ? endNum.round() : null;
        double? durationMin;
        final charged = rec['chargedTime'];
        if (charged is num) {
          durationMin = _roundTo(charged.toDouble(), 1);
        } else if (endNum is num && endNum > startNum) {
          durationMin = _roundTo((endNum - startNum) / 60000, 1);
        }
        final name = pyTruthy(rec['chargeTypeName'])
            ? pyStr(rec['chargeTypeName'])
            : '';
        final chargeType = name.contains('直流')
            ? 'dc'
            : name.contains('交流')
            ? 'ac'
            : 'unknown';
        final externalRaw = pyTruthy(rec['eventId'])
            ? rec['eventId']
            : rec['id'];
        if (!pyTruthy(externalRaw)) continue;
        final power = rec['power'];
        sessions.add({
          'sessionId': 'zeekr:${pyStr(externalRaw)}',
          'source': 'zeekr',
          'startTime': pyLocalDateTime(startMs),
          'endTime': endMs != null && endMs > 0 ? pyLocalDateTime(endMs) : null,
          'durationMin': durationMin,
          'energyKwh': power is num ? _roundTo(power.toDouble(), 2) : null,
          'chargeType': chargeType,
          'chargeTypeName': name.isNotEmpty ? name : null,
        });
      }
    }
  }
  sessions.sort(
    (a, b) => (b['startTime'] as String).compareTo(a['startTime'] as String),
  );
  return sessions;
}

// ───────────────────────── 能力集 / 权限 / 充电计划 ─────────────────────────

const Map<String, List<String>> permissionCapabilityMap = {
  'charge-manage': ['chargingPlan'],
  'vehicle-defence': ['sentinel', 'sentinelPhoto'],
  'owner-vehicle-trail': ['travelPlan', 'tripTrack'],
  'journey-h5-owner': ['travelPlan', 'tripTrack'],
  'Rear_seat_ventilation': ['seatVent'],
};

List<String>? extractPermissions(Object? raw) {
  if (raw is! Map) return null;
  final scope = raw.containsKey('data') ? raw['data'] : raw;
  List<dynamic>? items;
  if (scope is List) {
    items = scope;
  } else if (scope is Map) {
    for (final key in const [
      'list',
      'records',
      'items',
      'permissions',
      'data',
    ]) {
      final candidate = scope[key];
      if (candidate is List) {
        items = candidate;
        break;
      }
    }
  }
  if (items == null) return null;
  final result = <String>[];
  for (final item in items) {
    String text;
    if (item is String) {
      text = item.trim();
    } else if (item is Map) {
      final value = pyTruthy(item['code'])
          ? item['code']
          : pyTruthy(item['name'])
          ? item['name']
          : pyTruthy(item['permission'])
          ? item['permission']
          : pyTruthy(item['key'])
          ? item['key']
          : null;
      if (value == null) continue;
      text = pyStr(value);
    } else {
      continue;
    }
    if (text.isNotEmpty) result.add(text);
  }
  return result;
}

Map<String, bool>? mapPermissions(List<String>? permissions) {
  if (permissions == null) return null;
  final granted = {
    for (final p in permissions)
      if (p.trim().isNotEmpty) p.trim().toLowerCase(),
  };
  final mapped = <String, bool>{};
  for (final entry in permissionCapabilityMap.entries) {
    final hit = granted.contains(entry.key.toLowerCase());
    for (final capability in entry.value) {
      mapped[capability] = (mapped[capability] ?? false) || hit;
    }
  }
  return mapped;
}

Map<String, bool>? mapCapabilities(Object? raw) {
  if (raw is! Map) return null;
  final scope = raw['data'] is Map ? raw['data'] as Map : raw;
  final flat = <String, bool>{};
  scope.forEach((key, value) {
    if (value is bool) flat[pyStr(key)] = value;
  });
  if (flat.isNotEmpty) return flat;

  for (final key in const [
    'list',
    'records',
    'items',
    'capabilities',
    'available',
  ]) {
    final items = scope[key];
    if (items is! List) continue;
    final mapped = <String, bool>{};
    for (final item in items) {
      if (item is! Map) continue;
      final name = pyTruthy(item['code'])
          ? item['code']
          : pyTruthy(item['name'])
          ? item['name']
          : pyTruthy(item['key'])
          ? item['key']
          : pyTruthy(item['capability'])
          ? item['capability']
          : null;
      if (name == null) continue;
      final flagRaw =
          item['available'] ??
          item['default'] ??
          item['support'] ??
          item['supported'] ??
          item['enable'];
      mapped[pyStr(name)] = flagRaw == null ? false : pyTruthy(flagRaw);
    }
    if (mapped.isNotEmpty) return mapped;
  }
  return null;
}

JsonMap? mapChargePlan(Object? raw) {
  if (raw is! Map) return null;
  final scope = raw['data'] is Map ? raw['data'] as Map : raw;
  if (scope.isEmpty) return null;
  Object? pick(List<String> keys) {
    for (final key in keys) {
      final v = scope[key];
      if (v != null && v != '') return v;
    }
    return null;
  }

  final plan = <String, dynamic>{
    'enabled': pyTruthy(
      pick(const ['enable', 'enabled', 'planEnable', 'switchStatus']),
    ),
    'startTime': pick(const ['startTime', 'chargeStartTime', 'beginTime']),
    'endTime': pick(const ['endTime', 'chargeEndTime', 'stopTime']),
    'targetSoc': pick(const [
      'targetSoc',
      'socLimit',
      'chargeLimit',
      'targetChargeSoc',
    ]),
    'mode': pick(const ['mode', 'planMode', 'strategy']),
  };
  final allNull = plan.entries
      .where((e) => e.key != 'enabled')
      .every((e) => e.value == null);
  return allNull ? null : plan;
}

// ───────────────────────── 附近站 ─────────────────────────

JsonMap mapStation(Map raw) {
  double? asNum(String key) => tryFloat(raw[key]);
  int? asInt(String key) {
    final value = raw[key];
    return value is int ? value : null;
  }

  return {
    'stationId': pyTruthy(raw['stationId']) ? pyStr(raw['stationId']) : '',
    'lat': asNum('lat'),
    'lng': asNum('lng'),
    'operatorLogo': pyTruthy(raw['operatorAvatar'])
        ? pyStr(raw['operatorAvatar'])
        : '',
    'selfOperate': pyTruthy(raw['selfOperateFlag']),
    'marketingPrice': pyTruthy(raw['marketingPriceFlag']),
    'availableCount': asInt('availableCount'),
    'totalCount': asInt('allConnectorCount'),
    'acCount': asInt('acCount'),
    'dcCount': asInt('dcCount'),
    'ableAcCount': asInt('ableAcCount'),
    'ableDcCount': asInt('ableDcCount'),
    'stationStatus': asInt('stationStatus'),
  };
}

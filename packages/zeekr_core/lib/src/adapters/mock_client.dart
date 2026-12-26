import 'dart:math' as math;

import '../gateway/client_base.dart';
import '../gateway/signing.dart';

/// 模拟车辆身份三件套 —— 与 Python `mock_client.py`、Swift `MockData.swift`、
/// `preview/index.html` 的 `MOCK.status` 保持逐字一致。
const String mockVin = 'L6TDEMOCK00000001';
const String mockNickname = '焕新 001';
const String mockPlate = '沪A·D8821';
const String mockModel = 'ZEEKR 001';

/// 确定性模拟数据源：无凭据也能演示完整 UI 与接口契约。
///
/// 形状与 `server/app/adapters/mock_client.py` 对齐；数据以日期/坐标为种子，
/// 同一天/同一位置多次请求稳定。允许未验证车控指令（不动真车），未知指令拒绝。
class MockZeekrClient implements ZeekrClient {
  MockZeekrClient({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  bool _authenticated = false;

  @override
  bool get isMock => true;

  // MARK: - 认证

  @override
  Future<Map<String, dynamic>> sendSmsCode(String phone) async {
    return {'success': true, 'message': '验证码已发送（模拟模式：任意 6 位数字均可通过）'};
  }

  @override
  Future<Map<String, dynamic>> verifySmsCode(String phone, String code) async {
    if (code.length != 6 || int.tryParse(code) == null) {
      return {'success': false, 'message': '验证码格式不正确'};
    }
    _authenticated = true;
    return {'success': true, 'message': '登录成功（模拟模式）', 'vehicle_count': 1};
  }

  @override
  Future<bool> isAuthenticated() async => _authenticated;

  @override
  Future<void> logout() async {
    _authenticated = false;
  }

  // MARK: - 车辆

  @override
  Future<List<Map<String, dynamic>>> listVehicles() async => [
    {
      'vin': mockVin,
      'nickname': mockNickname,
      'plateNo': mockPlate,
      'modelName': mockModel,
      'isOwner': false,
    },
  ];

  String _getVin(String? vin) => (vin == null || vin.isEmpty) ? mockVin : vin;

  @override
  Future<Map<String, dynamic>> getVehicleStatus([String? vin]) async {
    final now = _clock();
    final rng = _Rng(
      'status-${_y(now)}${_mm(now)}${_dd(now)}-${_hh(now)}-${now.minute ~/ 5}',
    );
    final hourSeed = _Rng('soc-${_y(now)}${_mm(now)}${_dd(now)}');
    final baseSoc = 45 + hourSeed.next() * 45;
    final soc = math.max(
      8.0,
      math.min(100.0, baseSoc + math.sin(now.hour / 24 * 2 * math.pi) * 8),
    );
    final isCharging = soc < 60 && rng.next() > 0.55;
    double chargePower = isCharging ? _round(rng.range(60, 118), 1) : 0.0;
    if (isCharging) chargePower *= (1.0 - soc / 160.0);
    final rangeKm = _round(soc / 100.0 * 700, 1);
    final odometer = 12000 + now.difference(DateTime(now.year)).inDays * 42.5;

    return {
      'vin': _getVin(vin),
      'nickname': mockNickname,
      'plateNo': mockPlate,
      'modelName': mockModel,
      'soc': _round(soc, 1),
      'rangeKm': rangeKm,
      'odometerKm': _round(odometer, 1),
      'battery12vVoltage': _round(rng.range(12.4, 13.1), 2),
      'battery12vLevel': _round(rng.range(78, 96), 1),
      'isCharging': isCharging,
      'isPlugged': isCharging,
      'chargePowerKw': _round(chargePower, 1),
      'chargeVoltage': isCharging ? _round(rng.range(380, 420), 1) : null,
      'chargeCurrent': isCharging ? _round(rng.range(120, 250), 1) : null,
      'minutesToFull': isCharging
          ? _round((100 - soc) / 100 * 100 * 0.85, 0)
          : null,
      'chargeLimit': 90.0,
      'isLocked': rng.next() > 0.15,
      'doors': {
        'frontLeft': false,
        'frontRight': false,
        'rearLeft': false,
        'rearRight': false,
      },
      'windows': {
        'driver': false,
        'passenger': false,
        'rearLeft': false,
        'rearRight': false,
      },
      'trunkOpen': false,
      'frunkOpen': false,
      'tyreFrontLeft': _round(rng.range(235, 252), 0),
      'tyreFrontRight': _round(rng.range(235, 252), 0),
      'tyreRearLeft': _round(rng.range(238, 255), 0),
      'tyreRearRight': _round(rng.range(238, 255), 0),
      'tyreTempFrontLeft': _round(rng.range(28, 38), 0),
      'tyreTempFrontRight': _round(rng.range(28, 38), 0),
      'tyreTempRearLeft': _round(rng.range(28, 38), 0),
      'tyreTempRearRight': _round(rng.range(28, 38), 0),
      'tyreWarning': false,
      'climateOn': rng.next() > 0.6,
      'climateTargetTemp': 23.0,
      'interiorTemp': _round(rng.range(18, 28), 1),
      'exteriorTemp': _round(rng.range(12, 32), 1),
      'latitude': 23.1291 + rng.range(-0.02, 0.02),
      'longitude': 113.2644 + rng.range(-0.02, 0.02),
      'positionTrusted': true,
      'speedKmh': 0.0,
      'avgConsumption': _round(rng.range(15.5, 19.8), 1),
      'serviceDistanceKm': _round(rng.range(3000, 8500), 0),
      'serviceDays': rng.intRange(60, 221),
      'lastUpdateTs': _fmt(now),
    };
  }

  @override
  Future<List<Map<String, dynamic>>> getTrips({
    String? vin,
    int days = 30,
  }) async {
    final now = _clock();
    final trips = <Map<String, dynamic>>[];
    const places = [
      ('家', '公司'),
      ('公司', '家'),
      ('家', '万象城'),
      ('公司', '健身房'),
      ('家', '机场'),
      ('公司', '孩子学校'),
      ('家', '超市'),
      ('公司', '客户处'),
    ];
    for (var dayOffset = 0; dayOffset < days; dayOffset++) {
      final day = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: dayOffset));
      final rng = _Rng('trips-${_ymd(day)}');
      final weekday = day.weekday;
      final count = weekday <= 5
          ? const [1, 2, 2, 3, 3, 4][rng.intRange(0, 6)]
          : const [0, 1, 2][rng.intRange(0, 3)];
      for (var i = 0; i < count; i++) {
        final start = DateTime(
          day.year,
          day.month,
          day.day,
          rng.intRange(7, 21),
          const [0, 15, 30, 45][rng.intRange(0, 4)],
        );
        final distance = _round(rng.range(3.5, 46.0), 1);
        final duration = _round(distance / rng.range(18, 42) * 60, 0);
        final consumption = _round(rng.range(14.2, 21.5), 1);
        final energy = _round(distance / 100 * consumption, 2);
        final place = places[rng.intRange(0, places.length)];
        trips.add({
          'tripId': '${_ymd(day)}-$i',
          'startTime': _fmt(start),
          'endTime': _fmt(start.add(Duration(minutes: duration.round()))),
          'distanceKm': distance,
          'energyKwh': energy,
          'avgSpeedKmh': duration != 0
              ? _round(distance / (duration / 60), 1)
              : null,
          'maxSpeedKmh': _round(rng.range(60, 118), 0),
          'consumption': consumption,
          'startPlace': place.$1,
          'endPlace': place.$2,
          'durationMinutes': duration,
        });
      }
    }
    trips.sort(
      (a, b) => (b['startTime'] as String).compareTo(a['startTime'] as String),
    );
    return trips;
  }

  @override
  Future<List<Map<String, dynamic>>> getChargeSessions({String? vin}) async {
    final now = _clock();
    final sessions = <Map<String, dynamic>>[];
    for (var monthOffset = 0; monthOffset < 10; monthOffset++) {
      final anchor = DateTime(
        now.year,
        now.month - monthOffset * 28 + 1 - 1,
        1,
      );
      final year = anchor.year;
      final month = anchor.month;
      final lastDay = DateTime(year, month + 1, 0).day;
      final upper = monthOffset == 0 ? now.day : lastDay;
      final rng = _Rng('charge-$year${month.toString().padLeft(2, '0')}');
      final count = monthOffset == 0
          ? math.max(1, math.min(4, now.day ~/ 8 + 1))
          : rng.intRange(3, 7);
      for (var i = 0; i < count; i++) {
        final day = rng.intRange(1, math.max(1, upper) + 1);
        final start = DateTime(
          year,
          month,
          day,
          const [7, 12, 18, 21, 22][rng.intRange(0, 5)],
          const [3, 15, 28, 41, 55][rng.intRange(0, 5)],
        );
        final isAc = rng.next() < 0.12;
        final power = _round(isAc ? rng.range(18, 32) : rng.range(38, 88), 1);
        final duration = _round(
          power / (isAc ? rng.range(6.5, 7.2) : rng.range(60, 95)) * 60,
          0,
        );
        sessions.add({
          'sessionId': 'zeekr:mock-$year${month.toString().padLeft(2, '0')}-$i',
          'source': 'zeekr',
          'startTime': _fmt(start),
          'endTime': _fmt(start.add(Duration(minutes: duration.round()))),
          'durationMin': duration,
          'energyKwh': power,
          'chargeType': isAc ? 'ac' : 'dc',
          'chargeTypeName': isAc ? '交流' : '直流',
        });
      }
    }
    sessions.sort(
      (a, b) => (b['startTime'] as String).compareTo(a['startTime'] as String),
    );
    return sessions;
  }

  @override
  Future<Map<String, dynamic>> getDailyEnergy({
    String? vin,
    int days = 30,
    String scope = 'window',
    String? yearMonth,
    int? startMs,
    int? endMs,
  }) async {
    final now = _clock();
    late DateTime first;
    late DateTime last;
    if (yearMonth != null &&
        yearMonth.isNotEmpty &&
        yearMonth != 'currentMonth' &&
        yearMonth != 'current') {
      final parts = yearMonth.split('-');
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      final lastDay = DateTime(year, month + 1, 0).day;
      days = lastDay;
      first = DateTime(year, month, 1);
      last = DateTime(year, month, lastDay);
    } else {
      if (scope == 'month') days = now.day;
      days = math.max(1, math.min(days, 31));
      first = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: days - 1));
      last = DateTime(now.year, now.month, now.day);
    }

    final series = <Map<String, dynamic>>[];
    var totalKm = 0.0;
    var totalKwh = 0.0;
    for (var offset = 0; offset < days; offset++) {
      final day = first.add(Duration(days: offset));
      final rng = _Rng('energy-${_ymd(day)}');
      if (rng.next() < 0.2) continue;
      final distance = _round(rng.range(18, 52), 1);
      final consumption = _round(rng.range(14.8, 19.6), 1);
      final energy = _round(distance / 100 * consumption, 2);
      totalKm += distance;
      totalKwh += energy;
      series.add({
        'date': _isoDate(day),
        'distanceKm': distance,
        'energyKwh': energy,
        'minutes': (distance / rng.range(0.5, 0.9)).round(),
        'consumption': consumption,
      });
    }
    final avg = totalKm > 0 ? _round(totalKwh / totalKm * 100, 1) : 0.0;
    return {
      'days': days,
      'startDate': _cnDate(first),
      'endDate': _cnDate(last),
      'distanceKm': _round(totalKm, 1),
      'energyKwh': _round(totalKwh, 2),
      'dynamicEnergyKwh': _round(totalKwh * 0.94, 2),
      'avgConsumption': _round(avg * 1.06, 1),
      'avgDynamicConsumption': avg,
      'fastChargeCount': math.max(0, days ~/ 9),
      'slowChargeCount': math.max(0, days ~/ 21),
      'series': series,
    };
  }

  @override
  Future<Map<String, dynamic>> getMonthEnergy(
    String yearMonth, {
    String? vin,
  }) => getDailyEnergy(vin: vin, yearMonth: yearMonth);

  @override
  Future<Map<String, dynamic>> getEnergyMonths({String? vin}) async {
    final now = _clock();
    final months = <Map<String, String>>[
      {'yearMonth': 'currentMonth', 'label': '本月'},
    ];
    for (var i = 1; i <= 5; i++) {
      var year = now.year;
      var month = now.month - i;
      if (month <= 0) {
        year -= 1;
        month += 12;
      }
      months.add({
        'yearMonth': '$year-${month.toString().padLeft(2, '0')}',
        'label': '$year年$month月',
      });
    }
    final brief = await getDailyEnergy(scope: 'month');
    return {
      'months': months,
      'monthMileageKm': brief['distanceKm'],
      'monthEnergyKwh': brief['energyKwh'],
    };
  }

  @override
  Future<List<Map<String, dynamic>>> getEnergyTrend({
    String? vin,
    int days = 30,
  }) async {
    final now = _clock();
    final series = <Map<String, dynamic>>[];
    for (var offset = days - 1; offset >= 0; offset--) {
      final day = now.subtract(Duration(days: offset));
      final rng = _Rng('trend-${_ymd(day)}');
      final weekend = day.weekday >= 6;
      final distance = _round(
        weekend ? rng.range(8, 32) : rng.range(28, 68),
        1,
      );
      var consumption = _round(rng.range(14.5, 20.5), 1);
      if (day.month == 12 || day.month <= 2) {
        consumption = _round(consumption * 1.18, 1);
      }
      series.add({
        'date': _isoDate(day),
        'distanceKm': distance,
        'energyKwh': _round(distance / 100 * consumption, 2),
        'consumption': consumption,
        'tripCount': const [1, 2, 2, 3, 3, 4][rng.intRange(0, 6)],
      });
    }
    return series;
  }

  // MARK: - 车控

  @override
  Future<Map<String, dynamic>> sendCommand(
    String command, {
    Map<String, dynamic>? params,
    String? vin,
  }) async {
    if (!commandMap.containsKey(command)) {
      return {
        'success': false,
        'message': '不支持的指令: $command',
        'command': command,
      };
    }
    return {
      'success': true,
      'message': '指令「$command」已下发（模拟模式）',
      'command': command,
      'commandId': 'mock-$command',
    };
  }

  @override
  Future<Map<String, dynamic>> getCommandResult(
    String commandId, {
    String? vin,
  }) async => {'status': 'done', 'message': '车端确认已执行（模拟）'};

  // MARK: - 附近充电站

  @override
  Future<List<Map<String, dynamic>>> getVehicleConfigByVin({
    String? vin,
    List<String>? vins,
  }) async {
    final list = (vins != null && vins.isNotEmpty)
        ? vins
        : <String>[vin ?? 'DEMO_VIN'];
    return <Map<String, dynamic>>[
      for (final v in list)
        <String, dynamic>{
          'carVin': v,
          'versionId': 'demo',
          'carOrdersType': 1,
          'productList': <String>['Z001PC025', 'Z001PC068'],
          'vehiclePicUrl': '',
          'topViewImg': '',
          'configPropertyList': <dynamic>[],
        },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> getNearbyStations(
    double lat,
    double lng, {
    int zoom = 13,
  }) async {
    final rng = _Rng(
      'stations-${lat.toStringAsFixed(3)}-${lng.toStringAsFixed(3)}',
    );
    const presets = [
      ('极氪超充·演示站 A', 0.35, 6, 8, 0, 8, true),
      ('演示站 B · 商场地下层', 0.80, 2, 12, 12, 0, false),
      ('演示站 C · 高架旁', 1.40, 11, 16, 4, 12, false),
      ('极氪超充·演示站 D', 2.10, 3, 4, 0, 4, true),
      ('演示站 E · 写字楼', 2.60, 0, 6, 6, 0, false),
      ('演示站 F · 客运站', 3.20, 9, 10, 0, 10, false),
      ('演示站 G · 小区门口', 3.80, 1, 4, 4, 0, false),
      ('极氪超充·演示站 H', 4.30, 8, 12, 0, 12, true),
      ('演示站 I · 医院停车场', 4.90, 4, 8, 8, 0, false),
      ('演示站 J · 酒店地库', 5.40, 6, 8, 4, 4, false),
      ('演示站 K · 物流园', 6.10, 8, 12, 0, 12, false),
      ('演示站 L · 学校对面', 6.70, 2, 6, 6, 0, false),
      ('极氪超充·演示站 M', 7.30, 5, 8, 0, 8, true),
      ('演示站 N · 商场 B2', 7.90, 10, 16, 8, 8, false),
      ('演示站 O · 体育馆', 8.60, 7, 10, 0, 10, false),
      ('演示站 P · 科技园', 9.20, 3, 6, 0, 6, false),
      ('演示站 Q · 加油站旁', 9.90, 5, 6, 0, 6, false),
      ('演示站 R · 农贸市场', 10.50, 2, 4, 4, 0, false),
      ('极氪超充·演示站 S', 11.30, 6, 10, 0, 10, true),
      ('演示站 T · 度假村', 12.10, 4, 8, 8, 0, false),
      ('演示站 U · 汽车城', 12.90, 9, 12, 4, 8, false),
      ('演示站 V · 火车站', 13.80, 12, 20, 10, 10, false),
      ('演示站 W · 产业园区', 14.60, 5, 8, 0, 8, false),
      ('极氪超充·演示站 X', 15.40, 7, 12, 0, 12, true),
    ];
    const plans = [
      [(1.10, 0.80)],
      [(0.37, 0.98), (0.72, 0.98), (1.10, 0.55), (0.83, 0.72)],
      [(0.95, 0.60)],
      [(0.42, 1.05), (1.05, 0.60), (0.78, 0.80)],
      [(1.20, 0.90)],
      [(0.55, 0.85), (0.95, 0.65)],
    ];
    const frames = [
      ['00:00-23:59'],
      ['00:00-06:00', '06:00-11:00', '11:00-22:00', '22:00-23:59'],
      ['00:00-23:59'],
      ['00:00-07:00', '07:00-10:00', '10:00-23:59'],
      ['00:00-23:59'],
      ['00:00-08:00', '08:00-23:59'],
    ];
    const bearings = [35, 110, 200, 290, 155, 245];
    final now = _clock();
    final stations = <Map<String, dynamic>>[];
    for (var index = 0; index < presets.length; index++) {
      final (name, distance, available, total, ac, dc, selfOperate) =
          presets[index];
      final bearing = bearings[index % bearings.length] * math.pi / 180;
      final latOffset = (distance / 111.0) * math.cos(bearing);
      final lngOffset =
          (distance / (111.0 * math.max(math.cos(lat * math.pi / 180), 0.2))) *
          math.sin(bearing);
      final stationFrames = frames[index % frames.length];
      final stationPlan = plans[index % plans.length];
      final current = _currentPeriodIndex(stationFrames, now);
      final periods = <Map<String, dynamic>>[];
      for (var i = 0; i < stationFrames.length; i++) {
        final plan = stationPlan[i];
        periods.add({
          'timeFrame': stationFrames[i],
          'electric': plan.$1,
          'service': plan.$2,
          'total': _round(plan.$1 + plan.$2, 2),
        });
      }
      final active = periods[current];
      final ableDc = math.min(available, dc);
      final ableAc = math.max(0, available - ableDc);
      stations.add({
        'stationId': 'mock-station-${index + 1}',
        'name': name,
        'address': '演示路 ${index + 1} 号（模拟数据）',
        'lat': _round(lat + latOffset, 6),
        'lng': _round(lng + lngOffset, 6),
        'score': _round(rng.range(3.6, 4.9), 1),
        'tags': ['演示数据'],
        'selfOperate': selfOperate,
        'marketingPrice': false,
        'availableCount': available,
        'totalCount': total,
        'acCount': ac,
        'dcCount': dc,
        'ableAcCount': ableAc,
        'ableDcCount': ableDc,
        'stationStatus': 50,
        'price': {
          'totalPrice': active['total'],
          'feeElectric': active['electric'],
          'serviceFee': active['service'],
          'currentPeriod': active['timeFrame'],
          'periods': periods,
          'parkingFee': selfOperate ? '充电期间免费' : '按停车场标准收费',
          'parkFree': selfOperate,
          'holdFee': index == 3,
          'feeDesc': '模拟数据：分时段计费，不同枪功率存在定价差异',
        },
      });
    }
    return stations;
  }

  @override
  Future<Map<String, dynamic>> getCapabilities({String? vin}) async => {
    'permissions': [
      'vehicle-share',
      'remote-control',
      'charge-manage',
      'view-vehicle-location',
      'owner-vehicle-trail',
    ],
    'capabilities': {
      'doorLock': true,
      'climate': true,
      'window': true,
      'trunk': true,
      'frunk': true,
      'tyrePressure': true,
      'tyreTemp': true,
      'seatHeat': true,
      'seatVent': false,
      'wheelHeat': true,
      'defrost': true,
      'sunshade': false,
      'sentinel': true,
      'sentinelPhoto': false,
      'carFridge': false,
      'fragrance': false,
      'oxygenSupply': false,
      'chargingPlan': true,
      'travelPlan': true,
      'tripTrack': true,
      'geofence': true,
    },
    'chargePlan': {
      'enabled': true,
      'startTime': '23:30',
      'endTime': '06:30',
      'targetSoc': 90,
      'mode': '谷电优先',
    },
    'verified': false,
  };

  @override
  Future<void> close() async {}

  // MARK: - 内部工具

  static int _currentPeriodIndex(List<String> frames, DateTime now) {
    final minutes = now.hour * 60 + now.minute;
    for (var index = 0; index < frames.length; index++) {
      final parts = frames[index].split('-');
      if (parts.length != 2) continue;
      try {
        final start = parts[0].split(':').map(int.parse).toList();
        final end = parts[1].split(':').map(int.parse).toList();
        if (start[0] * 60 + start[1] <= minutes &&
            minutes <= end[0] * 60 + end[1]) {
          return index;
        }
      } on FormatException {
        continue;
      }
    }
    return 0;
  }
}

double _round(double value, int digits) {
  final factor = math.pow(10, digits).toDouble();
  final rounded = (value * factor).roundToDouble() / factor;
  return rounded == -0.0 ? 0.0 : rounded;
}

String _two(int n) => n.toString().padLeft(2, '0');
String _y(DateTime d) => d.year.toString();
String _mm(DateTime d) => _two(d.month);
String _dd(DateTime d) => _two(d.day);
String _hh(DateTime d) => _two(d.hour);
String _ymd(DateTime d) => '${d.year}${_two(d.month)}${_two(d.day)}';

/// 与 Python `day.strftime("%Y-%m-%d")` 对齐（store 的 date 列要求带横线）。
String _isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';
String _fmt(DateTime d) =>
    '${d.year}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';
String _cnDate(DateTime d) => '${d.year}年${_two(d.month)}月${_two(d.day)}日';

/// FNV-1a 32 位种子 + 线性同余发生器：跨平台可复现，不依赖 Dart 的 [math.Random] 实现。
class _Rng {
  _Rng(String seed) : _state = _fnv(seed);
  int _state;

  static int _fnv(String text) {
    var hash = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  double next() {
    _state = (_state * 1103515245 + 12345) & 0x7fffffff;
    return _state / 0x80000000;
  }

  double range(double min, double max) => min + (max - min) * next();

  int intRange(int min, int maxExclusive) =>
      min + (next() * (maxExclusive - min)).floor();
}

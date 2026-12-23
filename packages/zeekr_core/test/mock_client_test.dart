import 'package:test/test.dart';
import 'package:zeekr_core/zeekr_core.dart';

void main() {
  final client = MockZeekrClient(
    clock: () => DateTime(2026, 12, 22, 21, 30, 15),
  );

  group('MockZeekrClient 契约', () {
    test('车辆身份三件套与 Python/Swift/preview 一致', () async {
      final vehicles = await client.listVehicles();
      expect(vehicles.single, {
        'vin': 'L6TDEMOCK00000001',
        'nickname': '焕新 001',
        'plateNo': '沪A·D8821',
        'modelName': 'ZEEKR 001',
        'isOwner': false,
      });
      expect(client.isMock, isTrue);
    });

    test('认证流程：任意 6 位数字通过，格式错拒绝，logout 清理', () async {
      expect(
        (await client.verifySmsCode('13800000000', '123'))['success'],
        isFalse,
      );
      final ok = await client.verifySmsCode('13800000000', '123456');
      expect(ok['success'], isTrue);
      expect(ok['vehicle_count'], 1);
      expect(await client.isAuthenticated(), isTrue);
      await client.logout();
      expect(await client.isAuthenticated(), isFalse);
      expect((await client.sendSmsCode('13800000000'))['success'], isTrue);
    });

    test('状态字段集合包含 live 归一化契约的关键全部字段', () async {
      final s = await client.getVehicleStatus();
      for (final key in [
        'vin',
        'nickname',
        'plateNo',
        'modelName',
        'soc',
        'rangeKm',
        'odometerKm',
        'battery12vVoltage',
        'battery12vLevel',
        'isCharging',
        'isPlugged',
        'chargePowerKw',
        'chargeVoltage',
        'chargeCurrent',
        'minutesToFull',
        'chargeLimit',
        'isLocked',
        'doors',
        'windows',
        'trunkOpen',
        'frunkOpen',
        'tyreFrontLeft',
        'tyreFrontRight',
        'tyreRearLeft',
        'tyreRearRight',
        'tyreTempFrontLeft',
        'tyreTempFrontRight',
        'tyreTempRearLeft',
        'tyreTempRearRight',
        'tyreWarning',
        'climateOn',
        'climateTargetTemp',
        'interiorTemp',
        'exteriorTemp',
        'latitude',
        'longitude',
        'positionTrusted',
        'speedKmh',
        'avgConsumption',
        'serviceDistanceKm',
        'serviceDays',
        'lastUpdateTs',
      ]) {
        expect(s.containsKey(key), isTrue, reason: 'missing $key');
      }
      expect((s['doors'] as Map).keys.toSet(), {
        'frontLeft',
        'frontRight',
        'rearLeft',
        'rearRight',
      });
      expect((s['windows'] as Map).keys.toSet(), {
        'driver',
        'passenger',
        'rearLeft',
        'rearRight',
      });
      expect(s['vin'], 'L6TDEMOCK00000001');
      expect(s['lastUpdateTs'], '2026-12-22 21:30:15');
      expect(s['soc'], inInclusiveRange(8, 100));
      // 同一时刻再次请求必须一致（日期种子）。
      expect((await client.getVehicleStatus())['soc'], s['soc']);
    });

    test('行程：按天种子、倒序、字段完整', () async {
      final trips = await client.getTrips(days: 30);
      expect(trips, isNotEmpty);
      for (final t in trips) {
        for (final key in [
          'tripId',
          'startTime',
          'endTime',
          'distanceKm',
          'energyKwh',
          'avgSpeedKmh',
          'maxSpeedKmh',
          'consumption',
          'startPlace',
          'endPlace',
          'durationMinutes',
        ]) {
          expect(t.containsKey(key), isTrue, reason: 'missing $key');
        }
        expect(t['durationMinutes'], isA<num>());
        expect(t['tripId'], matches(RegExp(r'^\d{8}-\d+$')));
      }
      final times = trips.map((t) => t['startTime'] as String).toList();
      final sorted = List<String>.of(times)..sort((a, b) => b.compareTo(a));
      expect(times, sorted);
    });

    test('充电记录：约 10 个月、金额/站名留空、倒序', () async {
      final sessions = await client.getChargeSessions();
      expect(sessions.length, greaterThanOrEqualTo(10));
      for (final s in sessions) {
        for (final key in [
          'sessionId',
          'source',
          'startTime',
          'endTime',
          'durationMin',
          'energyKwh',
          'chargeType',
          'chargeTypeName',
        ]) {
          expect(s.containsKey(key), isTrue, reason: 'missing $key');
        }
        expect(s['source'], 'zeekr');
        expect(s.containsKey('amount'), isFalse);
        expect(s.containsKey('stationName'), isFalse);
      }
      final times = sessions.map((s) => s['startTime'] as String).toList();
      final sorted = List<String>.of(times)..sort((a, b) => b.compareTo(a));
      expect(times, sorted);
    });

    test('能耗：日统计/月统计/月份清单/趋势形状', () async {
      final d = await client.getDailyEnergy(days: 30);
      for (final key in [
        'days',
        'startDate',
        'endDate',
        'distanceKm',
        'energyKwh',
        'dynamicEnergyKwh',
        'avgConsumption',
        'avgDynamicConsumption',
        'fastChargeCount',
        'slowChargeCount',
        'series',
      ]) {
        expect(d.containsKey(key), isTrue, reason: 'missing $key');
      }
      expect(d['days'], 30);
      expect((d['series'] as List).isNotEmpty, isTrue);
      for (final p in d['series'] as List) {
        expect((p as Map).keys.toSet(), {
          'date',
          'distanceKm',
          'energyKwh',
          'minutes',
          'consumption',
        });
      }
      final month = await client.getMonthEnergy('2026-11');
      expect(month['days'], 30);
      expect(month['series'], isA<List>());
      final months = await client.getEnergyMonths();
      expect((months['months'] as List).length, 6);
      expect(months.containsKey('monthMileageKm'), isTrue);
      expect(months.containsKey('monthEnergyKwh'), isTrue);
      final trend = await client.getEnergyTrend(days: 14);
      expect(trend.length, 14);
      expect(trend.first.keys.toSet(), {
        'date',
        'distanceKm',
        'energyKwh',
        'consumption',
        'tripCount',
      });
    });

    test('车控：未知拒绝；模拟允许未验证；结果 done', () async {
      final bad = await client.sendCommand('fly');
      expect(bad['success'], isFalse);
      expect(bad.containsKey('commandId'), isFalse);
      final ok = await client.sendCommand('lock');
      expect(ok['success'], isTrue);
      expect(ok['commandId'], 'mock-lock');
      expect((await client.sendCommand('defrost'))['success'], isTrue);
      expect((await client.getCommandResult('mock-lock'))['status'], 'done');
    });

    test('附近充电站：24 个、含演示字样/价格/分时表、同坐标稳定', () async {
      final stations = await client.getNearbyStations(31.2304, 121.4737);
      expect(stations.length, 24);
      expect(stations.first['stationId'], 'mock-station-1');
      expect(stations.first['name'], contains('演示'));
      expect(stations.first['selfOperate'], isTrue);
      final price = stations.first['price'] as Map;
      expect(price['parkingFee'], '充电期间免费');
      expect(price['periods'], isNotEmpty);
      expect(stations[3]['price']['holdFee'], isTrue);
      expect(stations[1]['ableAcCount'], 2);
      expect(stations[1]['ableDcCount'], 0);
      expect(await client.getNearbyStations(31.2304, 121.4737), stations);
    });

    test('能力集：权限包、完整能力表、充电计划、verified=false', () async {
      final caps = await client.getCapabilities();
      expect(caps['verified'], isFalse);
      expect((caps['permissions'] as List).contains('remote-control'), isTrue);
      expect(caps['capabilities']['seatVent'], isFalse);
      expect(caps['capabilities']['doorLock'], isTrue);
      expect(caps['chargePlan']['startTime'], '23:30');
    });
  });
}

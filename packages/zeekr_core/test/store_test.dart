import 'package:test/test.dart';
import 'package:zeekr_core/zeekr_core.dart';

void main() {
  late SqliteStore store;
  setUp(() => store = SqliteStore(':memory:'));
  tearDown(() => store.close());

  String today(int minusDays) {
    final d = DateTime.now().subtract(Duration(days: minusDays));
    String p(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${p(d.month)}-${p(d.day)}';
  }

  group('充电账单存储', () {
    Map<String, dynamic> charge(
      String id, {
      String? ts,
      double amount = 58.5,
    }) => {
      'recordId': id,
      'timestamp': ts ?? '${today(1)} 12:30:00',
      'amount': amount,
      'energyKwh': 42.0,
      'provider': 'zeekr',
      'channel': 'wechat',
      'merchant': '极氪能源',
      'stationName': '演示站',
      'unitPrice': 1.39,
      'orderNo': 'NO-$id',
    };

    test('saveCharges 按 recordId 幂等并保留时间倒序', () {
      expect(
        store.saveCharges([
          charge('a', ts: '${today(2)} 08:00:00'),
          charge('b'),
        ]),
        2,
      );
      expect(store.saveCharges([charge('a')]), 0);
      final rows = store.listCharges();
      expect(rows.map((e) => e['recordId']), ['b', 'a']);
      expect(rows.first['stationName'], '演示站');
      expect(rows.first['unitPrice'], 1.39);
    });

    test('listCharges 支持 limit 与 months 截断，clearCharges 清空', () {
      store.saveCharges([
        charge('old', ts: '2020-01-01 00:00:00'),
        charge('new', ts: '${today(0)} 09:00:00'),
      ]);
      expect(store.listCharges(months: 3).map((e) => e['recordId']), ['new']);
      expect(store.listCharges(limit: 1).length, 1);
      expect(store.clearCharges(), 2);
      expect(store.listCharges(), isEmpty);
    });
  });

  group('官方充电流水与账单配对', () {
    Map<String, dynamic> session(
      String id, {
      String start = '2026-12-20 22:00:00',
      String? amount,
    }) => {
      'sessionId': id,
      'source': 'zeekr',
      'startTime': start,
      'endTime': '2026-12-20 23:05:00',
      'durationMin': 65.0,
      'energyKwh': 50.0,
      'chargeType': 'dc',
      'stationName': '超充站',
      'amount': amount,
    };

    test('saveSessions 插入/更新，且不覆盖已有金额', () {
      expect(store.saveSessions([session('s1')]), {
        'inserted': 1,
        'updated': 0,
      });
      expect(store.saveSessions([session('s1', amount: '66.0')]), {
        'inserted': 0,
        'updated': 1,
      });
      expect(store.saveSessions([session('s2')]), {
        'inserted': 1,
        'updated': 0,
      });
      final rows = store.listSessions(yearMonth: '2026-12');
      expect(rows.length, 2);
      final s1 = rows.firstWhere((e) => e['sessionId'] == 's1');
      expect(s1['amount'], 66.0);
      expect(store.countSessions(), 2);
      expect(store.sessionMonths().first['count'], 2);
      expect(store.clearSessions(), 2);
    });

    Map<String, dynamic> payment(String id, {double amount = 66.0}) => {
      'paymentId': id,
      'source': 'ocr',
      'paidAt': '2026-12-20 22:03',
      'amount': amount,
      'energyKwh': 50.0,
      'stationName': '超充站',
      'orderTail': '1234',
      'confidence': 0.95,
      'status': 'pending',
      'imageSha': 'abc',
    };

    test('savePayments 幂等，重复插入跳过', () {
      expect(store.savePayments([payment('p1'), payment('p2')]), {
        'inserted': 2,
        'skipped': 0,
      });
      expect(store.savePayments([payment('p1')]), {
        'inserted': 0,
        'skipped': 1,
      });
      expect(store.listPayments(status: 'pending').length, 2);
      expect(store.paymentCounts()['pending'], 2);
    });

    test('linkPayment 回填金额、更新状态；unlinkSession 回滚', () {
      store.saveSessions([session('s1')]);
      store.savePayments([payment('p1')]);
      store.linkPayment('s1', 'p1', kind: 'strong', confidence: 'high');
      expect(store.paymentStatus('p1'), 'matched');
      expect(store.sessionForPayment('p1'), 's1');
      expect(store.listSessions().first['amount'], 66.0);
      expect(store.listSessions().first['amountSource'], 'ocr');
      expect(store.sessionIdsWithoutAmount(), isEmpty);
      expect(store.unlinkSession('s1'), isTrue);
      expect(store.unlinkSession('s1'), isFalse);
      expect(store.paymentStatus('p1'), 'pending');
      expect(store.listSessions().first['amount'], isNull);
      expect(store.sessionIdsWithoutAmount(), ['s1']);
    });

    test('linkPayment 抢占同一流水的旧支付会退回 pending，不存在的记录抛 StoreNotFound', () {
      store.saveSessions([session('s1'), session('s2')]);
      store.savePayments([payment('p1'), payment('p2')]);
      store.linkPayment('s1', 'p1');
      store.linkPayment('s1', 'p2');
      expect(store.paymentStatus('p1'), 'pending');
      expect(store.paymentStatus('p2'), 'matched');
      expect(store.sessionForPayment('p1'), isNull);
      expect(
        () => store.linkPayment('s1', 'missing'),
        throwsA(isA<StoreNotFound>()),
      );
      expect(
        () => store.linkPayment('missing', 'p1'),
        throwsA(isA<StoreNotFound>()),
      );
    });
  });

  group('行程 / 电耗 / 逆地理编码缓存', () {
    test('saveTrips 覆盖同 id，listTrips 只回窗口内', () {
      final d = today(1);
      expect(
        store.saveTrips([
          {
            'tripId': 't1',
            'startTime': '$d 08:00:00',
            'distanceKm': 12.5,
            'durationMinutes': 30.0,
            'startPlace': '家',
            'endPlace': '公司',
          },
          {'tripId': '', 'startTime': '$d 09:00:00'},
          {'tripId': 't-old', 'startTime': '2020-01-01 08:00:00'},
        ]),
        2,
      );
      expect(
        store.saveTrips([
          {
            'tripId': 't1',
            'startTime': '$d 08:00:00',
            'distanceKm': 13.5,
            'durationMinutes': 31.0,
          },
        ]),
        1,
      );
      final rows = store.listTrips(days: 30);
      expect(rows.length, 1);
      expect(rows.first['distanceKm'], 13.5);
      expect(rows.first['endPlace'], isNull);
    });

    test('saveEnergyDaily 同键 upsert，保留已有 dynamic/static，按日期升序', () {
      final d0 = today(0);
      final d1 = today(1);
      expect(
        store.saveEnergyDaily('VIN_KEY', [
          {
            'date': d1,
            'distanceKm': 30.0,
            'energyKwh': 5.5,
            'dynamicKwh': 4.8,
            'staticKwh': 0.7,
            'minutes': 45,
            'consumption': 18.3,
          },
          {
            'date': d0,
            'distanceKm': 20.0,
            'energyKwh': 3.8,
            'minutes': 31,
            'consumption': 19.0,
          },
          {'date': 'bad'},
        ]),
        2,
      );
      expect(
        store.saveEnergyDaily('VIN_KEY', [
          {
            'date': d1,
            'distanceKm': 31.0,
            'energyKwh': 5.6,
            'minutes': 46,
            'consumption': 18.1,
          },
        ]),
        1,
      );
      final rows = store.listEnergyDaily('VIN_KEY', days: 7);
      expect(rows.map((e) => e['date']), [d1, d0]);
      expect(rows.first['distanceKm'], 31.0);
      expect(rows.first['dynamicKwh'], 4.8);
      expect(store.energyDailyLatest('VIN_KEY'), d0);
      expect(store.listEnergyDaily('OTHER'), isEmpty);
    });

    test('geocode 缓存 JSON 往返，同 key 覆盖', () {
      expect(store.getGeocode('31.23040,121.47370'), isNull);
      store.saveGeocode('31.23040,121.47370', {
        'address': '上海市黄浦区',
        'city': '上海市',
      });
      expect(store.getGeocode('31.23040,121.47370')!['address'], '上海市黄浦区');
      store.saveGeocode('31.23040,121.47370', {'address': '新地址'});
      expect(store.getGeocode('31.23040,121.47370')!['address'], '新地址');
    });

    test('saveSnapshot 相同 SOC/续航/里程在 60 秒内不重复落库', () {
      store.saveSnapshot({
        'vin': 'V',
        'soc': 80.0,
        'rangeKm': 500.0,
        'odometerKm': 8000.0,
      });
      store.saveSnapshot({
        'vin': 'V',
        'soc': 80.0,
        'rangeKm': 500.0,
        'odometerKm': 8000.0,
      });
      expect(store.listSnapshots('V').length, 1);
      store.saveSnapshot({
        'vin': 'V',
        'soc': 79.0,
        'rangeKm': 500.0,
        'odometerKm': 8000.0,
      });
      expect(store.listSnapshots('V').length, 2);
    });
  });
}

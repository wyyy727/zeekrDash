import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:zeekr_core/zeekr_core.dart';

class _LiveMock extends MockZeekrClient {
  _LiveMock({super.clock});

  @override
  bool get isMock => false;

  bool failTrips = false;
  bool failEnergy = false;
  bool failChargeSessions = false;
  bool authExpired = false;
  List<Map<String, dynamic>>? tripsOverride;
  List<Map<String, dynamic>>? stationsOverride;
  Map<String, dynamic>? statusOverride;

  @override
  Future<List<Map<String, dynamic>>> getTrips({
    String? vin,
    int days = 30,
  }) async {
    if (failTrips) throw StateError('network down 13812345678');
    return tripsOverride ?? super.getTrips(vin: vin, days: days);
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
    if (failEnergy) throw StateError('network down');
    return super.getDailyEnergy(
      vin: vin,
      days: days,
      scope: scope,
      yearMonth: yearMonth,
    );
  }

  @override
  Future<List<Map<String, dynamic>>> getChargeSessions({String? vin}) async {
    if (authExpired) throw const ZeekrAuthError('登录状态已失效，请重新登录后再同步');
    if (failChargeSessions) throw StateError('network down');
    return super.getChargeSessions(vin: vin);
  }

  @override
  Future<List<Map<String, dynamic>>> getNearbyStations(
    double lat,
    double lng, {
    int zoom = 13,
  }) async {
    if (stationsOverride != null) return stationsOverride!;
    return super.getNearbyStations(lat, lng, zoom: zoom);
  }

  @override
  Future<Map<String, dynamic>> getVehicleStatus([String? vin]) async {
    if (statusOverride != null) return statusOverride!;
    return super.getVehicleStatus(vin);
  }
}

void main() {
  final now = DateTime(2026, 12, 23, 10, 0);
  late SqliteStore store;
  setUp(() => store = SqliteStore(':memory:', clock: () => now));
  tearDown(() => store.close());

  group('账单纯函数', () {
    test('渠道识别：优先极氪、排除充电宝、兜底 other、无法识别 null', () {
      expect(detectProvider('极氪能源', '超充费用'), 'zeekr');
      expect(detectProvider('星星充电', '快充'), 'starCharge');
      expect(detectProvider('某店', '购买充电宝'), isNull);
      expect(detectProvider('某电力公司', '电费'), 'other');
      expect(detectProvider('', ''), isNull);
      expect(providerName('teld'), '特来电');
      expect(providerName('unknown'), '其他');
    });

    test('时间解析兼容多格式、拒绝非法日期，格式化到分钟', () {
      expect(parseBillTime('2026-12-20 22:03:59')!.minute, 3);
      expect(parseBillTime('2026/12/20T22:03')!.day, 20);
      expect(parseBillTime('2026-12-20 22:03:00+08:00')!.hour, 22);
      expect(parseBillTime('2026-02-30 10:00'), isNull);
      expect(parseBillTime('not a time'), isNull);
      expect(formatBillMinute(DateTime(2026, 1, 2, 3, 4)), '2026-01-02 03:04');
    });

    test('extractCharges 去重、过滤非充电、排序并生成 12 位 recordId', () {
      final out = extractCharges([
        {
          'merchant': '极氪能源',
          'description': '充电',
          'amount': 60,
          'timestamp': '2026-12-20 10:00',
          'orderNo': 'abc',
        },
        {
          'merchant': '极氪能源',
          'description': '充电',
          'amount': 60,
          'timestamp': '2026-12-20 10:00',
          'orderNo': 'ABC',
        },
        {
          'merchant': '特来电',
          'description': '充电',
          'amount': 40,
          'timestamp': '2026-12-21 10:00',
        },
        {
          'merchant': '超市',
          'description': '日用品',
          'amount': 10,
          'timestamp': '2026-12-22 10:00',
        },
      ]);
      expect(out.length, 2);
      expect(out.first['provider'], 'teld');
      expect(out.last['recordId'].toString().length, 12);
      expect(out.last['amount'], 60.0);
    });

    test('candidateMatches / chooseMatch：唯一强匹配才高置信', () {
      final sessions = [
        {
          'sessionId': 's1',
          'startTime': '2026-12-20 22:00:00',
          'endTime': '2026-12-20 23:05:00',
          'energyKwh': 50.0,
          'durationMin': 65.0,
        },
        {
          'sessionId': 's2',
          'startTime': '2026-12-20 21:30:00',
          'endTime': '2026-12-20 22:30:00',
          'energyKwh': 49.0,
          'durationMin': 60.0,
        },
        {
          'sessionId': 's3',
          'startTime': '2026-12-19 10:00:00',
          'endTime': '2026-12-19 11:00:00',
          'energyKwh': 30.0,
        },
      ];
      final payment = {'paidAt': '2026-12-20 22:03', 'energyKwh': 50.0};
      final candidates = candidateMatches(payment, sessions);
      expect(candidates.map((e) => e['sessionId']), ['s1', 's2']);
      expect(candidates.first['kind'], 'strong');
      expect(candidates.last['kind'], 'weak');
      expect(chooseMatch([candidates.first])!['confidence'], 'high');
      expect(chooseMatch(candidates)!['confidence'], 'low');
      expect(chooseMatch([candidates.last])!['confidence'], 'low');
      expect(chooseMatch(const []), isNull);
      expect(
        candidateMatches({'paidAt': 'bad', 'energyKwh': 1}, sessions),
        isEmpty,
      );
      expect(
        candidateMatches({
          'paidAt': '2026-12-22 12:00',
          'energyKwh': 50,
        }, sessions),
        isEmpty,
      );
    });

    test('energyClose / unitPrice / sanityCheck 边界', () {
      expect(energyClose(50, 47.6), isTrue);
      expect(energyClose(50, 47.4), isFalse);
      expect(energyClose(0, 0), isFalse);
      expect(unitPrice(66, 50), 1.32);
      expect(unitPrice(null, 50), isNull);
      expect(unitPrice(66, 0), isNull);
      expect(
        sanityCheck({'amount': 66, 'energyKwh': 50, 'confidence': 0.9}).$1,
        isTrue,
      );
      expect(sanityCheck({'amount': 0, 'energyKwh': 50}).$1, isFalse);
      expect(sanityCheck({'amount': 660, 'energyKwh': 50}).$1, isFalse);
      expect(
        sanityCheck({'amount': 66, 'energyKwh': 50, 'confidence': 0.5}).$1,
        isFalse,
      );
    });

    test('buildSummary：按月窗口过滤、缺电量不影响合计、无数据返回空结构', () {
      final empty = buildSummary(const [], months: 6, now: now);
      expect(empty['totalAmount'], 0.0);
      expect(empty['totalEnergyKwh'], isNull);
      expect(empty['monthly'], isEmpty);
      final s = buildSummary(
        [
          {
            'timestamp': '2026-12-01 10:00:00',
            'amount': 60.0,
            'energyKwh': 40.0,
            'provider': 'zeekr',
          },
          {
            'timestamp': '2026-12-05 10:00:00',
            'amount': 30.0,
            'energyKwh': null,
            'provider': 'zeekr',
          },
          {
            'timestamp': '2026-11-10 10:00:00',
            'amount': 20.0,
            'energyKwh': 10.0,
            'provider': 'teld',
          },
          {
            'timestamp': '2026-06-30 10:00:00',
            'amount': 99.0,
            'energyKwh': 50.0,
            'provider': 'teld',
          },
        ],
        months: 6,
        now: now,
      );
      expect(s['totalCount'], 3);
      expect(s['totalAmount'], 110.0);
      expect(s['totalEnergyKwh'], 50.0);
      expect(s['avgUnitPrice'], 2.2);
      expect((s['monthly'] as List).length, 2);
      expect(((s['monthly'] as List).first as Map)['month'], '2026-12');
      expect(((s['monthly'] as List).first as Map)['count'], 2);
      expect((s['byProvider'] as List).first['provider'], 'zeekr');
    });
  });

  group('TripsService', () {
    test('mock 永不落库，参数校验', () async {
      final svc = TripsService(
        MockZeekrClient(clock: () => now),
        store,
        clock: () => now,
      );
      final res = await svc.getTrips(days: 7);
      expect((res['data'] as List), isNotEmpty);
      expect(store.listTrips(days: 7), isEmpty);
      expect(() => svc.getTrips(days: 0), throwsArgumentError);
      expect(() => svc.getTrips(days: 366), throwsArgumentError);
    });

    test('真实模式落库、300s TTL 命中缓存、过期回源失败返回 stale', () async {
      final client = _LiveMock(clock: () => now);
      final svc = TripsService(client, store, clock: () => now);
      final first = await svc.getTrips(days: 7, vin: 'V');
      expect((first['data'] as List).length, greaterThan(1));
      expect(store.listTrips(days: 7).length, (first['data'] as List).length);
      final second = await svc.getTrips(days: 7, vin: 'V');
      expect(second['cached'], isTrue);
      client.failTrips = true;
      final stale = await svc.getTrips(days: 7, vin: 'V', force: true);
      expect(stale['stale'], isTrue);
      expect((stale['data'] as List).length, (first['data'] as List).length);
    });
  });

  group('EnergyService', () {
    test('参数校验与当月月报拒绝', () async {
      final svc = EnergyService(
        _LiveMock(clock: () => now),
        store,
        clock: () => now,
      );
      expect(() => svc.getDailyEnergy(days: 32), throwsArgumentError);
      expect(() => svc.getDailyEnergy(scope: 'year'), throwsArgumentError);
      expect(
        () => svc.getDailyEnergy(yearMonth: '2026-1'),
        throwsArgumentError,
      );
      expect(() => svc.getMonthEnergy('2026-12'), throwsArgumentError);
      expect(() => svc.getMonthEnergy('bad'), throwsArgumentError);
      expect(() => svc.getEnergyTrend(days: 366), throwsArgumentError);
      expect(
        () => svc.syncEnergyWindow(days: 61),
        throwsA(isA<EnergyWindowError>()),
      );
      expect(
        () => svc.syncEnergyWindow(days: 0),
        throwsA(isA<EnergyWindowError>()),
      );
      final hist = await svc.getMonthEnergy('2026-11');
      expect((hist['data'] as Map).containsKey('series'), isTrue);
    });

    test('mock 模式 sync 不写库，返回 mode=mock', () async {
      final svc = EnergyService(
        MockZeekrClient(clock: () => now),
        store,
        clock: () => now,
      );
      final res = await svc.getDailyEnergy(days: 7);
      expect((res['data'] as Map)['days'], 7);
      final sync = await svc.syncEnergyWindow(days: 60);
      expect(sync['mode'], 'mock');
      expect(sync['written'], 0);
      expect(store.listEnergyDaily(mockVin, days: 30), isEmpty);
    });

    test('真实模式日统计落库；60 天回补拆 2 批；断网回退本地缓存', () async {
      final client = _LiveMock(clock: () => now);
      final svc = EnergyService(client, store, clock: () => now);
      final sync = await svc.syncEnergyWindow(days: 60, vin: 'V');
      expect(sync['batches'], 2);
      expect(sync['days'], 60);
      expect(sync['written'], greaterThan(0));
      expect(sync['earliest'], isNotNull);
      expect(store.listEnergyDaily('V', days: 31), isNotEmpty);
      expect(svc.energyFromStore('V', 30), isNotNull);
      client.failEnergy = true;
      final fallback = await svc.getDailyEnergy(days: 30, vin: 'V');
      expect(fallback['cached'], isTrue);
      expect((fallback['data'] as Map)['fromCache'], isTrue);
      expect(
        () => svc.getDailyEnergy(days: 30, vin: 'OTHER'),
        throwsStateError,
      );
    });
  });

  group('ChargesService', () {
    Map<String, dynamic> sessionRow() => {
      'sessionId': 's1',
      'source': 'zeekr',
      'startTime': '2026-12-20 22:00:00',
      'endTime': '2026-12-20 23:05:00',
      'durationMin': 65.0,
      'energyKwh': 50.0,
      'chargeType': 'dc',
      'stationName': '极氪超充站',
    };

    test('getSessions 汇总口径：缺电量、估算金额不计入合计与单价', () async {
      store.saveSessions([
        sessionRow(),
        {
          ...sessionRow(),
          'sessionId': 's2',
          'chargeType': 'ac',
          'energyKwh': null,
          'durationMin': 35.0,
        },
        {
          ...sessionRow(),
          'sessionId': 's3',
          'energyKwh': 10.0,
          'amount': 9.9,
          'amountSource': 'estimate',
        },
      ]);
      final svc = ChargesService(
        _LiveMock(clock: () => now),
        store,
        clock: () => now,
      );
      final data = (await svc.getSessions())['data'] as Map<String, dynamic>;
      expect(data['yearMonth'], '2026-12');
      expect(data['count'], 3);
      expect(data['totalKwh'], 60.0);
      expect(data['amountCount'], 0);
      expect(data['unitPrice'], isNull);
      expect(data['estimatedCount'], 1);
      expect(data['pendingPayments'], 0);
      expect((data['records'] as List).length, 3);
      final months = (await svc.getMonths())['data'] as Map<String, dynamic>;
      expect((months['months'] as List).first['yearMonth'], 'currentMonth');
      expect(months['totalCount'], 3);
      expect(() => svc.getSessions(yearMonth: '2026-13'), throwsArgumentError);
      expect(() => svc.getMonths(), returnsNormally);
    });

    test('getSessionsPage 分页不改变整月汇总，末页/越界 hasMore=false', () async {
      store.saveSessions([
        for (int i = 1; i <= 5; i++)
          {
            ...sessionRow(),
            'sessionId': 'p$i',
            'energyKwh': i * 10.0,
            'amount': i * 6.5,
            'amountSource': 'manual',
          },
      ]);
      store.saveSessions([
        {
          ...sessionRow(),
          'sessionId': 'other-month',
          'startTime': '2026-11-10 08:00:00',
          'endTime': '2026-11-10 09:00:00',
        },
      ]);
      final svc = ChargesService(
        _LiveMock(clock: () => now),
        store,
        clock: () => now,
      );
      Future<Map<String, dynamic>> page(int offset, {int limit = 2}) async {
        final res = await svc.getSessionsPage(
          yearMonth: 'currentMonth',
          limit: limit,
          offset: offset,
        );
        return res['data'] as Map<String, dynamic>;
      }

      final p0 = await page(0);
      expect(p0['yearMonth'], '2026-12');
      expect(p0['count'], 5);
      expect(p0['totalKwh'], 150.0);
      expect(p0['amountCount'], 5);
      expect(p0['amountTotal'], 97.5);
      expect(p0['totalCount'], 5);
      expect(p0['pageSize'], 2);
      expect(p0['offset'], 0);
      expect(p0['loaded'], 2);
      expect(p0['hasMore'], isTrue);
      expect((p0['records'] as List).length, 2);

      final p2 = await page(2);
      expect((p2['records'] as List).length, 2);
      expect(p2['hasMore'], isTrue);
      expect(p2['totalKwh'], 150.0);

      final last = await page(4);
      expect(last['loaded'], 1);
      expect(last['hasMore'], isFalse);
      expect(last['totalCount'], 5);
      expect(last['count'], 5);

      final beyond = await page(10);
      expect(beyond['records'], isEmpty);
      expect(beyond['loaded'], 0);
      expect(beyond['hasMore'], isFalse);
      expect(beyond['totalKwh'], 150.0);

      expect(() => svc.getSessionsPage(limit: 0), throwsArgumentError);
      expect(() => svc.getSessionsPage(limit: 201), throwsArgumentError);
      expect(() => svc.getSessionsPage(offset: -1), throwsArgumentError);

      final mockSvc = ChargesService(
        MockZeekrClient(clock: () => now),
        store,
        clock: () => now,
      );
      final whole =
          (await mockSvc.getSessions())['data'] as Map<String, dynamic>;
      final mockPage =
          (await mockSvc.getSessionsPage(limit: 2))['data']
              as Map<String, dynamic>;
      expect(mockPage['loaded'], 2);
      expect(mockPage['totalCount'], whole['count']);
      expect(mockPage['totalKwh'], whole['totalKwh']);
      expect(mockPage['hasMore'], (whole['count'] as int) > 2);
    });

    test('commitReceipts 强匹配自动配对并幂等；手工解绑/重绑', () async {
      store.saveSessions([sessionRow()]);
      final svc = ChargesService(
        _LiveMock(clock: () => now),
        store,
        clock: () => now,
      );
      final row = {
        'amount': 66.0,
        'energyKwh': 50.0,
        'startAt': '2026-12-20 22:03',
        'stationName': '极氪超充站',
        'orderNoTail4': '8888',
        'confidence': 0.95,
      };
      final res =
          (await svc.commitReceipts(rows: [row], imageSha8: 'abc12345'))['data']
              as Map<String, dynamic>;
      expect(res['inserted'], 1);
      expect(res['linked'], 1);
      expect(res['pending'], 0);
      final sess = store.listSessions().first;
      expect(sess['amount'], 66.0);
      expect(sess['amountSource'], 'ocr');
      final again =
          (await svc.commitReceipts(rows: [row], imageSha8: 'abc12345'))['data']
              as Map<String, dynamic>;
      expect(again['skipped'], 1);
      expect(store.listPayments().length, 1);
      final paymentId = store.listPayments().first['paymentId'] as String;
      expect(paymentId.length, 16);
      await svc.unlinkPayment(paymentId);
      expect(store.paymentStatus(paymentId), 'pending');
      expect(store.listSessions().first['amount'], isNull);
      expect(() => svc.unlinkPayment(paymentId), throwsA(isA<StoreNotFound>()));
      await svc.linkPayment(paymentId, 's1');
      expect(store.paymentStatus(paymentId), 'matched');
      expect(
        () => svc.linkPayment('nope', 's1'),
        throwsA(isA<StoreNotFound>()),
      );
    });

    test('弱匹配/多候选留 pending；无候选 unmatched；手工补录', () async {
      store.saveSessions([sessionRow()]);
      final svc = ChargesService(
        _LiveMock(clock: () => now),
        store,
        clock: () => now,
      );
      final weak = {
        'amount': 40.0,
        'energyKwh': 33.0,
        'startAt': '2026-12-20 21:50',
        'orderNoTail4': '0001',
      };
      final res =
          (await svc.commitReceipts(rows: [weak]))['data']
              as Map<String, dynamic>;
      expect(res['pending'], 1);
      final listed =
          (await svc.listPayments(status: 'pending'))['data']
              as Map<String, dynamic>;
      expect((listed['payments'] as List).length, 1);
      expect(
        ((listed['payments'] as List).first as Map)['candidates'],
        isNotEmpty,
      );
      final none = {
        'amount': 20.0,
        'energyKwh': 10.0,
        'startAt': '2026-12-19 10:00',
        'orderNoTail4': '0002',
      };
      final res2 =
          (await svc.commitReceipts(rows: [none]))['data']
              as Map<String, dynamic>;
      expect(res2['unmatched'], 1);
      final ghost = await svc.addManualPayment({
        'amount': 88.0,
        'paidAt': '2026-12-20 22:10',
        'sessionId': 'ghost',
      });
      expect((ghost['data'] as Map)['unmatched'], 1);
      expect(
        () => svc.addManualPayment({'amount': 0, 'paidAt': '2026-12-20 22:10'}),
        throwsArgumentError,
      );
      expect(
        () => svc.addManualPayment({'amount': 12, 'paidAt': 'bad'}),
        throwsArgumentError,
      );
      expect(() => svc.commitReceipts(rows: const []), throwsArgumentError);
      expect(() => svc.listPayments(status: 'bad'), throwsArgumentError);
    });

    test('syncSessions 10 秒冷却、登录失效映射 ZeekrAuthError、mock 不落库', () async {
      final client = _LiveMock(clock: () => now);
      final svc = ChargesService(client, store, clock: () => now);
      final res = await svc.syncSessions();
      expect((res['data'] as Map)['persisted'], isTrue);
      expect(store.countSessions(), greaterThan(0));
      expect(() => svc.syncSessions(), throwsStateError);
      client.authExpired = true;
      final later = ChargesService(
        client,
        store,
        clock: () => now.add(const Duration(seconds: 11)),
      );
      expect(() => later.syncSessions(), throwsA(isA<ZeekrAuthError>()));
      final mockSvc = ChargesService(
        MockZeekrClient(clock: () => now),
        store,
        clock: () => now,
      );
      final mockRes = await mockSvc.syncSessions();
      expect((mockRes['data'] as Map)['persisted'], isFalse);
      expect(() => mockSvc.commitReceipts(rows: [{}]), throwsStateError);
      final mockSessions =
          (await mockSvc.getSessions())['data'] as Map<String, dynamic>;
      expect(mockSessions['count'], greaterThan(0));
    });
  });

  group('StationsService', () {
    test('mock 附近站：距离升序、分页、筛选与参数校验', () async {
      final svc = StationsService(
        MockZeekrClient(clock: () => now),
        store,
        clock: () => now,
      );
      final res =
          (await svc.getNearby(lat: 31.2304, lng: 121.4737, limit: 5))['data']
              as Map<String, dynamic>;
      final stations = res['stations'] as List;
      expect(stations.length, 5);
      expect(res['total'], 24);
      expect(res['hasMore'], isTrue);
      final distances = stations
          .map((e) => (e as Map)['distanceKm'] as double)
          .toList();
      expect(distances, orderedEquals([...distances]..sort()));
      final page2 =
          (await svc.getNearby(
                lat: 31.2304,
                lng: 121.4737,
                limit: 5,
                offset: 5,
              ))['data']
              as Map<String, dynamic>;
      expect(page2['stations'], isNot(equals(stations)));
      final self =
          (await svc.getNearby(
                lat: 31.2304,
                lng: 121.4737,
                selfOnly: true,
              ))['data']
              as Map<String, dynamic>;
      expect(
        (self['stations'] as List).every(
          (e) => (e as Map)['selfOperate'] == true,
        ),
        isTrue,
      );
      final dc =
          (await svc.getNearby(
                lat: 31.2304,
                lng: 121.4737,
                connector: 'dc',
              ))['data']
              as Map<String, dynamic>;
      expect(
        (dc['stations'] as List).every(
          (e) => ((e as Map)['dcCount'] as int) > 0,
        ),
        isTrue,
      );
      final cheap =
          (await svc.getNearby(
                lat: 31.2304,
                lng: 121.4737,
                maxPrice: 1.0,
                limit: 50,
              ))['data']
              as Map<String, dynamic>;
      expect(cheap['priceFilterApplied'], isTrue);
      expect(
        (cheap['stations'] as List).every(
          (e) => (((e as Map)['price'] as Map)['totalPrice'] as num) <= 1.0,
        ),
        isTrue,
      );
      expect(() => svc.getNearby(lat: 91, lng: 0), throwsArgumentError);
      expect(
        () => svc.getNearby(lat: 0, lng: 0, limit: 0),
        throwsArgumentError,
      );
      expect(
        () => svc.getNearby(lat: 0, lng: 0, connector: 'x'),
        throwsArgumentError,
      );
      expect(
        () => svc.getNearby(lat: 0, lng: 0, maxPrice: 0),
        throwsArgumentError,
      );
    });

    test('mock 站点详情与不存在', () async {
      final svc = StationsService(
        MockZeekrClient(clock: () => now),
        store,
        clock: () => now,
      );
      final res =
          (await svc.getStation('mock-station-1'))['data']
              as Map<String, dynamic>;
      expect((res['station'] as Map)['stationId'], 'mock-station-1');
      expect(res['dynamic'], isNull);
      expect(() => svc.getStation('missing'), throwsA(isA<StoreNotFound>()));
    });

    test('真实模式价格只发 stationId，不转发用户坐标；筛选按真实价格生效', () async {
      final requests = <http.Request>[];
      final haohan = HaohanClient(
        host: 'https://haohan.test',
        channelId: 'chan',
        httpClient: MockClient((req) async {
          requests.add(req);
          final id = (jsonDecode(req.body) as Map)['stationId'];
          final total = id == 'cheap' ? 0.9 : 1.8;
          final payload = {
            'code': '0000',
            'data': {
              'stationId': id,
              'name': '站-$id',
              'address': '地址',
              'totalPrice': total,
              'feeElectric': total - 0.3,
              'serviceFee': 0.3,
              'parkFreeFlag': id == 'cheap',
              'score': 4.5,
            },
          };
          return http.Response.bytes(
            utf8.encode(jsonEncode(payload)),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      final client = _LiveMock(clock: () => now)
        ..stationsOverride = [
          {
            'stationId': 'expensive',
            'name': '贵站',
            'lat': 31.2314,
            'lng': 121.4737,
            'dcCount': 2,
            'acCount': 0,
          },
          {
            'stationId': 'cheap',
            'name': '便宜站',
            'lat': 31.2324,
            'lng': 121.4737,
            'dcCount': 1,
            'acCount': 2,
          },
        ];
      final svc = StationsService(
        client,
        store,
        haohan: haohan,
        clock: () => now,
      );
      final res =
          (await svc.getNearby(
                lat: 31.2304,
                lng: 121.4737,
                maxPrice: 1.0,
              ))['data']
              as Map<String, dynamic>;
      expect(res['priceAvailable'], isTrue);
      expect((res['stations'] as List).map((e) => (e as Map)['stationId']), [
        'cheap',
      ]);
      expect(requests, isNotEmpty);
      for (final req in requests) {
        expect(req.headers['channelId'], 'chan');
        expect(req.headers['authorization'], isNull);
        final body = jsonDecode(req.body) as Map;
        expect(body.keys, ['stationId']);
        expect(req.body.contains('31.23'), isFalse);
        expect(req.body.contains('121.47'), isFalse);
      }
      final detail =
          (await svc.getStation('cheap'))['data'] as Map<String, dynamic>;
      expect((detail['station'] as Map)['price']['totalPrice'], 0.9);
    });
  });

  group('LocationService', () {
    _LiveMock carWith({double? lat = 31.2304, double? lng = 121.4737}) =>
        _LiveMock(clock: () => now)
          ..statusOverride = {
            'latitude': lat,
            'longitude': lng,
            'lastUpdateTs': '2026-12-23 09:59:00',
          };

    test('无 key 降级：位置可用、地址/天气/地图为空或 false', () async {
      final svc = LocationService(carWith(), store, clock: () => now);
      final loc = (await svc.getLocation())['data'] as Map<String, dynamic>;
      expect(loc['available'], isTrue);
      expect(loc['lat'], 31.2304);
      expect(loc['address'], isNull);
      expect(loc['mapAvailable'], isFalse);
      final weather = (await svc.getWeather())['data'] as Map<String, dynamic>;
      expect(weather['available'], isFalse);
      expect(weather['reason'], '未配置 TENCENT_MAP_KEY');
      expect(await svc.getMapImage(), isNull);
    });

    test('坐标缺失：available=false reason 车辆尚未上报位置', () async {
      final svc = LocationService(
        carWith(lat: null, lng: null),
        store,
        clock: () => now,
      );
      final loc = (await svc.getLocation())['data'] as Map<String, dynamic>;
      expect(loc['available'], isFalse);
      expect(loc['reason'], '车辆尚未上报位置');
      final weather = (await svc.getWeather())['data'] as Map<String, dynamic>;
      expect(weather['available'], isFalse);
    });

    test('有 key 时命中本地逆地理缓存（fromCache=true），关闭开关立即不可用', () async {
      store.saveGeocode('31.23040,121.47370', {
        'address': '上海市黄浦区演示路',
        'city': '上海市',
      });
      final map = TencentMapClient('fake-key');
      final svc = LocationService(
        carWith(),
        store,
        mapClient: map,
        clock: () => now,
      );
      expect(svc.mapAvailable, isTrue);
      final loc = (await svc.getLocation())['data'] as Map<String, dynamic>;
      expect(loc['addressFromCache'], isTrue);
      expect((loc['address'] as Map)['address'], '上海市黄浦区演示路');
      final off = LocationService(
        carWith(),
        store,
        mapClient: map,
        mapEnabled: false,
        clock: () => now,
      );
      expect(off.mapAvailable, isFalse);
      expect(((await off.getLocation())['data'] as Map)['address'], isNull);
    });

    test('60s 位置缓存与 resetPositionCache', () async {
      var t = now;
      final client = carWith();
      final svc = LocationService(client, store, clock: () => t);
      expect(((await svc.getLocation())['data'] as Map)['lat'], 31.2304);
      client.statusOverride = {
        'latitude': 30.0,
        'longitude': 120.0,
        'lastUpdateTs': '2026-12-23 09:59:00',
      };
      expect(((await svc.getLocation())['data'] as Map)['lat'], 31.2304);
      t = now.add(const Duration(seconds: 61));
      expect(((await svc.getLocation())['data'] as Map)['lat'], 30.0);
      svc.resetPositionCache();
      client.statusOverride = {'latitude': 29.0, 'longitude': 119.0};
      expect(((await svc.getLocation())['data'] as Map)['lat'], 29.0);
      expect(svc.coordKey(31.2304, 121.4737), '31.23040,121.47370');
    });
  });

  group('隐私与配置', () {
    test('redactText 去除 VIN/手机号/长数字，保留普通金额文本', () {
      final text = redactText(
        'VIN L6TDEMOCK00000001 手机 13812345678 订单 1234567890123456 金额 58.50 元',
      );
      expect(text.contains('L6TDEMOCK00000001'), isFalse);
      expect(text.contains('13812345678'), isFalse);
      expect(text.contains('1234567890123456'), isFalse);
      expect(text.contains('58.50'), isTrue);
      expect(text.contains('  '), isFalse);
      // VIN 规范排除 I/O/Q：mock VIN 含 O 不算合法 VIN，换一个合规 17 位串验证。
      expect(looksLikeVin('L6TDEM0CK00000001'), isTrue);
      expect(looksLikeVin('L6TDEM0CK0000000I'), isFalse);
    });

    test('redactJson 递归处理 Map/List/String，数字原样', () {
      final out = redactJson({
        'note': '联系 13812345678',
        'list': [
          '13812345678',
          12.5,
          {'vin': 'L6TDEMOCK00000001'},
        ],
      }) as Map;
      expect((out['note'] as String).contains('13812345678'), isFalse);
      expect((out['list'] as List)[0], '');
      expect((out['list'] as List)[1], 12.5);
      expect(((out['list'] as List)[2] as Map)['vin'], '');
    });

    test('redactReceiptRow 白名单 + 正则：只留金额/电量/时间/站点/订单尾号/置信度', () {
      final out = redactReceiptRow({
        'amount': 66.0,
        'energyKwh': 50,
        'startAt': '2026-12-20 22:03',
        'stationName': '超充站 13812345678',
        'orderNoTail4': '8888',
        'confidence': 0.95,
        'rawText': 'VIN L6TDEMOCK00000001',
      });
      expect(out.containsKey('rawText'), isFalse);
      expect(out['amount'], 66.0);
      expect((out['stationName'] as String).contains('13812345678'), isFalse);
    });

    test('parseEnv* 与 AppConfig 数据源选择/缺省 key', () {
      expect(parseEnvBool(' TRUE '), isTrue);
      expect(parseEnvBool('0'), isFalse);
      expect(parseEnvBool('', defaultValue: true), isTrue);
      expect(parseEnvDouble(' 1.25 '), 1.25);
      expect(parseEnvDouble('x', defaultValue: 2.0), 2.0);
      expect(parseEnvInt(' 300 '), 300);
      expect(parseEnvInt('x', defaultValue: 5), 5);
      const empty = AppConfig();
      expect(empty.isConfigured, isFalse);
      expect(empty.useMock, isTrue);
      expect(empty.missingKeys().length, 6);
      expect(empty.missingKeys().first, 'ZEEKR_HMAC_ACCESS_KEY');
      const live = AppConfig(
        hmacAccessKey: 'a',
        hmacSecretKey: 'b',
        deepseekBaseUrl: 'https://x/',
        dataSource: 'auto',
      );
      expect(live.isConfigured, isTrue);
      expect(live.useMock, isFalse);
      expect(live.visionApiUrl, 'https://x/chat/completions');
      expect(
        const AppConfig(
          hmacAccessKey: 'a',
          hmacSecretKey: 'b',
          dataSource: 'mock',
        ).useMock,
        isTrue,
      );
      expect(const AppConfig(dataSource: 'live').useMock, isFalse);
      expect(AppConfig.fromEnvironment().dataSource, 'auto');
    });

    test('ZeekrConfig.fromEnvironment 读取注入值，默认密钥兜底，toString 不泄密', () {
      const env = {
        'ZEEKR_HMAC_ACCESS_KEY': 'access',
        'ZEEKR_HMAC_SECRET_KEY': 'secret',
        'TENCENT_MAP_KEY': ' map-key ',
        'ZEEKR_TSP_PLATFORM': '7',
      };
      final cfg = ZeekrConfig.fromEnvironment(env);
      expect(cfg.isConfigured, isTrue);
      expect(cfg.hasGatewayKeys, isFalse);
      expect(cfg.tencentMapKey, 'map-key');
      expect(cfg.tspPlatform, '7');
      expect(cfg.caSecret, ZeekrConfig.defaultCaSecret);
      expect(cfg.missingKeyNames.length, 4);
      expect(cfg.toString(), isNot(contains('secret')));
      expect(cfg.toString(), isNot(contains('map-key')));
    });
  });

  group('前台回补（替代 scheduler）', () {
    test('真实数据源：一次刷新回补行程 7 天 + 电耗 60 天（2 批）并落库', () async {
      final client = _LiveMock(clock: () => now);
      final svc = ForegroundSync(
        trips: TripsService(client, store, clock: () => now),
        energy: EnergyService(client, store, clock: () => now),
      );
      final res = await svc.refresh(vin: 'V');
      final trips = res['trips'] as Map<String, dynamic>;
      final energy = res['energy'] as Map<String, dynamic>;
      expect(trips['ok'], isTrue);
      expect(trips['count'], greaterThan(0));
      expect(energy['ok'], isTrue);
      expect(energy['batches'], 2);
      expect(energy['days'], 60);
      expect(store.listTrips(days: 7), isNotEmpty);
      expect(store.listEnergyDaily('V', days: 31), isNotEmpty);
      // 第二次刷新幂等，不产生重复行。
      final beforeTrips = store.listTrips(days: 7).length;
      final beforeEnergy = store.listEnergyDaily('V', days: 60).length;
      await svc.refresh(vin: 'V');
      expect(store.listTrips(days: 7).length, beforeTrips);
      expect(store.listEnergyDaily('V', days: 60).length, beforeEnergy);
    });

    test('两项互不拖累：行程失败不影响电耗，错误文本脱敏', () async {
      final client = _LiveMock(clock: () => now)..failTrips = true;
      final svc = ForegroundSync(
        trips: TripsService(client, store, clock: () => now),
        energy: EnergyService(client, store, clock: () => now),
      );
      final res = await svc.refresh(vin: 'V');
      expect((res['trips'] as Map)['ok'], isFalse);
      expect(
        '${(res['trips'] as Map)['error']}',
        isNot(contains('13812345678')),
      );
      expect((res['energy'] as Map)['ok'], isTrue);
    });

    test('mock 数据源：刷新不落任何库', () async {
      final client = MockZeekrClient(clock: () => now);
      final svc = ForegroundSync(
        trips: TripsService(client, store, clock: () => now),
        energy: EnergyService(client, store, clock: () => now),
      );
      final res = await svc.refresh();
      expect((res['trips'] as Map)['ok'], isTrue);
      expect((res['energy'] as Map)['ok'], isTrue);
      expect((res['energy'] as Map)['written'], 0);
      expect(store.listTrips(days: 7), isEmpty);
      expect(store.listEnergyDaily(mockVin, days: 30), isEmpty);
    });
  });

  test('SqliteStore(isMock: true) 所有写入口均 no-op', () {
    final mockStore = SqliteStore(':memory:', isMock: true);
    addTearDown(mockStore.close);
    expect(
      mockStore.saveCharges([
        {'recordId': 'r1', 'timestamp': '2026-12-01 10:00', 'amount': 1},
      ]),
      0,
    );
    expect(
      mockStore.saveSessions([
        {'sessionId': 's1', 'startTime': '2026-12-01 10:00'},
      ]),
      {'inserted': 0, 'updated': 0},
    );
    expect(
      mockStore.savePayments([
        {'paymentId': 'p1', 'amount': 1},
      ]),
      {'inserted': 0, 'skipped': 0},
    );
    expect(
      mockStore.saveTrips([
        {'tripId': 't1', 'startTime': '2026-12-01 10:00'},
      ]),
      0,
    );
    expect(
      mockStore.saveEnergyDaily('V', [
        {'date': '2026-12-01', 'distanceKm': 1.0, 'energyKwh': 0.2},
      ]),
      0,
    );
    mockStore.saveSnapshot({'vin': 'V', 'soc': 50});
    mockStore.saveGeocode('1,2', {'address': 'x'});
    expect(() => mockStore.linkPayment('s1', 'p1'), throwsStateError);
    expect(mockStore.unlinkSession('s1'), isFalse);
    expect(mockStore.clearCharges(), 0);
    expect(mockStore.clearSessions(), 0);
    expect(mockStore.clearPayments(), 0);
    expect(mockStore.listCharges(), isEmpty);
    expect(mockStore.listSessions(), isEmpty);
    expect(mockStore.listPayments(), isEmpty);
    expect(mockStore.listTrips(), isEmpty);
    expect(mockStore.listEnergyDaily('V'), isEmpty);
    expect(mockStore.listSnapshots('V'), isEmpty);
    expect(mockStore.getGeocode('1,2'), isNull);
  });
}

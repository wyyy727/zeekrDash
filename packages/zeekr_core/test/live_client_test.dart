import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:zeekr_core/zeekr_core.dart';

void main() {
  group('LiveZeekrClient（MockTransport，不触网、不打真车）', () {
    test('GW1 响应缺 code 且无 success 不当作成功（与 Python 600-611 对齐）', () async {
      final cfg = ZeekrConfig(
        prodSecret: 'p' * 32,
        vinKey: '0123456789abcdef',
        vinIv: 'abcdef0123456789',
        passwordPublicKey: 'x',
      );
      final client = await LiveZeekrClient.create(
        cfg,
        store: MemorySessionStore(),
        httpClient: MockClient(
          (req) async => http.Response(jsonEncode({'msg': 'ok'}), 200),
        ),
      );
      final r = await client.sendSmsCode('13800138000');
      expect(r['success'], isFalse);
    });

    test('GW1 响应 code=0 视为成功', () async {
      final cfg = ZeekrConfig(
        prodSecret: 'p' * 32,
        vinKey: '0123456789abcdef',
        vinIv: 'abcdef0123456789',
        passwordPublicKey: 'x',
      );
      final client = await LiveZeekrClient.create(
        cfg,
        store: MemorySessionStore(),
        httpClient: MockClient(
          (req) async => http.Response(jsonEncode({'code': 0}), 200),
        ),
      );
      final r = await client.sendSmsCode('13800138000');
      expect(r['success'], isTrue);
    });

    test('车控总闸门：ALLOW_COMMANDS 未开时连验证过的指令也不下发', () async {
      var requests = 0;
      final cfg = ZeekrConfig(
        prodSecret: 'p' * 32,
        vinKey: '0123456789abcdef',
        vinIv: 'abcdef0123456789',
        passwordPublicKey: 'x',
        allowCommands: false,
      );
      final client = await LiveZeekrClient.create(
        cfg,
        store: MemorySessionStore(),
        httpClient: MockClient((req) async {
          requests++;
          return http.Response('{}', 200);
        }),
      );
      final r = await client.sendCommand('lock');
      expect(r['success'], isFalse);
      expect(r['reason'], 'commands_disabled');
      expect(requests, 0);

      // 默认仍是关；白名单签名参数是字符串 true/false。
      expect(ZeekrConfig(prodSecret: 'p' * 32).allowCommands, isFalse);
      expect(commandMap['lock']!.value, isA<String>());
      expect(commandMap['lock']!.value, 'true');
      expect(commandMap['unlock']!.value, 'true');
    });

    test('已持久化会话：状态接口带 GW3 签名并归一化', () async {
      final store = MemorySessionStore({
        'gw1_jwt': 'gw1-token',
        'gw3_token': 'gw3-token',
        'active_vin': 'L6TDEMOCK00000001',
        'device_id': 'dev-1',
      });
      var requests = 0;
      final mock = MockClient((req) async {
        requests++;
        expect(req.method, 'GET');
        expect(req.url.host, 'snc-tsp-api.zeekrlife.com');
        expect(req.headers['X-SIGNATURE'], isNotEmpty);
        expect(req.headers['X-APP-ID'], gw3AppId);
        expect(req.headers['X-API-SIGNATURE-VERSION'], '2.0');
        expect(req.headers['X-VIN'], isNotEmpty); // AES 密文，不是明文 VIN
        expect(req.headers['X-VIN'], isNot('L6TDEMOCK00000001'));
        expect(req.headers['Authorization'], 'Bearer gw3-token');
        expect(req.headers['X-TIMESTAMP'], isNotEmpty);
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'code': 0,
              'data': {
                'vehicleStatus': {
                  'electricVehicleStatusChargeLevel': 68,
                  'rangeKm': 510,
                  'totalMileage': 8642,
                  'lockStatus': 1,
                },
              },
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final cfg = ZeekrConfig(
        prodSecret: '0123456789abcdef0123456789abcdef',
        vinKey: 'vin-key-0123456789',
        vinIv: 'vin-iv-0123456789',
        passwordPublicKey: 'x',
      );
      final client = await LiveZeekrClient.create(
        cfg,
        store: store,
        httpClient: mock,
      );
      expect(client.isMock, isFalse);
      expect(await client.isAuthenticated(), isTrue);
      final status = await client.getVehicleStatus();
      expect(requests, 1);
      expect(status['soc'], 68);
      expect(status['vin'], 'L6TDEMOCK00000001');
      expect(status['isLocked'], isTrue);
      await client.logout();
      expect(await client.isAuthenticated(), isFalse);
      expect(await store.read(), isNull);
    });

    test('状态接口无效数据 → status_unavailable（不静默返回假值）', () async {
      final store = MemorySessionStore({
        'gw1_jwt': 'x',
        'gw3_token': 't',
        'active_vin': 'L6TDEMOCK00000001',
      });
      final mock = MockClient(
        (req) async => http.Response(jsonEncode({'code': 0, 'data': {}}), 200),
      );
      final cfg = ZeekrConfig(
        prodSecret: 'p' * 32,
        vinKey: '0123456789abcdef',
        vinIv: 'abcdef0123456789',
        passwordPublicKey: 'x',
      );
      final client = await LiveZeekrClient.create(
        cfg,
        store: store,
        httpClient: mock,
      );
      expect(client.getVehicleStatus(), throwsA(isA<ZeekrAPIError>()));
    });

    test('空会话：未登录不报错，登出幂等', () async {
      final store = MemorySessionStore();
      final mock = MockClient(
        (req) async => http.Response(jsonEncode({'code': 0, 'data': []}), 200),
      );
      final cfg = ZeekrConfig(
        prodSecret: 'p' * 32,
        vinKey: '0123456789abcdef',
        vinIv: 'abcdef0123456789',
        passwordPublicKey: 'x',
      );
      final client = await LiveZeekrClient.create(
        cfg,
        store: store,
        httpClient: mock,
      );
      expect(await client.isAuthenticated(), isFalse);
      await client.logout();
      expect(await store.read(), isNull);
      // 没有车辆时 getVehicleStatus 抛 no_vehicle（会先拉车辆列表）。
      expect(client.getVehicleStatus(), throwsA(isA<ZeekrAPIError>()));
    });
  });

  group('normalize 纯函数', () {
    test('日能耗：数组转 series、总量/均耗/充电次数', () {
      final d = normalizeDailyEnergy({
        'dailyMileageX': ['2026-12-20', '2026-12-21'],
        'dailyMileageY': [31.5, 12],
        'drivingTimeY': [44, 20],
        'dynamicEcY': [5.2, 1.9],
        'staticEcY': [0.4, 0.2],
        'totalMileage': 43.5,
        'electricityConsumed': 7.7,
        'dynamicEc': 7.1,
        'avgEc': 17.7,
        'dynamicAvgEc': 16.3,
        'fastChargeNum': 2,
        'normalChargeNum': 1,
        'startDate': '2026年12月20日',
        'endDate': '2026年12月21日',
      }, 2);
      final series = d['series'] as List;
      expect(series.length, 2);
      expect(series.first['date'], '2026-12-20');
      expect(series.first['distanceKm'], 31.5);
      expect(series.first['energyKwh'], 5.6);
      expect(series.first['dynamicKwh'], 5.2);
      expect(series.first['staticKwh'], 0.4);
      expect(series.first['minutes'], 44);
      expect(series.first['consumption'], closeTo(17.8, 0.05));
      expect(d['staticEnergyKwh'], closeTo(0.6, 0.01));
      expect(d['fastChargeCount'], 2);
      expect(d['slowChargeCount'], 1);
      expect(d['avgConsumption'], 17.7);
    });

    test('状态坐标：毫秒级/千万分之一度等缩放与 GCJ-02 信任标记', () {
      final status = normalizeStatus({
        'chargeLevel': 68,
        'latitude': 311549000,
        'longitude': 1214562000,
        'marsCoordinates': true,
        'posCanBeTrusted': true,
      }, 'L6TDEMOCK00000001');
      expect(status['soc'], 68);
      expect(status['latitude'], closeTo(31.1549, 0.00001));
      expect(status['longitude'], closeTo(121.4562, 0.00001));
      expect(status['positionTrusted'], isTrue);
    });
  });
}

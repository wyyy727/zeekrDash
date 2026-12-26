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

      // 默认仍是关；车锁参数对齐官方 door=all。
      expect(ZeekrConfig(prodSecret: 'p' * 32).allowCommands, isFalse);
      expect(commandMap['lock']!.parameters, [
        {'key': 'door', 'value': 'all'},
      ]);
      expect(commandMap['unlock']!.serviceId, 'RDU');
    });

    test('车控请求 method/path/body/sessionId 与官方 APK 一致（MockClient 不触网）', () async {
      final requests = <http.BaseRequest>[];
      final bodies = <String>[];
      final mock = MockClient((req) async {
        requests.add(req);
        bodies.add(req.body);
        if (req.url.path == Endpoints.gw3ChargeControl) {
          return http.Response(
            jsonEncode({
              'code': 0,
              'data': {'sessionId': 'sess-charge'},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'code': 0,
            'data': {'sessionId': 'sess-123'},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final store = MemorySessionStore({
        'gw1_jwt': 'gw1-token',
        'gw3_token': 'gw3-token',
        'active_vin': 'L6TDEMOCK00000001',
        'device_id': 'dev-1',
      });
      final cfg = ZeekrConfig(
        prodSecret: '0123456789abcdef0123456789abcdef',
        vinKey: '0123456789abcdef',
        vinIv: 'abcdef0123456789',
        passwordPublicKey: 'x',
        allowCommands: true,
      );
      final client = await LiveZeekrClient.create(
        cfg,
        store: store,
        httpClient: mock,
      );

      final lock = await client.sendCommand('lock');
      expect(lock['success'], isTrue);
      expect(lock['commandId'], 'sess-123');
      expect(lock['sessionId'], 'sess-123');
      expect(requests.last.method, 'POST');
      expect(requests.last.url.path, Endpoints.gw3RemoteControl);
      expect(requests.last.url.query, isEmpty);
      expect(jsonDecode(bodies.last), {
        'serviceId': 'RDL',
        'command': 'start',
        'setting': {
          'serviceParameters': [
            {'key': 'door', 'value': 'all'},
          ],
        },
      });
      expect(requests.last.headers['Authorization'], 'Bearer gw3-token');
      expect(requests.last.headers['X-SIGNATURE'], isNotEmpty);
      expect(requests.last.headers['X-VIN'], isNot('L6TDEMOCK00000001'));

      final start = await client.sendCommand('chargeStart');
      expect(start['sessionId'], 'sess-charge');
      expect(requests.last.url.path, Endpoints.gw3ChargeControl);
      expect(jsonDecode(bodies.last), {
        'serviceId': 'RCS',
        'command': 'start',
        'setting': {
          'serviceParameters': [
            {'key': 'rcs.restart', 'value': '1'},
          ],
        },
      });

      final climate = await client.sendCommand('climateOn');
      expect(climate['success'], isTrue);
      expect(jsonDecode(bodies.last), {
        'serviceId': 'ZAF',
        'command': '',
        'setting': {
          'serviceParameters': [
            {'key': 'AC', 'value': true},
            {'key': 'AC.temp', 'value': '22.0'},
            {'key': 'AC.duration', 'value': 15},
          ],
        },
      });

      // 查询执行结果：GET ?sessionId=...，无 body；status 1/2/0 分别映射 done/failed/pending。
      for (final (code, expected) in [
        (1, 'done'),
        (2, 'failed'),
        (0, 'pending'),
      ]) {
        final queryMock = MockClient((req) async {
          expect(req.method, 'GET');
          expect(req.url.path, Endpoints.gw3QueryProcessResult);
          expect(req.url.queryParameters, {'sessionId': 'sess-123'});
          expect(req.headers['X-SIGNATURE'], isNotEmpty);
          final raw = req.body;
          expect(raw, isEmpty);
          return http.Response(
            jsonEncode({
              'code': 0,
              'data': {'status': code, 'description': 'desc-$code'},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });
        final qc = await LiveZeekrClient.create(
          cfg,
          store: store,
          httpClient: queryMock,
        );
        final r = await qc.getCommandResult('sess-123');
        expect(r['status'], expected);
        expect(r['message'], 'desc-$code');
      }
    });

    test('live 安全闸门：总开关关闭 / 非官方指令 / 参数篡改均 0 请求，失败不回退 GW2', () async {
      var requests = 0;
      final failMock = MockClient((req) async {
        requests++;
        return http.Response(
          jsonEncode({'code': 'E1001', 'success': false, 'msg': 'denied'}),
          200,
        );
      });
      final store = MemorySessionStore({
        'gw1_jwt': 'gw1-token',
        'gw3_token': 'gw3-token',
        'active_vin': 'L6TDEMOCK00000001',
      });
      Future<LiveZeekrClient> make(bool allow) => LiveZeekrClient.create(
        ZeekrConfig(
          prodSecret: '0123456789abcdef0123456789abcdef',
          vinKey: '0123456789abcdef',
          vinIv: 'abcdef0123456789',
          passwordPublicKey: 'x',
          allowCommands: allow,
        ),
        store: store,
        httpClient: failMock,
      );

      final disabled = await make(false);
      expect(
        (await disabled.sendCommand('lock'))['reason'],
        'commands_disabled',
      );
      expect(requests, 0);

      final enabled = await make(true);
      for (final cmd in ['tripPlan', 'refresh']) {
        final r = await enabled.sendCommand(cmd);
        expect(r['success'], isFalse);
        expect(r['reason'], 'unverified_command');
      }
      expect(requests, 0);

      final badParam = await enabled.sendCommand(
        'lock',
        params: {'key': 'door', 'value': 'trunk'},
      );
      expect(badParam['success'], isFalse);
      expect(badParam['reason'], 'invalid_params');
      expect(requests, 0);

      // 网关拒绝后直接失败返回，绝不向官方已移除的 GW2 telematics 重放 PUT。
      final rejected = await enabled.sendCommand('unlock');
      expect(rejected['success'], isFalse);
      expect(rejected['message'], contains('denied'));
      expect(requests, 1);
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

    test('空调开关以官方 ACState==1 为准，并提取 temperatureUpdateTime', () {
      final onStatus = normalizeStatus({
        'preClimateActive': false,
        'environmentStatus': {
          'ACState': 1,
          'temperatureUpdateTime': 1761000000000,
        },
      }, 'L6TDEMOCK00000001');
      expect(onStatus['climateOn'], isTrue);
      expect(onStatus['climateUpdateTime'], 1761000000000);

      final offStatus = normalizeStatus({
        'preClimateActive': true,
        'environmentStatus': {'ACState': 0},
      }, 'L6TDEMOCK00000001');
      expect(offStatus['climateOn'], isFalse);
      expect(offStatus.containsKey('climateUpdateTime'), isFalse);

      // 缺少 ACState 时兼容旧 fixture 回退 preClimateActive。
      final fallback = normalizeStatus({
        'preClimateActive': true,
      }, 'L6TDEMOCK00000001');
      expect(fallback['climateOn'], isTrue);
    });
  });

  group('getCapabilities 空调 ZAF/RCE 提示字段（MockTransport）', () {
    Future<(Map<String, dynamic>, List<http.BaseRequest>)> runCaps({
      required Object? tspFramework,
      bool hintsFail = false,
    }) async {
      final seen = <http.BaseRequest>[];
      final mock = MockClient((req) async {
        seen.add(req);
        Object body;
        if (hintsFail &&
            (req.url.path == Endpoints.gw3VehicleCapability ||
                req.url.path == Endpoints.gw3VehicleDetail)) {
          return http.Response(
            jsonEncode({'code': 'E1001', 'success': false, 'msg': 'denied'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == Endpoints.gw3VehicleListV3 ||
            req.url.path == Endpoints.gw3VehicleListV4) {
          body = {
            'code': 0,
            'data': {
              'list': [
                {
                  'vin': 'L6TDEMOCK00000001',
                  'modelCode': 'DC1E',
                  'appinnerCode': 'DC1E',
                  'tspFramework': tspFramework,
                },
              ],
            },
          };
        } else if (req.url.path == Endpoints.gw3Permissions) {
          body = {
            'code': 0,
            'data': ['lock', 'climate'],
          };
        } else if (req.url.path == Endpoints.gw3VehicleCapability) {
          body = {
            'code': 0,
            'data': {'acControlTypeSupported': '2'},
          };
        } else if (req.url.path == Endpoints.gw3VehicleDetail) {
          body = {
            'code': 0,
            'data': {'displayVersion': '5.3.0'},
          };
        } else {
          body = {'code': 0, 'data': {}};
        }
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final store = MemorySessionStore({
        'gw1_jwt': 'gw1-token',
        'gw3_token': 'gw3-token',
        'active_vin': 'L6TDEMOCK00000001',
        'device_id': 'dev-1',
      });
      final cfg = ZeekrConfig(
        prodSecret: '0123456789abcdef0123456789abcdef',
        vinKey: '0123456789abcdef',
        vinIv: 'abcdef0123456789',
        passwordPublicKey: 'x',
      );
      final client = await LiveZeekrClient.create(
        cfg,
        store: store,
        httpClient: mock,
      );
      final caps = await client.getCapabilities();
      return (caps, seen);
    }

    test('tspFramework==5 时 X-VEHICLE-MODEL 传 modelCode，透传 ZAF 提示', () async {
      final (caps, seen) = await runCaps(tspFramework: 5);
      final capReq = seen.firstWhere(
        (r) => r.url.path == Endpoints.gw3VehicleCapability,
      );
      expect(capReq.method, 'GET');
      expect(capReq.headers['X-VEHICLE-MODEL'], 'DC1E');
      expect(capReq.headers['X-SIGNATURE'], isNotEmpty);
      final detailReq = seen.firstWhere(
        (r) => r.url.path == Endpoints.gw3VehicleDetail,
      );
      expect(detailReq.method, 'GET');
      expect(detailReq.url.queryParameters['os'], '1');
      expect(caps['verified'], isTrue);
      expect(caps['acControlTypeSupported'], '2');
      expect(caps['displayVersion'], '5.3.0');
      expect(caps['appinnerCode'], 'DC1E');
      expect(caps['modelCode'], 'DC1E');
    });

    test('非 TSP5 时 X-VEHICLE-MODEL 为官方字面量 modelCode', () async {
      final (caps, seen) = await runCaps(tspFramework: 4);
      final capReq = seen.firstWhere(
        (r) => r.url.path == Endpoints.gw3VehicleCapability,
      );
      expect(capReq.headers['X-VEHICLE-MODEL'], 'modelCode');
      expect(caps['acControlTypeSupported'], '2');
    });

    test('提示接口失败不影响原有权限/能力返回', () async {
      final (caps, _) = await runCaps(tspFramework: 5, hintsFail: true);
      expect(caps['verified'], isTrue);
      expect(caps['capabilities'], isA<Map>());
      expect(caps['acControlTypeSupported'], isNull);
      expect(caps['displayVersion'], isNull);
    });
  });
}

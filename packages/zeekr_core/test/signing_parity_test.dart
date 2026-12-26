import 'package:test/test.dart';
import 'package:zeekr_core/zeekr_core.dart';

void main() {
  group('Python ↔ Dart 签名对拍（向量由 server/.venv 的 zeekr_signing.py 生成）', () {
    const headers = {
      'X-APP-ID': 'ZEEKRCNCH001M0001',
      'Content-Type': 'application/json; charset=utf-8',
      'X-API-SIGNATURE-NONCE': 'N1',
      'X-TIMESTAMP': '1700000000123',
      'X-API-SIGNATURE-VERSION': '2.0',
      'X-PROJECT-ID': 'ZEEKR',
      'Authorization': 'Bearer test',
      'Accept-Language': 'en-US',
      'X-VIN': 'ENCEXAMPLE',
      'X-DEVICE-ID': 'dev-1',
      'X-PLATFORM': 'APP',
      'User-Agent': 'ignored',
    };
    const query = {'b': 'x y', 'a': '2'};
    const body = '{"k":"v","n":1}';
    const canonical =
        'accept-language:en-US\nauthorization:Bearer test\n'
        'content-type:application/json; charset=utf-8\n'
        'x-api-signature-nonce:N1\nx-api-signature-version:2.0\n'
        'x-app-id:ZEEKRCNCH001M0001\nx-device-id:dev-1\nx-platform:APP\n'
        'x-project-id:ZEEKR\nx-timestamp:1700000000123\nx-vin:ENCEXAMPLE\n'
        'a=2&b=x y\nBP2dDmlTgSA789F+24i78A==\nPOST\n/sample/path';

    test('GW1 SHA1：排序后拼接', () {
      expect(
        signGw1('1700000000123', 12345678, ZeekrConfig.defaultCaSecret),
        '33c6e56b0328c3466a2e4588af53ee7833455408',
      );
    });

    test('GW3 canonical string 与签名逐字节一致', () {
      expect(
        buildGw3StringToSign(
          'POST',
          '/sample/path',
          headers,
          query: query,
          body: body,
        ),
        canonical,
      );
      expect(
        signGw3(
          'test-prod-secret',
          'POST',
          '/sample/path',
          headers,
          query: query,
          body: body,
        ),
        'IQG2UwVDXEh6SiiMX6M906w12gEx1XUqkJdZlN2b5D8=',
      );
    });

    test('GW2 HMAC-SHA1 hex（历史回退）', () {
      final h = signGw2(
        hmacAccessKey: 'test-hmac-key',
        hmacSecretKey: 'test-secret',
        method: 'GET',
        path: '/foo',
        query: const {'z': '1', 'a': '2'},
        body: '{"a":1}',
        timestampMs: 1700000000000,
        nonce: 'fixed-nonce',
      );
      expect(h['X-SIGNATURE'], '72d93c729a8f9b46f6ac5ad61dadc1b840a6a64b');
      expect(h['X-HMAC-ACCESS-KEY'], 'test-hmac-key');
    });

    test('AES-128-CBC VIN 加密与解密对拍', () {
      const encrypted = 'TOsLSxU8DbjuTLOwNUQR19eALmlG9Oqamy8ckTMLMAM=';
      expect(
        encryptVin(
          'L6TDEMOCK00000001',
          '0123456789abcdefEXTRA',
          'abcdef0123456789EXTRA',
        ),
        encrypted,
      );
      expect(
        decryptVin(encrypted, '0123456789abcdefEXTRA', 'abcdef0123456789EXTRA'),
        'L6TDEMOCK00000001',
      );
    });

    test('车控体结构：serviceParameters 嵌在 setting 内，command 可变且省略 null', () {
      expect(
        buildControlBody('RDL', [
          {'key': 'door', 'value': 'all'},
        ], command: 'start'),
        {
          'serviceId': 'RDL',
          'command': 'start',
          'setting': {
            'serviceParameters': [
              {'key': 'door', 'value': 'all'},
            ],
          },
        },
      );
      expect(
        buildControlBody('RCE', [
          {'key': 'rce.conditioner', 'value': '5'},
        ], command: 'stop')['setting'],
        isNot(contains('operationScheduling')),
      );
    });

    test('指令可信度分级：17 条对齐官方 APK，仅 tripPlan/refresh 禁止 live 下发', () {
      expect(commandMap.length, 19);
      expect(unverifiedCommands, {'tripPlan', 'refresh'});
      for (final key in commandMap.keys) {
        expect(isVerifiedCommand(key), isNot(unverifiedCommands.contains(key)));
        expect(isSupportedCommand(key), isTrue);
      }
      expect(isSupportedCommand('unknown'), isFalse);
    });

    test('默认指令表与官方 APK v5.1.3 参数逐项一致', () {
      Map<String, Object?> p(String k, Object? v) => {'key': k, 'value': v};
      final expected = <String, Map<String, Object?>>{
        'lock': {
          'serviceId': 'RDL',
          'command': 'start',
          'params': [p('door', 'all')],
          'path': Endpoints.gw3RemoteControl,
        },
        'unlock': {
          'serviceId': 'RDU',
          'command': 'start',
          'params': [p('door', 'all')],
          'path': Endpoints.gw3RemoteControl,
        },
        'climateOn': {
          'serviceId': 'ZAF',
          'command': '',
          'params': [p('AC', true), p('AC.temp', '22.0'), p('AC.duration', 15)],
          'path': Endpoints.gw3RemoteControl,
        },
        'climateOff': {
          'serviceId': 'ZAF',
          'command': '',
          'params': [p('AC', false)],
          'path': Endpoints.gw3RemoteControl,
        },
        'flash': {
          'serviceId': 'RHL',
          'command': '',
          'params': [p('rhl', 'light-flash')],
          'path': Endpoints.gw3RemoteControl,
        },
        'honk': {
          'serviceId': 'RHL',
          'command': '',
          'params': [p('rhl', 'horn')],
          'path': Endpoints.gw3RemoteControl,
        },
        'flashHonk': {
          'serviceId': 'RHL',
          'command': '',
          'params': [p('rhl', 'horn-light-flash')],
          'path': Endpoints.gw3RemoteControl,
        },
        'chargeStart': {
          'serviceId': 'RCS',
          'command': 'start',
          'params': [p('rcs.restart', '1')],
          'path': Endpoints.gw3ChargeControl,
        },
        'chargeStop': {
          'serviceId': 'RCS',
          'command': 'stop',
          'params': [p('rcs.terminate', '1')],
          'path': Endpoints.gw3ChargeControl,
        },
        'closeWindows': {
          'serviceId': 'RWS',
          'command': 'stop',
          'params': [p('target', 'window')],
          'path': Endpoints.gw3RemoteControl,
        },
        'defrost': {
          'serviceId': 'RCE',
          'command': 'start',
          'params': [p('rce.conditioner', '2')],
          'path': Endpoints.gw3RemoteControl,
        },
        'wheelHeat': {
          'serviceId': 'RCE',
          'command': 'start',
          'params': [
            p('rce.conditioner', '5'),
            p('rce.heat', 'steering_wheel'),
          ],
          'duration': 90,
          'path': Endpoints.gw3RemoteControl,
        },
        'seatHeat': {
          'serviceId': 'RCE',
          'command': 'start',
          'params': [
            p('rce.conditioner', '3'),
            p('rce.level', '3'),
            p('rce.heat', 'front-left'),
          ],
          'duration': 90,
          'path': Endpoints.gw3RemoteControl,
        },
        'ventSeat': {
          'serviceId': 'RCE',
          'command': 'start',
          'params': [
            p('rce.conditioner', '4'),
            p('rce.level', '3'),
            p('rce.ventilation', 'front-left'),
          ],
          'duration': 90,
          'path': Endpoints.gw3RemoteControl,
        },
        'sunshade': {
          'serviceId': 'RWS',
          'command': 'start',
          'params': [p('target', 'sunshade')],
          'path': Endpoints.gw3RemoteControl,
        },
        'sentinel': {
          'serviceId': 'RSM',
          'command': 'start',
          'params': [p('rsm', '6')],
          'path': Endpoints.gw3RemoteControl,
        },
        'carFinder': {
          'serviceId': 'RHL',
          'command': '',
          'params': [p('rhl', 'light-flash')],
          'path': Endpoints.gw3RemoteControl,
        },
      };
      for (final entry in expected.entries) {
        final req = buildCommandRequest(entry.key);
        final body = req.body;
        final setting = body['setting'] as Map<String, dynamic>;
        expect(req.endpoint, entry.value['path'], reason: entry.key);
        expect(body['serviceId'], entry.value['serviceId'], reason: entry.key);
        expect(body['command'], entry.value['command'], reason: entry.key);
        expect(
          setting['serviceParameters'],
          entry.value['params'],
          reason: entry.key,
        );
        if (entry.value.containsKey('duration')) {
          expect(setting['operationScheduling'], {
            'duration': entry.value['duration'],
          }, reason: entry.key);
        } else {
          expect(
            setting.containsKey('operationScheduling'),
            isFalse,
            reason: entry.key,
          );
        }
      }
    });

    test('可选白名单参数覆盖与非法参数拒绝', () {
      final zafOff = buildCommandRequest(
        'climateOff',
        params: {'temp': '26', 'duration': 30},
      );
      expect((zafOff.body['setting'] as Map)['serviceParameters'], [
        {'key': 'AC', 'value': false},
      ]);
      final rceOn = buildCommandRequest(
        'climateOn',
        params: {'mode': 'rce', 'temp': 24, 'duration': 10},
      );
      expect(rceOn.serviceId, 'RCE');
      expect(rceOn.body['command'], 'start');
      expect((rceOn.body['setting'] as Map)['operationScheduling'], {
        'duration': 60,
      });
      final seatOff = buildCommandRequest('seatHeat', params: {'level': 0});
      expect(seatOff.body['command'], 'stop');
      final wheelOff = buildCommandRequest('wheelHeat', params: {'on': false});
      expect(wheelOff.body['command'], 'stop');
      expect(
        (wheelOff.body['setting'] as Map).containsKey('operationScheduling'),
        isFalse,
      );

      for (final bad in [
        {'key': 'door', 'value': 'trunk'},
        {'serviceParameters': []},
        {'serviceId': 'RDL'},
        {'command': 'start'},
      ]) {
        expect(
          () => buildCommandRequest('lock', params: bad),
          throwsArgumentError,
        );
      }
      expect(
        () => buildCommandRequest('lock', params: {'door': 'trunk'}),
        throwsArgumentError,
      );
    });
  });

  group('官方 isSupportedZAF 与 OS 版本解析', () {
    test('acControlTypeSupported 必须为 2', () {
      expect(
        isSupportedZafMode(
          acControlTypeSupported: null,
          appinnerCode: 'DC1E',
          displayVersion: '5.3.0',
        ),
        isFalse,
      );
      expect(
        isSupportedZafMode(
          acControlTypeSupported: '1',
          appinnerCode: 'DC1E',
          displayVersion: '5.3.0',
        ),
        isFalse,
      );
    });

    test('DC1E / EF1E / BX1E 需 OS >= 5.3，未知 OS 回退 RCE', () {
      for (final code in ['DC1E', 'EF1E', 'BX1E']) {
        expect(
          isSupportedZafMode(
            acControlTypeSupported: '2',
            appinnerCode: code,
            displayVersion: '5.3.0',
          ),
          isTrue,
          reason: '$code 5.3',
        );
        expect(
          isSupportedZafMode(
            acControlTypeSupported: '2',
            appinnerCode: code,
            displayVersion: '5.2.9',
          ),
          isFalse,
          reason: '$code 5.2',
        );
        expect(
          isSupportedZafMode(
            acControlTypeSupported: '2',
            appinnerCode: code,
            displayVersion: null,
          ),
          isFalse,
          reason: '$code unknown OS',
        );
      }
    });

    test('DC1E-A2 / DC1EFR / CS1E 需 OS >= 6.2，兼容连字符与 modelCode', () {
      for (final code in ['DC1E-A2', 'DC1EFR', 'CS1E']) {
        expect(
          isSupportedZafMode(
            acControlTypeSupported: '2',
            modelCode: code,
            displayVersion: '6.2.0',
          ),
          isTrue,
          reason: '$code 6.2',
        );
        expect(
          isSupportedZafMode(
            acControlTypeSupported: '2',
            appinnerCode: code,
            displayVersion: '5.3.0',
          ),
          isFalse,
          reason: '$code 5.3',
        );
      }
    });

    test('无 OS 门槛车系在能力为 2 时直接支持，未知车系回退 RCE', () {
      for (final code in ['CX1E', 'EX1H', 'CC1E', 'CM2E', 'DX1H', 'BX1E-A2']) {
        expect(
          isSupportedZafMode(acControlTypeSupported: '2', appinnerCode: code),
          isTrue,
          reason: code,
        );
      }
      expect(
        isSupportedZafMode(
          acControlTypeSupported: '2',
          appinnerCode: 'UNKNOWN',
          displayVersion: '9.0.0',
        ),
        isFalse,
      );
    });

    test('parseDisplayOsVersion 与官方 getOS 一致', () {
      expect(parseDisplayOsVersion('5.3.2'), 5.3);
      expect(parseDisplayOsVersion('6.2.0'), 6.2);
      expect(parseDisplayOsVersion('6'), 6.0);
      expect(parseDisplayOsVersion(null), 0.0);
      expect(parseDisplayOsVersion(''), 0.0);
      expect(parseDisplayOsVersion('unknown'), 0.0);
    });
  });
}

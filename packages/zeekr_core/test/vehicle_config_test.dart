import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:zeekr_core/zeekr_core.dart';

void main() {
  group('getVehicleConfigByVin（MockTransport，不触网、不打真车）', () {
    ZeekrConfig cfg({bool allowCommands = false}) => ZeekrConfig(
      prodSecret: 'p' * 32,
      vinKey: '0123456789abcdef',
      vinIv: 'abcdef0123456789',
      passwordPublicKey: 'x',
      allowCommands: allowCommands,
    );

    Future<LiveZeekrClient> clientWithSession(
      ZeekrConfig cfg,
      SessionStore store,
      MockClient httpClient,
    ) {
      return LiveZeekrClient.create(cfg, store: store, httpClient: httpClient);
    }

    test(
      '显式 vins：POST 到 GW1 getConfigByVin 并携带本地 gw1_jwt，解析 data 列表',
      () async {
        final store = MemorySessionStore();
        await store.write(<String, dynamic>{
          'gw1_jwt': 'local-jwt-token',
          'device_id': 'test-device-001',
        });
        final captured = <http.BaseRequest>[];
        Object? capturedBody;
        final mock = MockClient((req) async {
          captured.add(req);
          capturedBody = jsonDecode(utf8.decode(req.bodyBytes));
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(<String, dynamic>{
              'code': '000000',
              'msg': '成功',
              'data': <Map<String, dynamic>>[
                <String, dynamic>{
                  'carVin': 'VIN_A',
                  'productList': <String>['Z001PC064', 'Z001PC068'],
                  'configPropertyList': <Map<String, dynamic>>[
                    <String, dynamic>{'itemName': '外观'},
                  ],
                },
              ],
            }),
          ),
          200,
        );
        });

        final client = await clientWithSession(cfg(), store, mock);
        final result = await client.getVehicleConfigByVin(
          vins: <String>['VIN_A'],
        );

        expect(client.cfg.allowCommands, isFalse);
        expect(captured, hasLength(1));
        expect(captured.single.method, 'POST');
        expect(
          captured.single.url.toString(),
          'https://api-gw-toc.zeekrlife.com/zeekrlife-mp-order/v1/order/getConfigByVin',
        );
        expect(captured.single.headers['Authorization'], 'local-jwt-token');
        expect(captured.single.headers['device_id'], 'test-device-001');
        expect(capturedBody, <String, dynamic>{
          'carVinList': <String>['VIN_A'],
        });
        expect(result, hasLength(1));
        expect(result.single['productList'], <String>[
          'Z001PC064',
          'Z001PC068',
        ]);
        expect(
          (result.single['configPropertyList'] as List).first,
          <String, dynamic>{'itemName': '外观'},
        );
        await client.close();
      },
    );

    test('不传 vins 时默认用 session 中 active_vin 且不额外拉车辆列表', () async {
      final store = MemorySessionStore();
      await store.write(<String, dynamic>{
        'gw1_jwt': 'jwt',
        'active_vin': 'ACTIVE_VIN_1',
      });
      final paths = <String>[];
      final mock = MockClient((req) async {
        paths.add(req.url.path);
        final body = jsonDecode(utf8.decode(req.bodyBytes)) as Map;
        expect(body['carVinList'], <String>['ACTIVE_VIN_1']);
        return http.Response(
          jsonEncode(<String, dynamic>{'code': 0, 'data': <dynamic>[]}),
          200,
        );
      });
      final client = await clientWithSession(cfg(), store, mock);
      final result = await client.getVehicleConfigByVin();
      expect(result, isEmpty);
      expect(paths, <String>[Endpoints.gw1GetConfigByVin]);
      await client.close();
    });

    test('未登录时直接抛 no_session 且不发任何网络请求', () async {
      final store = MemorySessionStore();
      var requests = 0;
      final mock = MockClient((req) async {
        requests++;
        return http.Response('{}', 200);
      });
      final client = await clientWithSession(cfg(), store, mock);
      expect(
        () => client.getVehicleConfigByVin(vins: <String>['VIN_A']),
        throwsA(
          isA<ZeekrAPIError>().having((e) => e.code, 'code', 'no_session'),
        ),
      );
      expect(requests, 0);
      await client.close();
    });

    test('GW1 业务错误码抛 ZeekrAPIError 并透传 code', () async {
      final store = MemorySessionStore();
      await store.write(<String, dynamic>{'gw1_jwt': 'jwt'});
      final mock = MockClient((req) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'code': '079025',
            'msg': 'Decrypt failed',
          }),
          200,
        );
      });
      final client = await clientWithSession(cfg(), store, mock);
      expect(
        () => client.getVehicleConfigByVin(vins: <String>['VIN_A']),
        throwsA(isA<ZeekrAPIError>().having((e) => e.code, 'code', '079025')),
      );
      await client.close();
    });

    test('MockZeekrClient 提供演示配置且兼容 vins 参数', () async {
      final mockClient = MockZeekrClient();
      final r = await mockClient.getVehicleConfigByVin(
        vins: <String>['A', 'B'],
      );
      expect(r, hasLength(2));
      expect(r.first['carVin'], 'A');
      expect(r.first['productList'], contains('Z001PC068'));
      await mockClient.close();
    });
  });
}

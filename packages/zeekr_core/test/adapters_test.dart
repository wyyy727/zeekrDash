import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:zeekr_core/zeekr_core.dart';

void main() {
  group('Vision OCR 隐私与解析', () {
    test('识别各种时长写法', () {
      expect(receiptDurationToMinutes('用时37分钟'), 37);
      expect(receiptDurationToMinutes('00:18:25'), closeTo(18.4, 0.01));
      expect(receiptDurationToMinutes('1小时30分'), 90);
      expect(receiptDurationToMinutes('18分25秒'), closeTo(18.4, 0.01));
      expect(receiptDurationToMinutes('18:25'), 18.4);
      expect(receiptDurationToMinutes('1:30'), 90);
      expect(receiptDurationToMinutes('2026-12-22 18:25'), isNull);
      expect(receiptDurationToMinutes('99:99:99'), isNull);
    });

    test('白名单裁字段 + 去 VIN/手机号/长数字/门牌，只留订单尾号 4 位', () {
      final cleaned = scrubReceiptRow({
        'amount': '¥28.85',
        'energyKwh': '充电62.370度',
        'durationMin': '充电时长 00:18:25',
        'stationName': '极氪超充站 5号 3层',
        'orderNoTail4': '订单号 1234567890124',
        'evidenceText': 'VIN L6TDEMOCK00000001 手机 13800001234 合计 ¥28.85',
        'startAt': '2026-12-22 21:00',
        'endAt': '2026-12-22 21:18',
        'payStatus': '已支付',
        'starter': '微信',
        'stopReason': '充满',
        'confidence': '0.92',
        'currency': 'USD',
        'secretVIN': 'LEAK',
        'accountBalance': '100.00',
      });
      expect(cleaned.keys.toSet(), allowedReceiptKeys.toSet());
      expect(cleaned['amount'], 28.85);
      expect(cleaned['energyKwh'], 62.37);
      expect(cleaned['durationMin'], closeTo(18.4, 0.01));
      expect(cleaned['stationName'], '极氪超充站');
      expect(cleaned['orderNoTail4'], '0124');
      expect(cleaned['currency'], 'CNY');
      expect(cleaned['evidenceText'], isNot(contains('L6TDEMOCK00000001')));
      expect(cleaned['evidenceText'], isNot(contains('13800001234')));
      expect(cleaned['secretVIN'], isNull);
      expect(cleaned['accountBalance'], isNull);
    });

    test('模型回复带 json 围栏或解释也能解析；非 JSON 抛 VisionFailed', () {
      expect(
        parseReceiptPayload(
          '```json\n{"type":"receipt","rows":[]}\n```',
        )['type'],
        'receipt',
      );
      expect(
        parseReceiptPayload(
          '好的：{"type":"list_row","rows":[{"amount":1}]}',
        )['rows'],
        isNotEmpty,
      );
      expect(
        () => parseReceiptPayload('not json'),
        throwsA(isA<VisionFailed>()),
      );
    });

    test('未配置时抛 VisionUnavailable', () async {
      final ocr = VisionOcrClient(apiUrl: '', apiKey: '', model: '');
      expect(ocr.available, isFalse);
      expect(
        () => ocr.extractReceipts(Uint8List.fromList([1, 2])),
        throwsA(isA<VisionUnavailable>()),
      );
    });

    test('成功调用：不落盘、回传清洗、重试后成功', () async {
      var calls = 0;
      final mock = MockClient((req) async {
        calls++;
        expect(req.headers['Authorization'], 'Bearer test-key');
        if (calls == 1) return http.Response('busy', 429);
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      'type': 'receipt',
                      'rows': [
                        {
                          'amount': '¥28.85',
                          'energyKwh': '62.37度',
                          'evidenceText': '13800001234 合计 ¥28.85',
                        },
                        {'amount': null, 'energyKwh': 1},
                      ],
                    }),
                  },
                },
              ],
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final ocr = VisionOcrClient(
        apiUrl: 'https://vision.example/chat/completions',
        apiKey: 'test-key',
        model: 'test-model',
        httpClient: mock,
        sleep: (_) async {},
      );
      final result = await ocr.extractReceipts(
        Uint8List.fromList(List.filled(16, 7)),
      );
      expect(calls, 2);
      expect(result['type'], 'receipt');
      expect((result['rows'] as List).length, 1);
      expect(result['rows'][0]['amount'], 28.85);
      expect(result['rows'][0]['evidenceText'], '合计 ¥28.85');
      expect((result['imageSha8'] as String).length, 8);
      expect(result.containsKey('raw'), isFalse);
    });
  });

  group('TencentMapClient', () {
    test('无 key 整体不可用且不发请求', () async {
      var calls = 0;
      final mock = MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      });
      final map = TencentMapClient('', httpClient: mock);
      expect(map.available, isFalse);
      expect(await map.reverseGeocode(31.2, 121.4), isNull);
      expect(await map.weather(31.2, 121.4), isNull);
      expect(await map.staticMap(31.2, 121.4), isNull);
      expect(calls, 0);
    });

    test('逆地理编码/天气/静态图并命中缓存', () async {
      var geocoder = 0;
      var weatherCalls = 0;
      var images = 0;
      final mock = MockClient((req) async {
        if (req.url.path.contains('geocoder')) {
          geocoder++;
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'status': 0,
                'result': {
                  'address': '上海市浦东新区示例路88号',
                  'formatted_addresses': {'recommend': '示例园区'},
                  'address_component': {
                    'province': '上海市',
                    'city': '上海市',
                    'district': '浦东新区',
                    'street': '示例路',
                  },
                },
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (req.url.path.contains('weather')) {
          weatherCalls++;
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'status': 0,
                'result': {
                  'realtime': [
                    {
                      'infos': {
                        'temperature': '22',
                        'weather': '多云',
                        'humidity': '55',
                        'wind_direction': '东',
                        'wind_power': '2级',
                      },
                      'city': '上海',
                      'district': '浦东',
                      'update_time': '2026-12-22 21:00',
                    },
                  ],
                },
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        images++;
        expect(req.url.queryParameters['markers'], contains('color:red'));
        expect(req.url.queryParameters['size'], '640*280');
        expect(req.url.queryParameters['key'], 'demo-key');
        return http.Response.bytes(
          [137, 80, 78, 71],
          200,
          headers: {'content-type': 'image/png'},
        );
      });
      final map = TencentMapClient('demo-key', httpClient: mock);
      final geo = await map.reverseGeocode(31.2304, 121.4737);
      expect(geo!['address'], '上海市浦东新区示例路88号');
      expect(geo['district'], '浦东新区');
      await map.reverseGeocode(31.2304, 121.4737);
      expect(geocoder, 1, reason: '同坐标应命中 10 分钟缓存');

      final w = await map.weather(31.2304, 121.4737);
      expect(w!['temperature'], '22');
      expect(w['weather'], '多云');
      await map.weather(31.2304, 121.4737);
      expect(weatherCalls, 1);

      final img = await map.staticMap(31.2304, 121.4737);
      expect(img, isNotNull);
      expect(img!.$2, 'image/png');
      expect(img.$1, [137, 80, 78, 71]);
      await map.staticMap(31.2304, 121.4737);
      expect(images, 1);
      map.close();
    });

    test('上游非图片/错误码均降级为 null', () async {
      final mock = MockClient(
        (req) async => http.Response(
          '{"status":111,"message":"key invalid"}',
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      final map = TencentMapClient('bad', httpClient: mock);
      expect(await map.reverseGeocode(31.2, 121.4), isNull);
      expect(await map.weather(31.2, 121.4), isNull);
      expect(await map.staticMap(31.2, 121.4), isNull);
    });
  });

  group('HaohanClient', () {
    test('只发 channelId 头与 stationId（不泄露坐标/极氪 token）', () async {
      String? body;
      final mock = MockClient((req) async {
        expect(req.headers['channelId'], '1');
        expect(req.headers.containsKey('authorization'), isFalse);
        expect(
          req.url.toString(),
          'https://example-hao.test/haohan-charge/find/station/detail',
        );
        body = req.body;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'code': '0000',
              'data': {
                'stationName': '示例充电站',
                'address': '演示路 1 号',
                'peaseScore': '4.8',
                'stationTagList': [
                  {'tagDesc': '自营'},
                  {'tagDesc': ''},
                ],
                'totalPrice': 1.9,
                'feeElectric': '1.10',
                'feeService': '0.80',
                'electricFeeTime': '00:00-23:59',
                'electricFeeList': [
                  {
                    'timeFrame': '00:00-23:59',
                    'feeElectric': '1.10',
                    'feeService': '0.80',
                    'totalPrice': '1.90',
                  },
                ],
                'parkingFee': '充电期间免费',
                'parkFreeFlag': true,
                'holdFeeFlag': false,
                'chargeFeeDesc': '按度计费',
              },
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final hao = HaohanClient(
        host: 'https://example-hao.test',
        httpClient: mock,
      );
      final detail = await hao.getStationDetail('demo-station');
      expect(jsonDecode(body!), {'stationId': 'demo-station'});
      final price = mapHaohanPrice(detail!);
      expect(price['totalPrice'], 1.9);
      expect(price['feeElectric'], 1.1);
      expect(price['parkFree'], isTrue);
      expect(price['holdFee'], isFalse);
      expect((price['periods'] as List).single, {
        'timeFrame': '00:00-23:59',
        'electric': 1.1,
        'service': 0.8,
        'total': 1.9,
      });
      final info = mapHaohanStationInfo(detail);
      expect(info['name'], '示例充电站');
      expect(info['address'], '演示路 1 号');
      expect(info['score'], 4.8);
      expect(info['tags'], ['自营']);
      hao.close();
    });

    test('错误码/异常返回 null', () async {
      final hao = HaohanClient(
        httpClient: MockClient(
          (req) async => http.Response(
            jsonEncode({'code': '52003', 'msg': '渠道信息缺失'}),
            200,
          ),
        ),
      );
      expect(await hao.getStationDetail('x'), isNull);
      expect(await hao.getStationDynamic('x'), isNull);
      final broken = HaohanClient(
        httpClient: MockClient((_) async => throw Exception('network')),
      );
      expect(await broken.getStationDetail('x'), isNull);
    });
  });
}

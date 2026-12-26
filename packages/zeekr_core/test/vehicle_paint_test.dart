import 'package:test/test.dart';
import 'package:zeekr_core/app_state.dart';

void main() {
  group('00126 车漆目录', () {
    test('包含官方 waiguanList 的 9 个外观码，默认 LV 与 GLB 原色一致', () {
      expect(kVehicle00126Paints.length, 9);
      expect(kVehicle00126PaintCodes, hasLength(9));
      expect(kVehicle00126Paints.keys, contains(kVehicle00126DefaultPaintCode));
      final VehiclePaintSpec def = resolveVehicle00126Paint(null);
      expect(def.code, 'Z001PC025');
      expect(def.baseColorLinear, <double>[0.4561024, 0.5348837, 0.4891489]);
      expect(def.baseColorLinear, hasLength(3));
    });

    test('未知编码回退默认色，已知编码精确命中暗夜紫', () {
      expect(resolveVehicle00126Paint('Z001PC064').displayName, '暗夜紫');
      expect(resolveVehicle00126Paint('  Z001PC064  ').code, 'Z001PC064');
      expect(
        resolveVehicle00126Paint('UNKNOWN').code,
        kVehicle00126DefaultPaintCode,
      );
      expect(
        resolveVehicle00126Paint(null).code,
        kVehicle00126DefaultPaintCode,
      );
    });
  });

  group('extractVehicle00126PaintCode', () {
    test('productList 是扁平字符串列表时只取 9 色交集（真车实测结构）', () {
      final String? code = extractVehicle00126PaintCode(<String, dynamic>{
        'productList': <String>[
          'Z001PC023',
          'Z001PC005',
          'Z001PC063',
          'Z001PC064',
          'Z001S001',
          'Z001PC068',
        ],
        'configPropertyList': <Map<String, dynamic>>[],
      });
      expect(code, 'Z001PC064');
    });

    test('productList 无交集时按外观 subSkuCode / subSkuName 兜底，不误取车身同色', () {
      final Map<String, dynamic> cfg = <String, dynamic>{
        'productList': <String>['Z001PC023', 'Z001PC068'],
        'configPropertyList': <Map<String, dynamic>>[
          <String, dynamic>{
            'itemName': '内饰',
            'subSkuConfigAttrRespList': <Map<String, dynamic>>[
              <String, dynamic>{'subSkuName': '暗夜紫'},
            ],
          },
          <String, dynamic>{
            'itemName': '外观',
            'subSkuConfigAttrRespList': <Map<String, dynamic>>[
              <String, dynamic>{'subSkuName': '车身同色'},
              <String, dynamic>{'subSkuName': '标准后视镜壳体'},
              <String, dynamic>{
                'subSkuCode': '001058003004',
                'subSkuName': '暗夜紫',
              },
            ],
          },
        ],
      };
      expect(extractVehicle00126PaintCode(cfg), 'Z001PC064');

      cfg['configPropertyList'] = <Map<String, dynamic>>[
        <String, dynamic>{
          'itemName': '外观',
          'subSkuConfigAttrRespList': <Map<String, dynamic>>[
            <String, dynamic>{'subSkuName': '极昼白'},
            <String, dynamic>{'subSkuName': '猎装运动鸭尾'},
          ],
        },
      ];
      expect(extractVehicle00126PaintCode(cfg), 'Z001C001');
    });

    test('productList 优先于中文名兜底，完全无匹配返回 null', () {
      final Map<String, dynamic> cfg = <String, dynamic>{
        'productList': <String>['Z001PC088'],
        'configPropertyList': <Map<String, dynamic>>[
          <String, dynamic>{
            'itemName': '外观',
            'subSkuConfigAttrRespList': <Map<String, dynamic>>[
              <String, dynamic>{'subSkuName': '暗夜紫'},
            ],
          },
        ],
      };
      expect(extractVehicle00126PaintCode(cfg), 'Z001PC088');
      expect(
        extractVehicle00126PaintCode(<String, dynamic>{
          'productList': <String>[],
        }),
        isNull,
      );
      expect(extractVehicle00126PaintCode(const <String, dynamic>{}), isNull);
    });
  });
}

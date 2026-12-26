import 'package:test/test.dart';
import 'package:zeekr_core/app_state.dart';

void main() {
  group('00126 轮毂目录', () {
    test('收录官方 hubList 全部 8 款编码，默认 Z001PC068', () {
      expect(kVehicle00126Hubs.length, 8);
      expect(kVehicle00126HubCodes, hasLength(8));
      expect(kVehicle00126DefaultHubCode, 'Z001PC068');
      expect(resolveVehicle00126Hub(null).code, 'Z001PC068');
      expect(resolveVehicle00126Hub('BAD').code, 'Z001PC068');
    });

    test('每款只引用 6 个已知四轮造型预制体与 5 组刹车节点子集', () {
      final Set<String> prefabs = kVehicle00126TirePrefabs.toSet();
      final Set<String> brakes = kVehicle00126BrakeNodeNames.toSet();
      expect(prefabs, hasLength(6));
      expect(brakes, hasLength(5));
      for (final VehicleHubSpec spec in kVehicle00126Hubs.values) {
        expect(prefabs, contains(spec.tirePrefab), reason: spec.code);
        expect(
          spec.visibleBrakeNodes.toSet().every((n) => brakes.contains(n)),
          isTrue,
        );
      }
    });

    test('MatChange 材质规则与官方 hubList value[2]/value[3] 对齐', () {
      expect(
        kVehicle00126Hubs['Z001PC068']!.discMaterial002,
        'shachepan_dipei',
      );
      expect(kVehicle00126Hubs['Z001PC068']!.tirePrefab, '00126_Tire_21_new');
      expect(
        kVehicle00126Hubs['Z001PC069']!.discMaterial002,
        'shachepan_gaopei',
      );
      expect(kVehicle00126Hubs['Z001PC069']!.plasticRedMaterial, 'hub_red');
      expect(
        kVehicle00126Hubs['Z001PC087']!.discMaterial002,
        'shachepan_gaopei',
      );
      expect(kVehicle00126Hubs['Z001PC087']!.plasticRedMaterial, 'hub_red3');
      expect(kVehicle00126Hubs['Z001PC039']!.visibleBrakeNodes, <String>[
        'hub_shachepan_dipei',
      ]);
    });
  });

  group('extractVehicle00126HubCode', () {
    test('productList 与 8 款轮毂码求交集，唯一命中 Z001PC068', () {
      final String? code = extractVehicle00126HubCode(<String, dynamic>{
        'productList': <String>[
          'Z001PC023',
          'Z001PC064',
          'Z001PC068',
          'Z001S001',
        ],
      });
      expect(code, 'Z001PC068');
    });

    test('productList 无交集时按「车轮」subSkuCode / subSkuName 兜底', () {
      final Map<String, dynamic> cfg = <String, dynamic>{
        'productList': <String>['Z001PC064'],
        'configPropertyList': <Map<String, dynamic>>[
          <String, dynamic>{
            'itemName': '车轮',
            'subSkuConfigAttrRespList': <Map<String, dynamic>>[
              <String, dynamic>{
                'subSkuCode': '001060002004',
                'subSkuName': '21英寸星环运动轮毂带Brembo四活塞卡钳',
              },
            ],
          },
        ],
      };
      expect(extractVehicle00126HubCode(cfg), 'Z001PC068');
      cfg['configPropertyList'] = <Map<String, dynamic>>[
        <String, dynamic>{
          'itemName': '车轮',
          'subSkuConfigAttrRespList': <Map<String, dynamic>>[
            <String, dynamic>{'subSkuName': '暗夜紫'},
          ],
        },
      ];
      expect(extractVehicle00126HubCode(cfg), isNull);
    });
  });
}

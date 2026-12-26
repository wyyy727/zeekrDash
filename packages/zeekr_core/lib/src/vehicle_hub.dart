/// 2026 款极氪 001（DC1E-A3 / bunId=00126）官方轮毂目录与配置提取。
///
/// 与官方 Laya 动作表 `load001`（`target1Actions = LoadSelect,HideAndShow,MatChange,MatChange`）
/// 一一对应：
/// - `tirePrefab`：要显示的轮毂造型四轮预制体（GLB 中节点名为 `HubGroup_<tirePrefab>`）；
/// - `visibleBrakeNodes`：隐藏全部 5 组刹车盘/卡钳后，需要单独置为可见的对象名列表；
/// - `discMaterial002` / `plasticRedMaterial`：`MatChange` 覆盖后的目标材质名
///   （每次切换都显式重设，保证从其它款式切回时幂等还原）。
library;

class VehicleHubSpec {
  const VehicleHubSpec({
    required this.code,
    required this.displayName,
    required this.tirePrefab,
    required this.visibleBrakeNodes,
    this.discMaterial002 = 'shachepan_dipei',
    this.plasticRedMaterial = 'hub_red3',
    this.aliases = const <String>[],
    this.skuCodes = const <String>[],
  });

  /// 轮毂 SKU 编码（`productList` 内元素，如 `Z001PC068`）。
  final String code;

  final String displayName;

  /// 官方四轮轮毂造型预制体名（如 `00126_Tire_21_new`）。
  final String tirePrefab;

  /// 需设为可见的刹车盘/卡钳节点名（其余 5 组内的节点一律隐藏）。
  final List<String> visibleBrakeNodes;

  /// `hub_shachepan_gaopei002` 节点应使用的材质名。
  final String discMaterial002;

  /// `hub_shachepan_gaopei_plastic_red` 节点应使用的材质名。
  final String plasticRedMaterial;

  final List<String> aliases;
  final List<String> skuCodes;
}

/// 官方 `hubList.Default`（21英寸星环运动轮毂带 Brembo 四活塞卡钳）。
const String kVehicle00126DefaultHubCode = 'Z001PC068';

/// 模型 GLB 中 5 组刹车盘/卡钳节点名全集（与官方 `HideAndShow.hideObjs` 一致）。
const List<String> kVehicle00126BrakeNodeNames = <String>[
  'hub_shachepan_dipei',
  'hub_shachepan_gaopei001',
  'hub_shachepan_gaopei002',
  'hub_shachepan_gaopei_plastic_red',
  'hub_shachepan_gaopei_plastic',
];

/// 模型 GLB 中 6 个轮毂造型组节点前缀与轮毂预制体全集。
const String kVehicle00126HubGroupPrefix = 'HubGroup_';
const List<String> kVehicle00126TirePrefabs = <String>[
  '00126_Tire_19_A2',
  '00126_Tire_21_A2',
  '00126_Tire_21_new',
  '00126_Tire_22_new',
  '00126_Tire_FR',
  '00126_Tire_huanying',
];

/// 材质承载节点名（仅用于在 GLB 中携带 `shachepan_gaopei` 材质引用，运行时隐藏）。
const String kVehicle00126HubMatCarrierName = 'HubMatCarrier_shachepan_gaopei';

const Map<String, VehicleHubSpec> kVehicle00126Hubs = <String, VehicleHubSpec>{
  'Z001PC039': VehicleHubSpec(
    code: 'Z001PC039',
    displayName: '19英寸轮毂',
    tirePrefab: '00126_Tire_19_A2',
    visibleBrakeNodes: <String>['hub_shachepan_dipei'],
  ),
  'Z001PC067': VehicleHubSpec(
    code: 'Z001PC067',
    displayName: '21英寸星环轮毂',
    tirePrefab: '00126_Tire_21_new',
    visibleBrakeNodes: <String>['hub_shachepan_dipei'],
  ),
  'Z001PC040': VehicleHubSpec(
    code: 'Z001PC040',
    displayName: '21英寸轮毂·运动',
    tirePrefab: '00126_Tire_21_A2',
    visibleBrakeNodes: <String>['hub_shachepan_dipei'],
  ),
  'Z001PC068': VehicleHubSpec(
    code: 'Z001PC068',
    displayName: '21英寸星环运动轮毂',
    tirePrefab: '00126_Tire_21_new',
    visibleBrakeNodes: <String>[
      'hub_shachepan_gaopei001',
      'hub_shachepan_gaopei002',
      'hub_shachepan_gaopei_plastic',
    ],
    aliases: <String>['21英寸星环运动轮毂', '21英寸星环运动轮毂带Brembo四活塞卡钳'],
    skuCodes: <String>['001060002004'],
  ),
  'Z031H005': VehicleHubSpec(
    code: 'Z031H005',
    displayName: '特别版轮毂',
    tirePrefab: '00126_Tire_huanying',
    visibleBrakeNodes: <String>[
      'hub_shachepan_gaopei001',
      'hub_shachepan_gaopei002',
      'hub_shachepan_gaopei_plastic',
    ],
  ),
  'Z001PC087': VehicleHubSpec(
    code: 'Z001PC087',
    displayName: 'FR 运动轮毂',
    tirePrefab: '00126_Tire_FR',
    visibleBrakeNodes: <String>[
      'hub_shachepan_gaopei_plastic_red',
      'hub_shachepan_gaopei002',
      'hub_shachepan_gaopei_plastic',
    ],
    discMaterial002: 'shachepan_gaopei',
  ),
  'Z001PC069': VehicleHubSpec(
    code: 'Z001PC069',
    displayName: '22英寸星环轮毂',
    tirePrefab: '00126_Tire_22_new',
    visibleBrakeNodes: <String>[
      'hub_shachepan_gaopei_plastic_red',
      'hub_shachepan_gaopei002',
      'hub_shachepan_gaopei_plastic',
    ],
    discMaterial002: 'shachepan_gaopei',
    plasticRedMaterial: 'hub_red',
  ),
  'Z001PC032': VehicleHubSpec(
    code: 'Z001PC032',
    displayName: '21英寸轮毂·高配',
    tirePrefab: '00126_Tire_21_A2',
    visibleBrakeNodes: <String>[
      'hub_shachepan_gaopei001',
      'hub_shachepan_gaopei002',
      'hub_shachepan_gaopei_plastic',
    ],
  ),
};

final Set<String> kVehicle00126HubCodes = Set<String>.unmodifiable(
  kVehicle00126Hubs.keys,
);

bool isVehicle00126HubCode(Object? code) =>
    code is String && kVehicle00126HubCodes.contains(code.trim());

VehicleHubSpec resolveVehicle00126Hub(String? code) =>
    kVehicle00126Hubs[code?.trim()] ??
    kVehicle00126Hubs[kVehicle00126DefaultHubCode]!;

/// 从 `getConfigByVin` 的单条车辆配置里提取轮毂编码（8 款 `hubList` SKU 之一）。
String? extractVehicle00126HubCode(Map<String, dynamic> config) {
  final String? direct = config['hubCode'] as String?;
  if (isVehicle00126HubCode(direct)) return direct!.trim();

  final Object? products = config['productList'];
  if (products is Iterable) {
    final Set<String> hits = <String>{};
    for (final Object? item in products) {
      if (item is String && kVehicle00126HubCodes.contains(item.trim())) {
        hits.add(item.trim());
      }
    }
    if (hits.length == 1) return hits.first;
    if (hits.length > 1) {
      for (final String code in kVehicle00126Hubs.keys) {
        if (hits.contains(code)) return code;
      }
    }
  }

  final Object? props = config['configPropertyList'];
  if (props is Iterable) {
    for (final Object? rawProp in props) {
      if (rawProp is! Map) continue;
      final String itemName = '${rawProp['itemName'] ?? ''}';
      if (!itemName.contains('车轮') &&
          !itemName.contains('轮毂') &&
          !itemName.contains('轮圈')) {
        continue;
      }
      final Object? subs = rawProp['subSkuConfigAttrRespList'];
      if (subs is! Iterable) continue;
      for (final Object? rawSub in subs) {
        if (rawSub is! Map) continue;
        final String? skuCode = rawSub['subSkuCode']?.toString().trim();
        final String subName = '${rawSub['subSkuName'] ?? ''}'.trim();
        for (final VehicleHubSpec spec in kVehicle00126Hubs.values) {
          if (skuCode != null &&
              skuCode.isNotEmpty &&
              spec.skuCodes.contains(skuCode)) {
            return spec.code;
          }
          if (subName.isNotEmpty &&
              spec.aliases.any((String a) => a.isNotEmpty && subName == a)) {
            return spec.code;
          }
        }
      }
    }
  }
  return null;
}

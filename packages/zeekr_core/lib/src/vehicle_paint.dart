/// 2026 款极氪 001（DC1E-A3 / bunId=00126）官方车漆目录与配置提取。
///
/// 纯 Dart、无 Flutter / sqlite / dart:io 依赖，可直接由 Web 与原生共用的
/// `app_state.dart` 窄出口导出。
///
/// 颜色来源：官方子包 `00126mat/car_paint_<TAG>_A2.lmat` 的 `Pigment_Color`
/// （线性 RGB，与 GLB 默认 `car_paint_LV_A2.baseColorFactor` 完全一致）。
library;

/// 单个车漆方案参数。
class VehiclePaintSpec {
  const VehiclePaintSpec({
    required this.code,
    required this.displayName,
    required this.materialName,
    required this.baseColorLinear,
    required this.swatchArgb,
    this.metallicFactor = 0.35,
    this.roughnessFactor = 0.32,
    this.aliases = const <String>[],
    this.skuCodes = const <String>[],
  });

  /// 配置 SKU 中的车漆编码（如 `Z001PC064`）。
  final String code;

  /// 展示名（`Z001PC064` 为真车接口 `subSkuName` 实测「暗夜紫」，其余按材质简称/色相标注）。
  final String displayName;

  /// 官方 Laya 主材质名（调试/对照用）。
  final String materialName;

  /// 用于 glTF PBR `baseColorFactor` 的线性 RGB（长度 3）。
  final List<double> baseColorLinear;

  /// UI 色卡用的不透明 sRGB ARGB 色值（仅展示色点，不喂 3D 材质）。
  final int swatchArgb;

  final double metallicFactor;
  final double roughnessFactor;

  /// `configPropertyList` 里 `subSkuName` 可匹配的别名。
  final List<String> aliases;

  /// `configPropertyList` 里 `subSkuCode` 可匹配的精确编码。
  final List<String> skuCodes;
}

/// 官方 `waiguanList` 默认色（猎装绿 LV），也是 GLB 内置默认色。
const String kVehicle00126DefaultPaintCode = 'Z001PC025';

/// 00126 官方 `waiguanList` 全部 9 色（按 SKU 编码索引）。
const Map<String, VehiclePaintSpec> kVehicle00126Paints =
    <String, VehiclePaintSpec>{
      'Z001PC025': VehiclePaintSpec(
        code: 'Z001PC025',
        displayName: '猎装绿',
        materialName: 'car_paint_LV_A2',
        baseColorLinear: <double>[0.4561024, 0.5348837, 0.4891489],
        swatchArgb: 0xFFB4C1BA,
        aliases: <String>['猎装绿'],
      ),
      'Z001C007': VehiclePaintSpec(
        code: 'Z001C007',
        displayName: '极夜黑',
        materialName: 'car_paint_JYH_A2',
        baseColorLinear: <double>[0.04, 0.04, 0.045],
        swatchArgb: 0xFF38383C,
        aliases: <String>['极夜黑'],
      ),
      'Z001C001': VehiclePaintSpec(
        code: 'Z001C001',
        displayName: '极昼白',
        materialName: 'car_paint_JZB_A2',
        baseColorLinear: <double>[0.9019608, 0.9019608, 0.9019608],
        swatchArgb: 0xFFF4F4F4,
        aliases: <String>['极昼白'],
      ),
      'Z001PC054': VehiclePaintSpec(
        code: 'Z001PC054',
        displayName: '迷雾紫',
        materialName: 'car_paint_zi_A2',
        baseColorLinear: <double>[0.8815389, 0.8434589, 0.9379845],
        swatchArgb: 0xFFF1EDF8,
        aliases: <String>['迷雾紫'],
      ),
      'Z001PC049': VehiclePaintSpec(
        code: 'Z001PC049',
        displayName: '暖云米',
        materialName: 'car_paint_MI_A2',
        baseColorLinear: <double>[0.7558140, 0.7278005, 0.7060123],
        swatchArgb: 0xFFE1DEDB,
        aliases: <String>['暖云米'],
      ),
      'Z001PC065': VehiclePaintSpec(
        code: 'Z001PC065',
        displayName: '烟雨灰',
        materialName: 'car_paint_YGH_A2',
        baseColorLinear: <double>[0.2237795, 0.223364, 0.2286822],
        swatchArgb: 0xFF828283,
        aliases: <String>['烟雨灰'],
      ),
      'Z001PC064': VehiclePaintSpec(
        code: 'Z001PC064',
        displayName: '暗夜紫',
        materialName: 'car_paint_SMZ_A2',
        baseColorLinear: <double>[0.1559248, 0.1157983, 0.1821705],
        swatchArgb: 0xFF6E6076,
        aliases: <String>['暗夜紫'],
        skuCodes: <String>['001058003004'],
      ),
      'Z001PC088': VehiclePaintSpec(
        code: 'Z001PC088',
        displayName: '滨川银',
        materialName: 'car_paint_binchuanyin_A2',
        baseColorLinear: <double>[0.8616369, 0.8835476, 0.9186047],
        swatchArgb: 0xFFEFF1F6,
        aliases: <String>['滨川银'],
      ),
      'Z001PC097': VehiclePaintSpec(
        code: 'Z001PC097',
        displayName: '曜石黑',
        materialName: 'car_paint_HS_A2',
        baseColorLinear: <double>[0.1165044, 0.1189302, 0.127907],
        swatchArgb: 0xFF606164,
        aliases: <String>['曜石黑'],
      ),
    };

/// 全部 9 个官方外观 SKU 编码集合。
final Set<String> kVehicle00126PaintCodes = Set<String>.unmodifiable(
  kVehicle00126Paints.keys,
);

bool isVehicle00126PaintCode(Object? code) =>
    code is String && kVehicle00126PaintCodes.contains(code.trim());

/// 按编码取车漆参数；未知/空编码回落到默认色 LV（与 GLB 原色一致）。
VehiclePaintSpec resolveVehicle00126Paint(String? code) =>
    kVehicle00126Paints[code?.trim()] ??
    kVehicle00126Paints[kVehicle00126DefaultPaintCode]!;

/// 从 `getConfigByVin` 的单条车辆配置里提取外观车漆编码。
///
/// 规则（与真车返回实测对齐）：
/// 1. `productList`（扁平字符串列表，偶发嵌套包装）与 9 个外观码求交集，唯一命中直接用；
/// 2. 兜底看 `configPropertyList` 中「外观」项的 `subSkuConfigAttrRespList`，
///    按精确 `subSkuCode` 或中文 `subSkuName` 别名匹配（忽略「车身同色」「后视镜壳体」等非漆色子项）。
String? extractVehicle00126PaintCode(Map<String, dynamic> config) {
  final String? direct =
      config['paintCode'] as String? ?? config['exteriorCode'] as String?;
  if (isVehicle00126PaintCode(direct)) return direct!.trim();

  final Object? products = config['productList'];
  if (products is Iterable) {
    final Set<String> hits = <String>{};
    for (final Object? item in products) {
      if (item is String && kVehicle00126PaintCodes.contains(item.trim())) {
        hits.add(item.trim());
      }
    }
    if (hits.length == 1) return hits.first;
    if (hits.length > 1) {
      // 多件外观改装件同时存在时按官方 Datas 顺序稳定取首个。
      for (final String code in kVehicle00126Paints.keys) {
        if (hits.contains(code)) return code;
      }
    }
  }

  final Object? props = config['configPropertyList'];
  if (props is Iterable) {
    for (final Object? rawProp in props) {
      if (rawProp is! Map) continue;
      final String itemName = '${rawProp['itemName'] ?? ''}';
      if (!itemName.contains('外观') &&
          !itemName.contains('车漆') &&
          !itemName.contains('车色')) {
        continue;
      }
      final Object? subs = rawProp['subSkuConfigAttrRespList'];
      if (subs is! Iterable) continue;
      for (final Object? rawSub in subs) {
        if (rawSub is! Map) continue;
        final String? skuCode = rawSub['subSkuCode']?.toString().trim();
        final String subName = '${rawSub['subSkuName'] ?? ''}'.trim();
        for (final VehiclePaintSpec spec in kVehicle00126Paints.values) {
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

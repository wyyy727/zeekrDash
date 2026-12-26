import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_scene/scene.dart' hide Material;
import 'package:vector_math/vector_math.dart' as vm;
import 'package:zeekr_core/app_state.dart'
    show
        kVehicle00126BrakeNodeNames,
        kVehicle00126DefaultHubCode,
        kVehicle00126DefaultPaintCode,
        kVehicle00126HubGroupPrefix,
        kVehicle00126HubMatCarrierName,
        kVehicle00126TirePrefabs,
        resolveVehicle00126Hub,
        resolveVehicle00126Paint;

import 'car_model_backdrop.dart' show isRunningInFlutterTest;

/// 2026 款极氪 001（DC1E-A3 / bunId=00126）3D 车模视图。
///
/// - 模型源文件 `assets/models/00126_WG.glb` 不入 public 库，由 `hook/build.dart`
///   在本地构建时转换为 `flutter_scene_generated/` 下的 `.fsceneb`。
/// - 透明清屏（`Scene.skybox == null`），直接透出外层「四时山色」山水动态背景。
/// - 联动 `status['doors']`（frontLeft/frontRight/rearLeft/rearRight）、
///   `status['trunkOpen']`（尾门）、`status['frunkOpen']`（前机盖 Hood）。
/// - 支持拖动旋转、滚轮缩放、一键演示开关门；无独立「复位」按钮，停止拖动/移动/
///   缩放操作满 [_autoResetIdleDelay] 后自动平滑回到默认视角（仅复位相机，不动车门）。
/// - `FLUTTER_TEST` 环境或模型缺失/加载失败时渲染轻量占位，不触碰 GPU，也不使用
///   无限旋转动画，保证 `flutter test`（含 CI 无 GLB）可 `pumpAndSettle`。
class CarModelHeroView extends StatefulWidget {
  const CarModelHeroView({
    super.key,
    required this.status,
    this.modelPath = 'assets/models/00126_WG.glb',
    this.paintCode = kVehicle00126DefaultPaintCode,
    this.hubCode = kVehicle00126DefaultHubCode,
    this.showDemoToggle = false,
  });

  final Map<String, dynamic> status;
  final String modelPath;

  /// 官方外观 SKU 编码（00126 `waiguanList` 9 色之一）；未知/空值回落默认 LV 色。
  final String paintCode;

  /// 官方轮毂 SKU 编码（00126 `hubList` 8 款之一）；未知/空值回落 `Z001PC068`。
  final String hubCode;

  /// 是否显示「开关门演示」按钮：仅演示数据模式为 true，登录真车链路时隐藏。
  final bool showDemoToggle;

  @override
  State<CarModelHeroView> createState() => _CarModelHeroViewState();
}

class _CarModelHeroViewState extends State<CarModelHeroView>
    with SingleTickerProviderStateMixin {
  bool get _isFlutterTest => isRunningInFlutterTest();

  // 与导出模型一致：车头朝 +Z、车左在 +X、+Y 向上（单位：米）。
  // 旋转中心取在车身竖直中心附近，拖动时车绕自身原地转，不偏摆。
  static final vm.Vector3 _initialTarget = vm.Vector3(0.0, 0.62, 0.0);
  static const double _initialAzimuth = 1.10; // 侧面为主、略露左前车头，车头朝左（呼应参考图）
  static const double _initialPolar = 0.14; // 约 8° 微俯视，视线贴近地平线
  static const double _initialDistance =
      5.95; // 车身宽约 202px、占 Hero 宽 ~52%（对齐用户参考图大小）
  static const double _minDistance = 3.5;
  static const double _maxDistance = 13.0;

  // 3D 画布在整张 Hero（390×268 比例）中的落位：车中心约 x=258、车身中心 y≈193，
  // 画布比车身宽很多，给双指放大预留左右余量避免裁切。
  static const double _canvasLeftFactor = 0.264; // left ≈ 103
  static const double _canvasTopFactor = 0.34; // top ≈ 91
  static const double _canvasWidthFactor = 0.85; // width ≈ 331，中心 x ≈ 268.5
  static const double _canvasHeightFactor = 0.75; // height ≈ 201，中心 y ≈ 198.5

  // 无操作自动复位：停止移动满 3 秒触发，1.1s 缓动回位。
  static const Duration _autoResetIdleDelay = Duration(seconds: 3);
  static const Duration _autoResetDuration = Duration(milliseconds: 1100);

  static const Map<String, String> _doorStatusToPart = <String, String>{
    'frontLeft': 'Door_LF',
    'frontRight': 'Door_RF',
    'rearLeft': 'Door_LB',
    'rearRight': 'Door_RB',
  };

  static const List<String> _allParts = <String>[
    'Door_LF',
    'Door_RF',
    'Door_LB',
    'Door_RB',
    'Hood',
    'Trunk',
  ];

  Scene? _scene;
  Node? _car;
  Node? _cameraNode;
  OrbitCameraController? _orbit;

  // 每个部件只保留一个 ${part}_Open clip：开门正放、关门倒放。
  // 不能同时注册 Open 与 Close 两个同名轨道 clip，否则 AnimationPlayer
  // 会把两个暂停在端点的 clip 按权重混回来。
  final Map<String, AnimationClip> _partClips = <String, AnimationClip>{};
  final Map<String, double> _partDurations = <String, double>{};
  final Map<String, bool> _partOpen = <String, bool>{
    for (final String part in _allParts) part: false,
  };

  final Map<String, PhysicallyBasedMaterial> _materialsByName =
      <String, PhysicallyBasedMaterial>{};

  bool _ready = false;
  bool _failed = false;
  bool _demoOverride = false;
  bool _demoOpened = false;

  late final AnimationController _resetAnim;
  late final CurvedAnimation _resetCurve;
  Timer? _autoResetTimer;
  vm.Vector3 _resetFromTarget = vm.Vector3.zero();
  double _resetFromAzimuth = 0;
  double _resetDeltaAzimuth = 0;
  double _resetFromPolar = 0;
  double _resetFromDistance = 0;
  double _resetPrevAzimuth = 0;
  double _resetPrevPolar = 0;
  double _resetPrevDistance = 0;

  @override
  void initState() {
    super.initState();
    _resetAnim = AnimationController(vsync: this, duration: _autoResetDuration);
    _resetCurve = CurvedAnimation(
      parent: _resetAnim,
      curve: Curves.easeInOutCubic,
    )..addListener(_onResetTick);
    if (_isFlutterTest) return;
    _initScene();
  }

  Future<void> _initScene() async {
    Scene? createdScene;
    try {
      await Scene.initializeStaticResources();
      final Scene scene = Scene();
      createdScene = scene;

      final Node cameraNode = Node()
        ..addComponent(CameraComponent(activateOnMount: true))
        ..addComponent(
          OrbitCameraController(
            target: _initialTarget.clone(),
            distance: _initialDistance,
            azimuth: _initialAzimuth,
            polar: _initialPolar,
            minDistance: _minDistance,
            maxDistance: _maxDistance,
          ),
        );
      final Node car = await loadScene(widget.modelPath);
      if (!mounted) {
        scene.dispose();
        return;
      }

      _scene = scene;
      _cameraNode = cameraNode;
      _orbit = cameraNode.getComponent<OrbitCameraController>();
      scene.add(cameraNode);

      // 地面软阴影（unlit 透明渐变黑影）打开，让车落在山水地面上更稳。
      car.getChildByName('car_Plane')?.visible = true;
      scene.add(car);
      _car = car;
      _indexMaterials(car);
      _applyPaint(widget.paintCode);
      _applyHub(widget.hubCode);
      setState(() => _ready = true);
      _applyStatus(widget.status);
    } catch (_) {
      createdScene?.dispose();
      // 源 GLB 不存在、构建产物缺失或 WebGPU 不可用时降级为轻量占位。
      if (!mounted) return;
      setState(() {
        _ready = false;
        _failed = true;
      });
    }
  }

  static bool? _toBool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final String s = value.toLowerCase().trim();
      if (s == 'true' || s == '1' || s == 'open' || s == 'opened') return true;
      if (s == 'false' || s == '0' || s == 'close' || s == 'closed') {
        return false;
      }
    }
    return null;
  }

  void _applyStatus(Map<String, dynamic> status) {
    if (_car == null || _demoOverride) return;
    final Object? doorsRaw = status['doors'];
    if (doorsRaw is Map) {
      for (final MapEntry<String, String> e in _doorStatusToPart.entries) {
        final bool? open = _toBool(doorsRaw[e.key]);
        if (open != null) _setPartOpen(e.value, open);
      }
    }
    final bool? trunk = _toBool(status['trunkOpen']);
    if (trunk != null) _setPartOpen('Trunk', trunk);
    final bool? hood = _toBool(status['frunkOpen']);
    if (hood != null) _setPartOpen('Hood', hood);
  }

  /// 替换车身所有 `car_paint_*` 材质的线性基色（含车门/机盖/尾门/保险杠联动件），
  /// 不改玻璃/轮胎/内饰材质；材质 setter 内部会标脏并在下一帧生效。
  void _applyPaint(String? paintCode) {
    final Node? car = _car;
    if (car == null) return;
    final spec = resolveVehicle00126Paint(paintCode);
    final List<double> rgb = spec.baseColorLinear;
    final vm.Vector4 factor = vm.Vector4(rgb[0], rgb[1], rgb[2], 1.0);
    for (final Node node in car.meshNodes) {
      final mesh = node.mesh;
      if (mesh == null) continue;
      for (final primitive in mesh.primitives) {
        final material = primitive.material;
        if (!material.name.startsWith('car_paint_')) continue;
        if (material is PhysicallyBasedMaterial) {
          material.baseColorFactor = factor;
          material.metallicFactor = spec.metallicFactor;
          material.roughnessFactor = spec.roughnessFactor;
        }
      }
    }
  }

  void _indexMaterials(Node car) {
    _materialsByName.clear();
    for (final Node node in car.meshNodes) {
      final mesh = node.mesh;
      if (mesh == null) continue;
      for (final primitive in mesh.primitives) {
        final material = primitive.material;
        if (material is PhysicallyBasedMaterial && material.name.isNotEmpty) {
          _materialsByName.putIfAbsent(material.name, () => material);
        }
      }
    }
  }

  void _setNodeMaterial(Node? node, String? materialName) {
    if (node == null || materialName == null) return;
    final PhysicallyBasedMaterial? target = _materialsByName[materialName];
    if (target == null) return;
    final mesh = node.mesh;
    if (mesh == null) return;
    for (final primitive in mesh.primitives) {
      primitive.material = target;
    }
  }

  /// 复刻官方 Laya `load001`（LoadSelect + HideAndShow + MatChange）：
  /// - 只显示当前 `tirePrefab` 对应的四轮造型组（轮胎橡胶 `hub_luntai_A` 始终保留）；
  /// - 5 组刹车盘/卡钳先全隐藏，再按官方 `value[1]` 列表点亮；
  /// - 按官方 `MatChange` 规则给刹车盘 / 红卡钳部件赋材质。
  void _applyHub(String? hubCode) {
    final Node? car = _car;
    if (car == null) return;
    final spec = resolveVehicle00126Hub(hubCode);
    car.getChildByName(kVehicle00126HubMatCarrierName)?.visible = false;
    for (final String prefab in kVehicle00126TirePrefabs) {
      car.getChildByName('$kVehicle00126HubGroupPrefix$prefab')?.visible =
          prefab == spec.tirePrefab;
    }
    for (final String nodeName in kVehicle00126BrakeNodeNames) {
      car.getChildByName(nodeName)?.visible = spec.visibleBrakeNodes.contains(
        nodeName,
      );
    }
    _setNodeMaterial(
      car.getChildByName('hub_shachepan_gaopei002'),
      spec.discMaterial002,
    );
    _setNodeMaterial(
      car.getChildByName('hub_shachepan_gaopei_plastic_red'),
      spec.plasticRedMaterial,
    );
  }

  void _setPartOpen(String part, bool open) {
    final Node? car = _car;
    if (car == null || !_partOpen.containsKey(part)) return;
    if (_partOpen[part] == open && _partClips.containsKey(part)) return;
    _partOpen[part] = open;

    final AnimationClip? clip =
        _partClips[part] ??
        () {
          final anim = car.findAnimationByName('${part}_Open');
          if (anim == null) return null;
          final AnimationClip c = car.createAnimationClip(anim);
          c.loop = false;
          _partClips[part] = c;
          _partDurations[part] = anim.endTime;
          return c;
        }();
    if (clip == null) return;

    final double duration = _partDurations[part] ?? 0.7;
    if (open) {
      clip.playbackTimeScale = 1.0;
      clip.play();
    } else {
      if (clip.playbackTime <= 0.0001) {
        clip.seek(duration);
      }
      clip.playbackTimeScale = -1.0;
      clip.play();
    }
  }

  void _toggleDemo() {
    if (!_ready || _car == null) return;
    setState(() {
      if (_demoOverride && _demoOpened) {
        // 再按一次：全部关上并恢复真实车况联动。
        for (final String part in _allParts) {
          _setPartOpen(part, false);
        }
        _demoOverride = false;
        _demoOpened = false;
        _applyStatus(widget.status);
      } else {
        _demoOverride = true;
        _demoOpened = true;
        for (final String part in _allParts) {
          _setPartOpen(part, true);
        }
      }
    });
  }

  // ---- 无操作自动复位相机 ----

  /// 当前相机球坐标（azimuth/polar/distance），从节点实时位姿反推，
  /// 避免 OrbitCameraController 私有字段不可读的问题。
  ({double azimuth, double polar, double distance, vm.Vector3 target})?
  _readCurrentPose() {
    final OrbitCameraController? orbit = _orbit;
    final Node? cameraNode = _cameraNode;
    if (orbit == null || cameraNode == null || !_ready) return null;
    final vm.Vector3 target = orbit.target;
    final vm.Vector3 eye = cameraNode.globalTransform.getTranslation();
    final vm.Vector3 offset = eye - target;
    final double len = offset.length;
    if (len < 1e-4) return null;
    return (
      azimuth: math.atan2(offset.x, offset.z),
      polar: math.asin((offset.y / len).clamp(-1.0, 1.0)),
      distance: orbit.distance,
      target: target,
    );
  }

  static double _shortestAngleDelta(double from, double to) {
    const double twoPi = math.pi * 2;
    double d = (to - from) % twoPi;
    if (d > math.pi) d -= twoPi;
    if (d < -math.pi) d += twoPi;
    return d;
  }

  bool _isAtInitialPose(
    ({double azimuth, double polar, double distance, vm.Vector3 target}) pose,
  ) {
    final double dAz = _shortestAngleDelta(pose.azimuth, _initialAzimuth).abs();
    final double dPolar = (pose.polar - _initialPolar).abs();
    final double dDist = (pose.distance - _initialDistance).abs();
    final double dTarget = (pose.target - _initialTarget).length;
    return dAz < 0.015 && dPolar < 0.01 && dDist < 0.06 && dTarget < 0.04;
  }

  void _scheduleAutoReset() {
    _autoResetTimer?.cancel();
    if (!_ready) return;
    _autoResetTimer = Timer(_autoResetIdleDelay, () {
      final pose = _readCurrentPose();
      if (pose == null || _isAtInitialPose(pose)) return;
      _startAutoReset(pose);
    });
  }

  void _startAutoReset(
    ({double azimuth, double polar, double distance, vm.Vector3 target}) pose,
  ) {
    if (!mounted || _isAtInitialPose(pose)) return;
    _resetFromTarget = pose.target.clone();
    _resetFromAzimuth = pose.azimuth;
    _resetDeltaAzimuth = _shortestAngleDelta(pose.azimuth, _initialAzimuth);
    _resetFromPolar = pose.polar;
    _resetFromDistance = pose.distance;
    _resetPrevAzimuth = pose.azimuth;
    _resetPrevPolar = pose.polar;
    _resetPrevDistance = pose.distance;
    _resetAnim.forward(from: 0);
  }

  void _onResetTick() {
    final OrbitCameraController? orbit = _orbit;
    if (orbit == null || !_ready) return;
    final double t = _resetCurve.value;
    final double az = _resetFromAzimuth + _resetDeltaAzimuth * t;
    final double polar =
        _resetFromPolar + (_initialPolar - _resetFromPolar) * t;
    final double dist =
        _resetFromDistance + (_initialDistance - _resetFromDistance) * t;
    final vm.Vector3 target =
        _resetFromTarget + (_initialTarget - _resetFromTarget) * t;

    // 增量推进公开 intent 接口，OrbitCameraController 自带 smoothing 会柔和跟上。
    orbit.orbitBy(az - _resetPrevAzimuth, polar - _resetPrevPolar);
    if (dist > 0 && _resetPrevDistance > 0) {
      orbit.dollyBy(-math.log(dist / _resetPrevDistance) / orbit.dollySpeed);
    }
    orbit.target = target;

    _resetPrevAzimuth = az;
    _resetPrevPolar = polar;
    _resetPrevDistance = dist;
  }

  void _onPointerDown(PointerDownEvent _) {
    _autoResetTimer?.cancel();
    if (_resetAnim.isAnimating) _resetAnim.stop();
  }

  void _onPointerMove(PointerMoveEvent _) {
    // 指针还在移动：取消倒计时，等停下/松手后重新计时。
    _autoResetTimer?.cancel();
  }

  void _onPointerUp(PointerUpEvent _) => _scheduleAutoReset();

  void _onPointerCancel(PointerCancelEvent _) => _scheduleAutoReset();

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) _scheduleAutoReset();
  }

  @override
  void didUpdateWidget(covariant CarModelHeroView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.status, widget.status)) {
      _applyStatus(widget.status);
    }
    if (oldWidget.paintCode != widget.paintCode) {
      _applyPaint(widget.paintCode);
    }
    if (oldWidget.hubCode != widget.hubCode) {
      _applyHub(widget.hubCode);
    }
    if (oldWidget.showDemoToggle && !widget.showDemoToggle && _demoOverride) {
      // 从演示切回真车链路：退出演示门状态并恢复真实车况联动。
      for (final String part in _allParts) {
        _setPartOpen(part, false);
      }
      _demoOverride = false;
      _demoOpened = false;
      _applyStatus(widget.status);
    }
  }

  @override
  void dispose() {
    _autoResetTimer?.cancel();
    _resetCurve.dispose();
    _resetAnim.dispose();
    _scene?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isFlutterTest) {
      return const SizedBox.expand(
        key: ValueKey<String>('car-model-test-stub'),
      );
    }
    final Scene? scene = _scene;
    final OrbitCameraController? orbit = _orbit;
    if (!_ready || scene == null || orbit == null) {
      return Center(
        child: Text(
          _failed ? '3D 车模暂不可用' : '3D 车模加载中…',
          style: const TextStyle(fontSize: 11, color: Color(0xB3FFFFFF)),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final double w = constraints.maxWidth;
        final double h = constraints.maxHeight;
        return Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned(
              left: w * _canvasLeftFactor,
              top: h * _canvasTopFactor,
              width: w * _canvasWidthFactor,
              height: h * _canvasHeightFactor,
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: _onPointerDown,
                onPointerMove: _onPointerMove,
                onPointerUp: _onPointerUp,
                onPointerCancel: _onPointerCancel,
                onPointerSignal: _onPointerSignal,
                child: CameraControls(
                  controller: orbit,
                  autofocus: false,
                  child: SceneView(
                    scene,
                    maxFrameRate: 30,
                    errorBuilder: (context, error, retry) {
                      return const Center(
                        child: Text(
                          '3D 渲染不可用',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xB3FFFFFF),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            if (widget.showDemoToggle)
              Positioned(
                right: 16,
                top: 50,
                child: _MiniActionChip(
                  key: const ValueKey<String>('car-demo-toggle'),
                  label: (_demoOverride && _demoOpened) ? '关闭演示' : '开关门演示',
                  onTap: _toggleDemo,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _MiniActionChip extends StatelessWidget {
  const _MiniActionChip({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xA81A2823),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: const Color(0x38FFFFFF), width: 0.8),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x26000000),
              offset: Offset(0, 2),
              blurRadius: 8,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.door_front_door_outlined,
              size: 13,
              color: Colors.white,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
                color: Colors.white,
                height: 1.0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

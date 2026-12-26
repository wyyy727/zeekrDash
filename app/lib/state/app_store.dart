import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:material_ui/material_ui.dart' show AppLifecycleState;
import 'package:zeekr_core/app_state.dart';

import '../services/phone_location_service.dart';
import '../widgets/pill.dart' show V2DataSource;
import 'data_source.dart';
import 'poll_policy.dart';
import 'settings_store.dart';

/// v3 App 状态层（照 `AppStore.swift` 的字段与 P4 计划）。
///
/// 10+ 个刷新入口（启动、下拉、回前台、轮询、登录后、设置切换、重试…）
/// 全部收敛到 [refresh]；[refresh] 复用同一个 Future 防止并发刷新把
/// 旧响应覆盖到新状态上。任何登出/切换登录/切换客户端的动作都会推进
/// 内部 epoch，使在途刷新在返回时发现自己已过期并丢弃结果。
///
/// 依赖注入：mock / live 两个 [ZeekrClient] 由宿主构造（live 为 null 即
/// 无真 key 或 Web 预览），不在这里读密钥、不落盘、不打印任何响应。
class AppStore extends ChangeNotifier {
  AppStore({
    required this.config,
    required this.settings,
    required ZeekrClient mockClient,
    ZeekrClient? liveClient,
    TencentMapClient? mapClient,
    HaohanClient? haohanClient,
    Future<Map<String, dynamic>?> Function(double lat, double lng)?
    weatherLoader,
    DateTime Function()? clock,
    PhoneLocationLoader? phoneLocationLoader,
    this.commandPollInterval = const Duration(milliseconds: 1500),
    this.commandPollTimeout = const Duration(seconds: 30),
  }) : _mock = mockClient,
       _live = liveClient,
       _mapClient = mapClient,
       _haohan = haohanClient,
       _weatherLoader = weatherLoader ?? mapClient?.weather,
       _clock = clock ?? DateTime.now,
       _phoneLocationLoader = phoneLocationLoader ?? loadPhoneLocationOnce;

  /// 车控下发后轮询 `queryProcessResult(sessionId)` 的间隔与总超时预算。
  final Duration commandPollInterval;
  final Duration commandPollTimeout;

  /// 官方 GLCapabilityBean.acControlTypeSupported（'2' 才可能支持 ZAF）。
  String? acControlTypeSupported;
  String? displayVersion;
  String? appinnerCode;
  String? modelCode;

  final AppConfig config;
  final SettingsStore settings;
  final ZeekrClient _mock;
  ZeekrClient? _live;
  final TencentMapClient? _mapClient;
  HaohanClient? _haohan;
  final Future<Map<String, dynamic>?> Function(double lat, double lng)?
  _weatherLoader;
  final DateTime Function() _clock;
  final PhoneLocationLoader _phoneLocationLoader;

  // MARK: - 计划要求的 16 个状态字段

  Map<String, dynamic>? vehicleStatus;
  Map<String, dynamic> capabilities = <String, dynamic>{};
  List<String> permissions = <String>[];
  Map<String, dynamic>? chargePlan;
  Map<String, dynamic>? vehicleLocation;
  Map<String, dynamic>? locationMapData;
  String? locationError;
  String? locationTitle;
  String? locationAddress;
  String? locationRecommend;
  Map<String, dynamic>? weather;
  List<Map<String, dynamic>> nearbyStations = <Map<String, dynamic>>[];
  V2DataSource dataMode = V2DataSource.mock;
  bool needsLogin = false;
  bool isLoading = false;
  String? errorMessage;
  DateTime? lastRefresh;
  String? toast;
  String? pendingDataSourceNotice;

  /// 是否有旧数据可展示（失败降级时决定横幅文案）。
  bool hasCachedData = false;

  /// 本地构建期覆盖车漆码（如 `--dart-define=VEHICLE_PAINT_CODE=Z001PC064`），
  /// 主要用于 Web 预览直接验证真车色；留空则走「live 实拉 + 本地缓存」。
  static const String _paintCodeDefine = String.fromEnvironment(
    'VEHICLE_PAINT_CODE',
  );
  static const String _hubCodeDefine = String.fromEnvironment(
    'VEHICLE_HUB_CODE',
  );

  String? _livePaintCode;
  String? _liveHubCode;
  bool _stylingFetchedThisSession = false;
  bool _stylingLoading = false;

  /// 当前 3D 车模应渲染的官方车漆方案。
  VehiclePaintSpec get vehiclePaint {
    if (isVehicle00126PaintCode(_paintCodeDefine)) {
      return resolveVehicle00126Paint(_paintCodeDefine);
    }
    return resolveVehicle00126Paint(_livePaintCode ?? settings.paintCode);
  }

  /// 当前生效的车漆编码（如 `Z001PC064` 暗夜紫）。
  String get vehiclePaintCode => vehiclePaint.code;

  /// 当前 3D 车模应渲染的官方轮毂方案。
  VehicleHubSpec get vehicleHub {
    if (isVehicle00126HubCode(_hubCodeDefine)) {
      return resolveVehicle00126Hub(_hubCodeDefine);
    }
    return resolveVehicle00126Hub(_liveHubCode ?? settings.hubCode);
  }

  /// 当前生效的轮毂编码（如 `Z001PC068` 星环运动轮毂）。
  String get vehicleHubCode => vehicleHub.code;

  /// 真实链路失败时的过期横幅；首次失败（只有 mock 兜底）也要显示，
  /// 文案由 [staleBannerText] 区分「上次数据」与「模拟数据」。
  bool get showStaleBanner => dataMode == V2DataSource.offline;

  V2DataSource get badgeSource =>
      needsLogin ? V2DataSource.needsLogin : dataMode;

  String get staleBannerText =>
      hasCachedData ? '这一轮没读到最新车况，下面是上次读到的数据' : '这一轮没读到最新车况，当前展示模拟数据';

  /// 充电中（决定轮询 60s / 300s）；单个数字缺失不影响整页。
  bool get isCharging => vehicleStatus?['isCharging'] == true;

  /// 当前生效的数据源客户端。
  bool get usesMockClient =>
      !config.isConfigured || settings.preferMock || _live == null;

  bool _disposed = false;
  bool get isDisposed => _disposed;

  /// 宿主异步构造出真链路客户端后接入（会话读取是 Future，不能在 build 里做）。
  void attachLiveClient(ZeekrClient client) {
    if (_disposed) return;
    _live = client;
    _stylingFetchedThisSession = false;
    _livePaintCode = null;
    _liveHubCode = null;
    _invalidateInFlight();
    notifyListeners();
  }

  /// 已配置密钥但真链路不可用（Web 预览 / 客户端构造失败）时，明确告知
  /// 用户当前看到的是模拟数据；不把底层异常原文（可能含密钥）抛到界面。
  void reportLiveUnavailable({String? detail}) {
    if (_disposed || _live != null || !config.isConfigured) return;
    if (settings.preferMock) return;
    dataMode = V2DataSource.mock;
    if (!_noticeShown) {
      pendingDataSourceNotice = fallbackNotice(
        detail == null ? null : redactText(detail),
      );
      _noticeShown = true;
    }
    notifyListeners();
  }

  // MARK: - 刷新（防并发 + epoch 失效）

  Future<void>? _refreshing;
  bool _reloginAttempted = false;
  bool _noticeShown = false;
  int _refreshCount = 0;
  int _epoch = 0;

  /// 使所有在途刷新失效，并允许下一次 refresh 立即启动（旧 Future 不再
  /// 被复用，旧响应也会因 epoch 不符被丢弃）。
  void _invalidateInFlight() {
    _epoch++;
    _refreshing = null;
  }

  bool _stale(int epoch) => _disposed || epoch != _epoch;

  int get refreshCount => _refreshCount;

  Future<void> refresh({String reason = 'manual'}) {
    if (_disposed) return Future<void>.value();
    final Future<void>? running = _refreshing;
    if (running != null) return running;
    final int epoch = _epoch;
    late final Future<void> task;
    // 用 Future 调度到微任务，确保 _refreshing 先赋值再执行 _doRefresh 的
    // 同步段（否则 notifyListeners 重入 refresh 会并发发起第二次刷新）。
    task = Future<void>(() => _doRefresh(reason, epoch)).whenComplete(() {
      if (identical(_refreshing, task)) _refreshing = null;
    });
    _refreshing = task;
    return task;
  }

  Future<void> _doRefresh(String reason, int epoch) async {
    if (_stale(epoch)) return;
    _refreshCount++;
    isLoading = true;
    notifyListeners();

    final bool mockMode = usesMockClient;
    final ZeekrClient client = mockMode ? _mock : _live!;

    try {
      bool authenticated = true;
      if (!mockMode) {
        authenticated = await client.isAuthenticated();
        if (_stale(epoch)) return;
        if (!authenticated) {
          _enterNeedsLogin();
          return;
        }
      }

      // 主状态：失败才降级；其余字段逐项 try/catch，单项缺失不整页离线。
      final Map<String, dynamic> status = await client.getVehicleStatus();
      if (_stale(epoch)) return;
      _applyStatus(status);

      await _loadCapabilities(client, epoch);
      if (_stale(epoch)) return;
      await _loadLocationAddress(epoch);
      if (_stale(epoch)) return;
      await _loadNearbyStations(client, epoch);
      if (_stale(epoch)) return;
      await _loadWeather(epoch);
      if (_stale(epoch)) return;
      if (!mockMode) {
        await _loadVehicleStyling(client, epoch);
        if (_stale(epoch)) return;
      }

      // 关键：dataMode 必须反映**本轮实际使用的客户端**。修复前这里按
      // config.isConfigured/preferMock/authenticated 推断，导致有真 key
      // 但 _live 尚未接入/构造失败（实际在跑 mock）时被标成 live。
      dataMode = mockMode ? V2DataSource.mock : V2DataSource.live;
      needsLogin = false;
      errorMessage = null;
      pendingDataSourceNotice = null;
      hasCachedData = true;
      lastRefresh = _clock();
      _reloginAttempted = false;
      _noticeShown = false; // Swift: 成功后重置 didNotifyFallback
    } on ZeekrAPIError catch (e) {
      if (_stale(epoch)) return;
      if (!_reloginAttempted && e.code == GatewayErrorCodes.loggedInElsewhere) {
        // 079021：底层 live_client 已在 _requestGw3 内自动重登一次；
        // 若仍冒到状态层，再给一次刷新机会，随后按登录态处理。
        _reloginAttempted = true;
        isLoading = false;
        notifyListeners();
        // 走 _doRefresh 而非 refresh：此刻 _refreshing 正指向外层 task，
        // 再调 refresh 会把外层 Future 自己返回给自己（"Cannot complete a
        // future with itself"）。这里已是唯一执行流，无需并发保护。
        return _doRefresh('relogin-079021', epoch);
      }
      await _fallback(
        e.message,
        client: client,
        mockMode: mockMode,
        epoch: epoch,
      );
    } catch (e) {
      if (_stale(epoch)) return;
      await _fallback('$e', client: client, mockMode: mockMode, epoch: epoch);
    } finally {
      if (!_stale(epoch)) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  void _applyStatus(Map<String, dynamic> status) {
    vehicleStatus = Map<String, dynamic>.of(status);
    // normalizeStatus 的坐标键是 latitude / longitude（WGS-84→GCJ-02 后），
    // 不是嵌套的 location Map；天气是独立接口，不编造数字。
    final double? lat = _asDouble(status['latitude']);
    final double? lng = _asDouble(status['longitude']);
    if (lat != null && lng != null) {
      vehicleLocation = <String, dynamic>{
        'lat': lat,
        'lng': lng,
        'reportedAt': status['lastUpdateTs'],
      };
      locationMapData = vehicleLocation;
      locationError = null;
      locationTitle = null;
      locationAddress = null;
      locationRecommend = null;
    } else {
      // 缺坐标必须清掉旧位置/旧站/旧天气，否则会拿上一次的位置继续展示。
      vehicleLocation = null;
      locationMapData = null;
      nearbyStations = <Map<String, dynamic>>[];
      weather = null;
      locationTitle = null;
      locationAddress = null;
      locationRecommend = null;
      locationError = '车辆位置暂时取不到';
    }
  }

  Future<void> _loadLocationAddress(int epoch) async {
    final client = _mapClient;
    final location = vehicleLocation;
    final lat = _asDouble(location?['lat'] ?? location?['latitude']);
    final lng = _asDouble(location?['lng'] ?? location?['longitude']);
    if (client == null || !settings.mapEnabled || lat == null || lng == null) {
      locationTitle = null;
      locationAddress = null;
      locationRecommend = null;
      return;
    }
    try {
      final Map<String, dynamic>? result = await client.reverseGeocode(
        lat,
        lng,
      );
      if (_stale(epoch)) return;
      if (result == null || result['available'] != true) {
        locationTitle = null;
        locationAddress = null;
        locationRecommend = null;
        return;
      }
      locationTitle = result['title']?.toString();
      locationAddress = result['address']?.toString();
      locationRecommend = result['recommend']?.toString();
    } catch (_) {
      if (_stale(epoch)) return;
      locationTitle = null;
      locationAddress = null;
      locationRecommend = null;
    }
  }

  Future<void> _loadCapabilities(ZeekrClient client, int epoch) async {
    try {
      final Map<String, dynamic> raw = await client.getCapabilities();
      if (_stale(epoch)) return;
      final Object? caps = raw['capabilities'];
      capabilities = caps is Map
          ? Map<String, dynamic>.from(caps)
          : <String, dynamic>{};
      final Object? perms = raw['permissions'];
      permissions = perms is List
          ? <String>[
              for (final Object? p in perms)
                if (p != null) '$p',
            ]
          : <String>[];
      final Object? plan = raw['chargePlan'];
      chargePlan = plan is Map ? Map<String, dynamic>.from(plan) : null;
      // 与官方 cacheCapability 一致：单次拉取缺失时保留本会话已知的非空缓存。
      if (raw['acControlTypeSupported'] != null) {
        acControlTypeSupported = raw['acControlTypeSupported'].toString();
      }
      if (raw['displayVersion'] is String) {
        displayVersion = raw['displayVersion'] as String;
      }
      if (raw['appinnerCode'] != null) {
        appinnerCode = raw['appinnerCode'].toString();
      }
      if (raw['modelCode'] != null) {
        modelCode = raw['modelCode'].toString();
      }
    } catch (_) {
      if (_stale(epoch)) return;
      // 失败不再沿用旧能力集，避免权限/能力与新一轮车况不一致。
      capabilities = <String, dynamic>{};
      permissions = <String>[];
      chargePlan = null;
    }
  }

  Future<void> _loadNearbyStations(ZeekrClient client, int epoch) async {
    if (!settings.mapEnabled) {
      nearbyStations = <Map<String, dynamic>>[];
      return;
    }
    final Map<String, dynamic>? location = vehicleLocation;
    final double? lat = _asDouble(location?['lat'] ?? location?['latitude']);
    final double? lng = _asDouble(location?['lng'] ?? location?['longitude']);
    if (lat == null || lng == null) {
      nearbyStations = <Map<String, dynamic>>[];
      locationError = '车辆位置不可用，附近充电站暂不展示';
      return;
    }
    try {
      final List<Map<String, dynamic>> stations = await client
          .getNearbyStations(lat, lng);
      if (_stale(epoch)) return;
      final prepared = _withDistance(stations, lat, lng);
      if (!client.isMock && prepared.isNotEmpty) {
        await _enrichStations(prepared);
        if (_stale(epoch)) return;
      }
      nearbyStations = prepared;
      locationError = null;
    } catch (_) {
      if (_stale(epoch)) return;
      nearbyStations = <Map<String, dynamic>>[];
      locationError = '附近充电站暂不可用';
    }
  }

  bool _phoneLocating = false;
  bool get phoneLocating => _phoneLocating;

  /// 用户点「重新定位」时显式请求一次手机定位（百米级、15s 超时），再按手机坐标拉附近站。
  ///
  /// 平时 [refresh] 仍走 [_loadNearbyStations] 的车位置口径、不弹权限；只有这里会主动
  /// 请求定位权限。拒绝/受限/超时/平台异常时回退车位置查附近站；车位置也缺失则保留
  /// 空态与可读原因，不崩溃也不编造坐标。
  Future<void> relocateNearbyStations() async {
    if (_disposed || _phoneLocating) return;
    if (!settings.mapEnabled) {
      nearbyStations = <Map<String, dynamic>>[];
      locationError = '地图开关已关闭，附近充电站暂不展示';
      notifyListeners();
      return;
    }

    _phoneLocating = true;
    locationError = '正在获取手机位置…';
    notifyListeners();
    final int epoch = _epoch;
    final ZeekrClient client = activeClient;
    try {
      PhoneLocationResult phone;
      try {
        phone = await _phoneLocationLoader();
      } catch (_) {
        phone = const PhoneLocationResult.failure(PhoneLocationFailure.failed);
      }
      if (_disposed || epoch != _epoch) return;

      final double? phoneLat = phone.lat;
      final double? phoneLng = phone.lng;
      if (phone.isSuccess && phoneLat != null && phoneLng != null) {
        try {
          final List<Map<String, dynamic>> stations = await client
              .getNearbyStations(phoneLat, phoneLng);
          if (_disposed || epoch != _epoch) return;
          final prepared = _withDistance(stations, phoneLat, phoneLng);
          if (!client.isMock && prepared.isNotEmpty) {
            await _enrichStations(prepared);
            if (_disposed || epoch != _epoch) return;
          }
          nearbyStations = prepared;
          locationError = prepared.isEmpty ? '当前手机位置附近暂无充电站' : null;
        } catch (_) {
          if (_disposed || epoch != _epoch) return;
          nearbyStations = <Map<String, dynamic>>[];
          locationError = '附近充电站暂不可用';
        }
      } else {
        // 定位被拒/超时等：优先回退车位置口径重新查一次。
        await _loadNearbyStations(client, epoch);
        if (_disposed || epoch != _epoch) return;
        if (!settings.mapEnabled) {
          locationError = null;
        } else if (nearbyStations.isEmpty && _vehicleLatLng() == null) {
          locationError = '${phone.message}，且车辆位置不可用';
          nearbyStations = <Map<String, dynamic>>[];
        }
      }
    } finally {
      _phoneLocating = false;
      if (!_disposed) notifyListeners();
    }
  }

  (double, double)? _vehicleLatLng() {
    final Map<String, dynamic>? location = vehicleLocation;
    final double? lat = _asDouble(location?['lat'] ?? location?['latitude']);
    final double? lng = _asDouble(location?['lng'] ?? location?['longitude']);
    if (lat == null || lng == null) return null;
    return (lat, lng);
  }

  /// 附近站：气泡接口没有距离，自己按当前位置算并排序，再取最近的展示。
  List<Map<String, dynamic>> _withDistance(
    List<Map<String, dynamic>> stations,
    double lat,
    double lng,
  ) {
    final rows = <Map<String, dynamic>>[];
    for (final raw in stations) {
      final row = Map<String, dynamic>.from(raw);
      final sLat = _asDouble(row['lat']);
      final sLng = _asDouble(row['lng']);
      if (sLat != null && sLng != null) {
        row['distanceKm'] = _haversineKm(lat, lng, sLat, sLng);
      }
      rows.add(row);
    }
    rows.sort((a, b) {
      final da = _asDouble(a['distanceKm']) ?? double.infinity;
      final db = _asDouble(b['distanceKm']) ?? double.infinity;
      return da.compareTo(db);
    });
    return rows;
  }

  bool _enrichingStations = false;

  /// 给指定站点补站名/地址/评分/电价（浩汉只收 stationId，不传坐标）。
  ///
  /// 与 Python 服务端同口径：单站失败静默跳过（列表仍可用，只是缺名称与价格）；
  /// 并发限 6，避免触发第三方风控。首屏只补前 10 个 + 最近自营站，展开列表
  /// 滚动到底时由 [enrichNearbyStationsPage] 按页补，不一次打 174 个详情请求。
  Future<void> _enrichStations(List<Map<String, dynamic>> stations) async {
    if (_enrichingStations || stations.isEmpty) return;
    _enrichingStations = true;
    try {
      await _enrichStationsNow(stations);
    } finally {
      _enrichingStations = false;
    }
  }

  /// 展开列表分页取价入口（只补尚未尝试过的站点）。
  Future<void> enrichNearbyStationsPage(
    List<Map<String, dynamic>> stations,
  ) async {
    final pending = stations
        .where((s) => s['detailAttempted'] != true)
        .toList(growable: false);
    if (pending.isEmpty) return;
    await _enrichStations(pending);
    notifyListeners();
  }

  Future<void> _enrichStationsNow(List<Map<String, dynamic>> stations) async {
    final haohan = _haohan ??= HaohanClient(
      host: config.haohanHost,
      channelId: config.haohanChannelId,
    );
    const batchSize = 6;
    final targets = stations.take(10).toList();
    // Swift 的「最近自营」推荐位跨页取：首屏 10 个里经常一个自营都没有，
    // 所以把 10 名之外的最近自营站也一起补详情。
    for (final s in stations.skip(10)) {
      if (s['selfOperate'] == true) {
        targets.add(s);
        break;
      }
    }
    for (var i = 0; i < targets.length; i += batchSize) {
      final batch = targets.skip(i).take(batchSize);
      await Future.wait(
        batch.map((station) async {
          final id = '${station['stationId'] ?? ''}';
          if (id.isEmpty) {
            station['detailAttempted'] = true;
            return;
          }
          final Map<String, dynamic>? detail;
          try {
            detail = await haohan.getStationDetail(id);
          } catch (_) {
            station['detailAttempted'] = true;
            return;
          }
          station['detailAttempted'] = true;
          if (detail == null) return;
          final info = mapHaohanStationInfo(detail);
          final name = '${info['name'] ?? ''}';
          if (name.isNotEmpty) station['name'] = name;
          final address = '${info['address'] ?? ''}';
          if (address.isNotEmpty) station['address'] = address;
          if (info['score'] != null) station['score'] = info['score'];
          final tags = info['tags'];
          if (tags is List && tags.isNotEmpty) station['tags'] = tags;
          station['price'] = mapHaohanPrice(detail);
        }),
      );
    }
  }

  static double _haversineKm(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const earthRadius = 6371.0;
    double rad(double d) => d * 3.141592653589793 / 180;
    final phi1 = rad(lat1);
    final phi2 = rad(lat2);
    final dPhi = rad(lat2 - lat1);
    final dLambda = rad(lng2 - lng1);
    final a =
        math.pow(math.sin(dPhi / 2), 2) +
        math.cos(phi1) * math.cos(phi2) * math.pow(math.sin(dLambda / 2), 2);
    final km = 2 * earthRadius * math.asin(math.sqrt(a.toDouble()));
    return double.tryParse(km.toStringAsFixed(2)) ?? km;
  }

  Future<void> _loadWeather(int epoch) async {
    final loader = _weatherLoader;
    final Map<String, dynamic>? location = vehicleLocation;
    final double? lat = _asDouble(location?['lat'] ?? location?['latitude']);
    final double? lng = _asDouble(location?['lng'] ?? location?['longitude']);
    if (!settings.mapEnabled || loader == null || lat == null || lng == null) {
      weather = null;
      return;
    }
    try {
      final Map<String, dynamic>? value = await loader(lat, lng);
      if (_stale(epoch)) return;
      weather = value;
    } catch (_) {
      if (_stale(epoch)) return;
      weather = null;
    }
  }

  /// 只读拉取名下车辆配置并提取外观车漆 + 轮毂编码（`getConfigByVin`，非车控、不唤醒车）。
  ///
  /// 每次接入/登录会话最多拉取一次，常规轮询不重复打订单接口；子账号权限不足、
  /// 网络异常或解析失败时静默保留本地缓存配置，不影响车况页主流程。
  Future<void> _loadVehicleStyling(ZeekrClient client, int epoch) async {
    if (_stylingFetchedThisSession || _stylingLoading) return;
    _stylingLoading = true;
    try {
      final List<Map<String, dynamic>> configs = await client
          .getVehicleConfigByVin();
      if (_stale(epoch)) return;
      _stylingFetchedThisSession = true;
      for (final Map<String, dynamic> item in configs) {
        final String? paint = extractVehicle00126PaintCode(item);
        final String? hub = extractVehicle00126HubCode(item);
        if (paint != null) {
          _livePaintCode = paint;
          await settings.setPaintCode(paint);
        }
        if (hub != null) {
          _liveHubCode = hub;
          await settings.setHubCode(hub);
        }
        if (paint != null || hub != null) break;
      }
    } catch (_) {
      // 外观配置属于附加信息，失败时沿用缓存，不触发整页离线降级。
    } finally {
      _stylingLoading = false;
    }
  }

  static double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  /// 失败降级：保留旧数据 + StaleBanner；没有旧数据才用 mock 兜底；
  /// 首次回落提示一次（pendingDataSourceNotice）。
  Future<void> _fallback(
    String rawError, {
    required ZeekrClient client,
    required bool mockMode,
    required int epoch,
  }) async {
    if (_stale(epoch)) return;
    errorMessage = kStaleNotice;
    dataMode = mockMode ? V2DataSource.mock : V2DataSource.offline;
    if (!mockMode && !_noticeShown) {
      pendingDataSourceNotice = fallbackNotice(redactText(rawError));
      _noticeShown = true;
    }
    if (!hasCachedData && !mockMode) {
      try {
        final Map<String, dynamic> status = await _mock.getVehicleStatus();
        if (_stale(epoch)) return;
        _applyStatus(status);
        await _loadCapabilities(_mock, epoch);
        if (_stale(epoch)) return;
        await _loadNearbyStations(_mock, epoch);
        if (_stale(epoch)) return;
        await _loadWeather(epoch);
      } catch (_) {
        // mock 也不该失败；真失败就留空态，不编造数字。
      }
    }
    if (_stale(epoch)) return;
    notifyListeners();
  }

  void _enterNeedsLogin() {
    _stylingFetchedThisSession = false;
    _livePaintCode = null;
    _liveHubCode = null;
    needsLogin = true;
    dataMode = V2DataSource.needsLogin;
    _clearSensitiveData();
    errorMessage = kNeedsLoginNotice;
    pendingDataSourceNotice = null;
    isLoading = false;
    notifyListeners();
  }

  void _clearSensitiveData() {
    vehicleStatus = null;
    capabilities = <String, dynamic>{};
    acControlTypeSupported = null;
    displayVersion = null;
    appinnerCode = null;
    modelCode = null;
    permissions = <String>[];
    chargePlan = null;
    vehicleLocation = null;
    locationMapData = null;
    locationError = null;
    locationTitle = null;
    locationAddress = null;
    locationRecommend = null;
    weather = null;
    nearbyStations = <Map<String, dynamic>>[];
    lastRefresh = null;
    hasCachedData = false;
  }

  // MARK: - Toast

  void showToast(String text) {
    if (_disposed) return;
    toast = text;
    notifyListeners();
  }

  void clearToast() {
    if (toast == null) return;
    toast = null;
    notifyListeners();
  }

  /// 消费一次回落提示（UI 弹一次后调用）。
  void consumeDataSourceNotice() {
    if (pendingDataSourceNotice == null) return;
    pendingDataSourceNotice = null;
    notifyListeners();
  }

  /// 地址变更后由调用方重置提示状态，让新地址可以重新提示一次
  ///（`SettingsView.swift:156` → `AppStore.swift:445-448`）。
  void resetFallbackNotification() {
    _noticeShown = false;
  }

  // MARK: - 登录

  ZeekrClient get _authClient => _live ?? _mock;

  /// 当前生效的数据源客户端（mock 或真链路），供 P5 各业务页只读拉取列表类数据。
  ZeekrClient get activeClient => usesMockClient ? _mock : _live!;

  /// 远程车控：客户端总开关 → 构建期服务端锁 → 真链路只放行官方指令。
  ///
  /// 支持把白名单 [params]（如空调 `temp`/`duration`、座椅 `level`）透传给客户端；
  /// 空调指令未显式指定 `mode` 时按官方 `isSupportedZAF` 自动选 `zaf`/`rce`。
  /// live 下发返回 `sessionId` 时按官方流程有界轮询 `getCommandResult`，
  /// 返回最终结果 Map（`success` / `status` / `message` / `sessionId`），不吞错误。
  Future<Map<String, dynamic>> sendCommand(
    String command, {
    Map<String, dynamic>? params,
  }) async {
    if (!settings.commandsEnabled) {
      return {'success': false, 'message': '请先在设置中开启远程车控'};
    }
    if (!usesMockClient && !config.allowCommands) {
      return {'success': false, 'message': '服务端未开启远程车控（ALLOW_COMMANDS=false）'};
    }
    if (!usesMockClient && !isVerifiedCommand(command)) {
      return {'success': false, 'message': '该指令不属于官方远程车控接口，未开放下发'};
    }
    if (_disposed) return {'success': false, 'message': '应用已退出'};

    final int epoch = _epoch;
    final ZeekrClient client = activeClient;
    final Map<String, dynamic>? effectiveParams = _effectiveCommandParams(
      command,
      params,
    );
    try {
      Map<String, dynamic> result = await client.sendCommand(
        command,
        params: effectiveParams,
      );
      if (_disposed || epoch != _epoch) return result;

      final Object? sessionObj = result['sessionId'] ?? result['commandId'];
      final String sessionId = sessionObj?.toString() ?? '';
      final bool shouldPoll =
          !usesMockClient && result['success'] == true && sessionId.isNotEmpty;
      if (shouldPoll) {
        result = await _pollCommandResult(
          client,
          command,
          sessionId,
          result,
          epoch,
        );
      }
      if (_disposed || epoch != _epoch) return result;
      // 车端确认成功（或未走轮询的旧式成功返回）后刷新车况同步状态。
      if (result['success'] == true || result['status'] == 'failed') {
        await refresh(reason: 'command');
      }
      return result;
    } catch (e) {
      return {'success': false, 'message': redactText(e.toString())};
    }
  }

  Map<String, dynamic>? _effectiveCommandParams(
    String command,
    Map<String, dynamic>? params,
  ) {
    if (command != 'climateOn' && command != 'climateOff') return params;
    if (params != null && params['mode'] != null) return params;
    return <String, dynamic>{...?params, 'mode': _climateMode()};
  }

  String _climateMode() {
    final zaf = isSupportedZafMode(
      acControlTypeSupported: acControlTypeSupported,
      appinnerCode: appinnerCode ?? vehicleStatus?['appinnerCode']?.toString(),
      modelCode: modelCode ?? vehicleStatus?['modelCode']?.toString(),
      displayVersion:
          displayVersion ?? vehicleStatus?['displayVersion']?.toString(),
    );
    return zaf ? 'zaf' : 'rce';
  }

  Future<Map<String, dynamic>> _pollCommandResult(
    ZeekrClient client,
    String command,
    String sessionId,
    Map<String, dynamic> submitResult,
    int epoch,
  ) async {
    final stopwatch = Stopwatch()..start();
    final interval = commandPollInterval.inMilliseconds < 1
        ? const Duration(milliseconds: 1)
        : commandPollInterval;
    while (true) {
      if (_disposed || epoch != _epoch) {
        return <String, dynamic>{
          ...submitResult,
          'success': false,
          'message': '操作已取消，停止确认车端执行结果',
        };
      }

      Map<String, dynamic> query;
      try {
        query = await client.getCommandResult(sessionId);
      } catch (_) {
        query = const <String, dynamic>{'status': 'pending'};
      }
      if (_disposed || epoch != _epoch) {
        return <String, dynamic>{
          ...submitResult,
          'success': false,
          'message': '操作已取消，停止确认车端执行结果',
        };
      }

      final String status = query['status']?.toString() ?? 'pending';
      String? desc;
      final raw = query['raw'];
      if (raw is Map && raw['data'] is Map) {
        final d = (raw['data'] as Map)['description'];
        if (d is String && d.isNotEmpty) desc = d;
      }
      if (desc == null) {
        final m = query['message']?.toString();
        if (m != null &&
            m.isNotEmpty &&
            m != '已查询车端执行结果' &&
            m != '查询执行结果失败，暂无法确认') {
          desc = m;
        }
      }

      if (status == 'done') {
        return <String, dynamic>{
          ...submitResult,
          'success': true,
          'status': 'done',
          'message': desc ?? '指令已执行完成',
        };
      }
      if (status == 'failed') {
        return <String, dynamic>{
          ...submitResult,
          'success': false,
          'status': 'failed',
          'message': desc ?? '车端执行失败',
        };
      }
      if (stopwatch.elapsed >= commandPollTimeout) {
        return <String, dynamic>{
          ...submitResult,
          'success': false,
          'status': 'pending',
          'timeout': true,
          'message': '指令已提交，暂未确认车端执行结果（可稍后在车况页查看）',
        };
      }
      final remaining = commandPollTimeout - stopwatch.elapsed;
      await Future<void>.delayed(remaining < interval ? remaining : interval);
    }
  }

  /// 首页/控制页「空调」开关按钮：按车况中的空调实时状态决定开或关。
  ///
  /// 若空调状态超过官方 10 分钟超时阈值（或从未刷新），先拉一次最新车况再判断方向；
  /// 下发前通过 toast 明示本次目标动作，避免 stale 状态导致开/关反向。
  Future<Map<String, dynamic>> toggleClimate() async {
    if (!settings.commandsEnabled) {
      return {'success': false, 'message': '请先在设置中开启远程车控'};
    }
    if (!usesMockClient && !config.allowCommands) {
      return {'success': false, 'message': '服务端未开启远程车控（ALLOW_COMMANDS=false）'};
    }
    if (_disposed) return {'success': false, 'message': '应用已退出'};

    final int epoch = _epoch;
    if (!usesMockClient && _isClimateStateStale()) {
      await refresh(reason: 'climate-state-precheck');
      if (_disposed || epoch != _epoch) {
        return {'success': false, 'message': '操作已取消'};
      }
    }

    final bool isOn = vehicleStatus?['climateOn'] == true;
    final String target = isOn ? 'climateOff' : 'climateOn';
    final String actionLabel = isOn ? '关闭空调' : '开启空调';
    showToast('正在发送：$actionLabel');
    final Map<String, dynamic> result = await sendCommand(target);
    if (!_disposed) {
      final String msg = result['message']?.toString() ?? '';
      if (result['success'] == true) {
        showToast(msg.isEmpty ? '$actionLabel已提交' : '$actionLabel：$msg');
      }
    }
    return result;
  }

  bool _isClimateStateStale() {
    final Object? raw = vehicleStatus?['climateUpdateTime'];
    final double? ts = raw is num ? raw.toDouble() : double.tryParse('$raw');
    if (ts != null && ts > 0) {
      final nowMs = _clock().millisecondsSinceEpoch;
      final tsMs = ts < 1e11 ? ts * 1000 : ts;
      return nowMs - tsMs > const Duration(minutes: 10).inMilliseconds;
    }
    final refreshed = lastRefresh;
    if (refreshed == null) return true;
    return _clock().difference(refreshed) > const Duration(minutes: 10);
  }

  Future<Map<String, dynamic>> sendSmsCode(String phone) =>
      _authClient.sendSmsCode(phone);

  Future<Map<String, dynamic>> verifySmsCode(String phone, String code) async {
    final Map<String, dynamic> result = await _authClient.verifySmsCode(
      phone,
      code,
    );
    if (result['success'] == true) {
      // 登录态切换：丢弃登录前发起的刷新结果，再强制走一轮新刷新。
      _invalidateInFlight();
      _stylingFetchedThisSession = false;
      _livePaintCode = null;
      _liveHubCode = null;
      needsLogin = false;
      await refresh(reason: 'login');
    }
    return result;
  }

  Future<void> logout() async {
    // 先废止在途刷新并停轮询，再清本地状态；旧响应回来会因 epoch 不符丢弃。
    _invalidateInFlight();
    _reloginAttempted = false;
    _stylingFetchedThisSession = false;
    _livePaintCode = null;
    _liveHubCode = null;
    stopPolling();
    try {
      await _authClient.logout();
    } catch (_) {
      // 远端登出失败也必须完成本地清理，不能把用户留在已登录界面。
    }
    if (_disposed) return;
    _clearSensitiveData();
    pendingDataSourceNotice = null;
    toast = null;
    _noticeShown = false;
    needsLogin = !usesMockClient;
    dataMode = needsLogin ? V2DataSource.needsLogin : V2DataSource.mock;
    errorMessage = needsLogin ? kNeedsLoginNotice : null;
    isLoading = false;
    notifyListeners();
  }

  /// 设置变更后由宿主调用：地图开关、模拟偏好都可能改变数据源与轮询状态，
  /// 必须重新刷新并让轮询器与当前 `usesMockClient`/生命周期保持一致。
  Future<void> handleSettingsChanged() async {
    if (_disposed) return;
    if (!settings.mapEnabled) {
      nearbyStations = <Map<String, dynamic>>[];
      weather = null;
      if (vehicleLocation != null) locationError = null;
    }
    if (usesMockClient) {
      stopPolling();
    } else if (PollPolicy.shouldRun(_lifecycle)) {
      startPolling();
    }
    notifyListeners();
    // 设置可能把数据源从 live 切到 mock（或反过来）；正在路上的旧刷新
    // 可能仍按旧设置执行，必须作废并用新设置重来一轮，不能简单复用。
    _invalidateInFlight();
    await refresh(reason: 'settings');
  }

  // MARK: - 轮询与生命周期

  Timer? _timer;
  bool _pollCharging = false;
  AppLifecycleState _lifecycle = AppLifecycleState.resumed;
  bool _wasBackgrounded = false;
  AppLifecycleState get lifecycle => _lifecycle;
  bool get polling => _timer != null;

  void startPolling() {
    if (_disposed) return;
    if (_timer != null || !PollPolicy.shouldRun(_lifecycle)) return;
    // Swift: mock 模式不启动（省电，也避免重复赋值同一份演示数据）。
    if (usesMockClient) return;
    final Duration interval = PollPolicy.interval(
      isCharging: isCharging,
      idle: config.pollIntervalIdle,
      charging: config.pollIntervalCharging,
    );
    _pollCharging = isCharging;
    _timer = Timer.periodic(interval, (_) => refresh(reason: 'poll'));
    notifyListeners();
  }

  void stopPolling() {
    if (_timer == null) return;
    _timer!.cancel();
    _timer = null;
    notifyListeners();
  }

  /// 充电状态变化要重建定时器（60s ↔ 300s）。
  void _rescheduleIfNeeded() {
    if (_timer == null) return;
    stopPolling();
    startPolling();
  }

  void handleAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    final AppLifecycleState previous = _lifecycle;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _wasBackgrounded = true;
    }
    _lifecycle = state;

    if (state == AppLifecycleState.resumed) {
      final bool fromBackground = _wasBackgrounded;
      _wasBackgrounded = false;
      // 真实序列是 paused→hidden→inactive→resumed；中间 inactive 不能把
      // 定时器停掉，回来时靠 _wasBackgrounded 补刷并确保定时器存在。
      if (fromBackground ||
          PollPolicy.shouldRefreshImmediately(previous, state)) {
        startPolling();
        refresh(reason: 'resume');
      } else {
        startPolling(); // 可能在后台被停过，直接确保恢复
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      stopPolling();
    }
    // inactive 保持定时器；它只是短暂失焦（通知中心/来电）。
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
    // 只在充电态翻转时重建定时器；每次 notify 都重建会让轮询永远走不到触发点。
    final bool charging = isCharging;
    if (_timer != null && charging != _pollCharging) {
      _pollCharging = charging;
      _rescheduleIfNeeded();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _epoch++;
    _refreshing = null;
    _timer?.cancel();
    _timer = null;
    _haohan?.close();
    _haohan = null;
    super.dispose();
  }
}

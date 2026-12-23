import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:material_ui/material_ui.dart' show AppLifecycleState;
import 'package:zeekr_core/app_state.dart';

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
  }) : _mock = mockClient,
       _live = liveClient,
       _mapClient = mapClient,
       _haohan = haohanClient,
       _weatherLoader = weatherLoader ?? mapClient?.weather,
       _clock = clock ?? DateTime.now;

  final AppConfig config;
  final SettingsStore settings;
  final ZeekrClient _mock;
  ZeekrClient? _live;
  final TencentMapClient? _mapClient;
  HaohanClient? _haohan;
  final Future<Map<String, dynamic>?> Function(double lat, double lng)?
  _weatherLoader;
  final DateTime Function() _clock;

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

  /// 远程车控：客户端总开关 → 构建期服务端锁 → 真链路只放行已验证指令。
  /// 返回原始结果 Map（`success` / `message` / `commandId`），不吞错误。
  Future<Map<String, dynamic>> sendCommand(String command) async {
    if (!settings.commandsEnabled) {
      return {'success': false, 'message': '请先在设置中开启远程车控'};
    }
    if (!usesMockClient && !config.allowCommands) {
      return {'success': false, 'message': '服务端未开启远程车控（ALLOW_COMMANDS=false）'};
    }
    if (!usesMockClient && !isVerifiedCommand(command)) {
      return {'success': false, 'message': '该指令尚未完成实车验证，未开放下发'};
    }
    if (_disposed) return {'success': false, 'message': '应用已退出'};
    try {
      final Map<String, dynamic> result = await activeClient.sendCommand(
        command,
      );
      if (_disposed) return result;
      if (result['success'] == true) {
        await refresh(reason: 'command');
      }
      return result;
    } catch (e) {
      return {'success': false, 'message': redactText(e.toString())};
    }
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
      needsLogin = false;
      await refresh(reason: 'login');
    }
    return result;
  }

  Future<void> logout() async {
    // 先废止在途刷新并停轮询，再清本地状态；旧响应回来会因 epoch 不符丢弃。
    _invalidateInFlight();
    _reloginAttempted = false;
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

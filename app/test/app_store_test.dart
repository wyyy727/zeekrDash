import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:zeekr_core/app_state.dart';
import 'package:zeekr_dash/services/phone_location_service.dart';
import 'package:zeekr_dash/state/app_store.dart';
import 'package:zeekr_dash/state/data_source.dart';
import 'package:zeekr_dash/state/settings_store.dart';
import 'package:zeekr_dash/widgets/pill.dart';

class _FakeClient implements ZeekrClient {
  _FakeClient({this.live = false, this.status, this.error});

  final bool live;
  Map<String, dynamic>? status;
  Object? error;
  Object? capabilitiesError;
  Object? nearbyError;
  final List<(double, double)> nearbyQueries = <(double, double)>[];
  Completer<Map<String, dynamic>>? pendingStatus;
  bool authenticated = true;
  bool smsSent = false;
  bool loggedOut = false;
  int statusCalls = 0;
  Map<String, dynamic>? capabilitiesExtra;
  Map<String, dynamic> sendResult = const <String, dynamic>{};
  final List<Map<String, dynamic>> commandResultQueue =
      <Map<String, dynamic>>[];
  final List<String> sentCommands = <String>[];
  final List<Map<String, dynamic>?> sentParams = <Map<String, dynamic>?>[];
  final List<String> resultIds = <String>[];

  Map<String, dynamic> get _defaultStatus => <String, dynamic>{
    'soc': 68,
    'rangeKm': 510,
    'odometerKm': 8642,
    'interiorTemp': 23.5,
    'exteriorTemp': 22,
    'latitude': 31.23,
    'longitude': 121.47,
    'lastUpdateTs': 1761000000000,
  };

  @override
  bool get isMock => !live;

  @override
  Future<bool> isAuthenticated() async => authenticated;

  @override
  Future<Map<String, dynamic>> getVehicleStatus([String? vin]) async {
    statusCalls++;
    final Completer<Map<String, dynamic>>? pending = pendingStatus;
    if (pending != null) return pending.future;
    if (error != null) throw error!;
    return status ?? _defaultStatus;
  }

  @override
  Future<Map<String, dynamic>> getCapabilities({String? vin}) async {
    if (capabilitiesError != null) throw capabilitiesError!;
    return <String, dynamic>{
      'capabilities': <String, dynamic>{'lock': true},
      'permissions': <String>['lock', 'climate'],
      'chargePlan': <String, dynamic>{'limit': 90},
      ...?capabilitiesExtra,
    };
  }

  @override
  Future<List<Map<String, dynamic>>> getNearbyStations(
    double lat,
    double lng, {
    int zoom = 13,
  }) async {
    nearbyQueries.add((lat, lng));
    if (nearbyError != null) throw nearbyError!;
    return <Map<String, dynamic>>[
      <String, dynamic>{'name': '演示站', 'lat': lat, 'lng': lng},
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> getVehicleConfigByVin({
    String? vin,
    List<String>? vins,
  }) async {
    return <Map<String, dynamic>>[];
  }

  @override
  Future<Map<String, dynamic>> sendSmsCode(String phone) async {
    smsSent = true;
    return <String, dynamic>{'success': true};
  }

  @override
  Future<Map<String, dynamic>> verifySmsCode(String phone, String code) async =>
      <String, dynamic>{'success': true};

  @override
  Future<void> logout() async {
    loggedOut = true;
  }

  @override
  Future<void> close() async {}

  @override
  Future<List<Map<String, dynamic>>> listVehicles() async =>
      <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> getTrips({
    String? vin,
    int days = 30,
  }) async => <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> getDailyEnergy({
    String? vin,
    int days = 30,
    String scope = 'window',
    String? yearMonth,
    int? startMs,
    int? endMs,
  }) async => <String, dynamic>{};

  @override
  Future<Map<String, dynamic>> getMonthEnergy(
    String yearMonth, {
    String? vin,
  }) async => <String, dynamic>{};

  @override
  Future<Map<String, dynamic>> getEnergyMonths({String? vin}) async =>
      <String, dynamic>{};

  @override
  Future<List<Map<String, dynamic>>> getEnergyTrend({
    String? vin,
    int days = 30,
  }) async => <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> getChargeSessions({String? vin}) async =>
      <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> sendCommand(
    String command, {
    Map<String, dynamic>? params,
    String? vin,
  }) async {
    sentCommands.add(command);
    sentParams.add(params == null ? null : Map<String, dynamic>.from(params));
    return sendResult;
  }

  @override
  Future<Map<String, dynamic>> getCommandResult(
    String commandId, {
    String? vin,
  }) async {
    resultIds.add(commandId);
    if (commandResultQueue.isEmpty) {
      return <String, dynamic>{'status': 'pending'};
    }
    if (commandResultQueue.length == 1) return commandResultQueue.first;
    return commandResultQueue.removeAt(0);
  }
}

const AppConfig _configured = AppConfig(
  hmacAccessKey: 'dummy-access',
  hmacSecretKey: 'dummy-secret',
  passwordPublicKey: 'dummy-public-key',
  prodSecret: 'dummy-prod-secret',
  vinKey: 'dummy-vin-key',
  vinIv: 'dummy-vin-iv',
);

const AppConfig _configuredAllow = AppConfig(
  hmacAccessKey: 'dummy-access',
  hmacSecretKey: 'dummy-secret',
  passwordPublicKey: 'dummy-public-key',
  prodSecret: 'dummy-prod-secret',
  vinKey: 'dummy-vin-key',
  vinIv: 'dummy-vin-iv',
  allowCommands: true,
);

AppStore _store({
  required AppConfig config,
  required _FakeClient mock,
  _FakeClient? live,
  SettingsStore? settings,
  DateTime Function()? clock,
  Duration commandPollInterval = const Duration(milliseconds: 2),
  Duration commandPollTimeout = const Duration(seconds: 2),
  Future<Map<String, dynamic>?> Function(double lat, double lng)? weatherLoader,
  PhoneLocationLoader? phoneLocationLoader,
}) => AppStore(
  config: config,
  settings: settings ?? SettingsStore(storage: MemorySettingsStorage()),
  mockClient: mock,
  liveClient: live,
  weatherLoader: weatherLoader,
  phoneLocationLoader: phoneLocationLoader,
  clock: clock ?? () => DateTime(2026, 12, 23, 11),
  commandPollInterval: commandPollInterval,
  commandPollTimeout: commandPollTimeout,
);

void main() {
  test('无密钥时启动刷新落到 mock，且不要求登录', () async {
    final AppStore store = _store(
      config: const AppConfig(),
      mock: _FakeClient(),
    );
    await store.refresh(reason: 'startup');

    expect(store.dataMode, V2DataSource.mock);
    expect(store.needsLogin, isFalse);
    expect(store.vehicleStatus?['soc'], 68);
    expect(store.hasCachedData, isTrue);
    expect(store.lastRefresh, isNotNull);
    expect(store.errorMessage, isNull);
    expect(store.isLoading, isFalse);
  });

  test('并发 refresh 复用同一个 Future，不重复发请求', () async {
    final _FakeClient mock = _FakeClient();
    final AppStore store = _store(config: const AppConfig(), mock: mock);
    await Future.wait<void>(<Future<void>>[
      store.refresh(reason: 'startup'),
      store.refresh(reason: 'pull'),
      store.refresh(reason: 'poll'),
    ]);

    expect(mock.statusCalls, 1);
    expect(store.refreshCount, 1);
    expect(store.isLoading, isFalse);
  });

  test('真链路成功：live 态并逐项加载能力集 / 位置 / 附近站', () async {
    final _FakeClient live = _FakeClient(live: true);
    final AppStore store = _store(
      config: _configured,
      mock: _FakeClient(),
      live: live,
    );
    await store.refresh(reason: 'live-attached');

    expect(store.dataMode, V2DataSource.live);
    expect(store.usesMockClient, isFalse);
    expect(store.capabilities['lock'], isTrue);
    expect(store.permissions, <String>['lock', 'climate']);
    expect(store.chargePlan?['limit'], 90);
    expect(store.vehicleLocation?['lat'], 31.23);
    expect(store.nearbyStations, hasLength(1));
    expect(store.locationError, isNull);
    expect(store.showStaleBanner, isFalse);
  });

  test('真链路未登录：进入 needsLogin 并清空敏感字段', () async {
    final _FakeClient live = _FakeClient(live: true)..authenticated = false;
    final AppStore store = _store(
      config: _configured,
      mock: _FakeClient(),
      live: live,
    );
    await store.refresh(reason: 'startup');

    expect(store.needsLogin, isTrue);
    expect(store.dataMode, V2DataSource.needsLogin);
    expect(store.vehicleStatus, isNull);
    expect(store.vehicleLocation, isNull);
    expect(store.lastRefresh, isNull);
    expect(store.hasCachedData, isFalse);
    expect(store.errorMessage, kNeedsLoginNotice);
    expect(live.statusCalls, 0);
  });

  test('079021 挤号：状态层再给一次刷新机会后恢复 live', () async {
    final _FakeClient live = _FakeClient(
      live: true,
      error: const ZeekrAPIError(
        GatewayErrorCodes.loggedInElsewhere,
        '账号在其他设备登录',
      ),
    );
    final AppStore store = _store(
      config: _configured,
      mock: _FakeClient(),
      live: live,
    );
    await store.refresh(reason: 'poll');
    expect(store.dataMode, V2DataSource.offline);

    live.error = null;
    await store.refresh(reason: 'poll');
    expect(store.dataMode, V2DataSource.live);
    expect(store.needsLogin, isFalse);
  });

  test('真链路失败：保留旧缓存 + offline + 回落提示只弹一次', () async {
    final _FakeClient live = _FakeClient(live: true);
    final AppStore store = _store(
      config: _configured,
      mock: _FakeClient(),
      live: live,
    );
    await store.refresh(reason: 'startup');
    final Map<String, dynamic> cached = store.vehicleStatus!;

    live.error = const ZeekrAPIError('079001', '未授权 13800138000');
    await store.refresh(reason: 'poll');

    expect(store.dataMode, V2DataSource.offline);
    expect(store.showStaleBanner, isTrue);
    expect(store.staleBannerText, contains('上次读到的数据'));
    expect(store.errorMessage, kStaleNotice);
    expect(store.vehicleStatus, cached);
    expect(store.pendingDataSourceNotice, isNotNull);
    expect(store.pendingDataSourceNotice, isNot(contains('13800138000')));
    store.consumeDataSourceNotice();

    await store.refresh(reason: 'poll');
    expect(store.pendingDataSourceNotice, isNull);
    store.resetFallbackNotification();
    await store.refresh(reason: 'poll');
    expect(store.pendingDataSourceNotice, isNotNull);
  });

  test('真链路首次就失败且无缓存：用 mock 兜底，不编造数字', () async {
    final _FakeClient live = _FakeClient(
      live: true,
      error: const ZeekrAPIError('079001', '未授权'),
    );
    final AppStore store = _store(
      config: _configured,
      mock: _FakeClient(),
      live: live,
    );
    await store.refresh(reason: 'startup');

    expect(store.dataMode, V2DataSource.offline);
    expect(store.vehicleStatus?['soc'], 68);
    expect(store.hasCachedData, isFalse);
    expect(store.staleBannerText, contains('模拟数据'));
  });

  test('登录成功后刷新；登出清空敏感数据并回到登录态', () async {
    final _FakeClient live = _FakeClient(live: true);
    final AppStore store = _store(
      config: _configured,
      mock: _FakeClient(),
      live: live,
    );
    await store.refresh(reason: 'startup');
    await store.sendSmsCode('13800138000');
    expect(live.smsSent, isTrue);
    final Map<String, dynamic> result = await store.verifySmsCode(
      '13800138000',
      '1234',
    );
    expect(result['success'], isTrue);
    expect(store.dataMode, V2DataSource.live);

    await store.logout();
    expect(live.loggedOut, isTrue);
    expect(store.needsLogin, isTrue);
    expect(store.vehicleStatus, isNull);
    expect(store.dataMode, V2DataSource.needsLogin);
  });

  test('toast 与 notice 的消费语义', () async {
    final AppStore store = _store(
      config: const AppConfig(),
      mock: _FakeClient(),
    );
    store.showToast('已发送');
    expect(store.toast, '已发送');
    store.clearToast();
    expect(store.toast, isNull);
    store.consumeDataSourceNotice();
    expect(store.pendingDataSourceNotice, isNull);
  });

  test('车况缺坐标时只记位置错误，不编造天气或位置', () async {
    final _FakeClient mock = _FakeClient(
      status: <String, dynamic>{'soc': 42, 'rangeKm': 300},
    );
    final AppStore store = _store(config: const AppConfig(), mock: mock);
    await store.refresh(reason: 'startup');

    expect(store.vehicleStatus?['soc'], 42);
    expect(store.vehicleLocation, isNull);
    // 缺坐标时 _applyStatus 先记「位置暂时取不到」，随后 _loadNearbyStations
    // 覆盖为更具体的「附近充电站暂不展示」，两者都不编造坐标。
    expect(store.locationError, '车辆位置不可用，附近充电站暂不展示');
    expect(store.weather, isNull);
    expect(store.nearbyStations, isEmpty);
  });

  test('有密钥但 live 未接入（Web 预览/构造失败）时显示 mock 且标明 mock', () async {
    final _FakeClient mock = _FakeClient();
    final AppStore store = _store(
      config: _configured,
      mock: mock,
      // live 为 null：与 Web 预览、createLiveClient 失败时的状态相同
    );
    await store.refresh(reason: 'startup');
    expect(store.usesMockClient, isTrue);
    // 修复前这里会按「已配置密钥」标成 live，界面把模拟数据当真车数据展示。
    expect(store.dataMode, V2DataSource.mock);
    expect(store.showStaleBanner, isFalse);

    store.reportLiveUnavailable(detail: '真链路客户端初始化失败');
    expect(store.dataMode, V2DataSource.mock);
    expect(store.pendingDataSourceNotice, isNotNull);
  });

  test('登出使在途刷新失效：旧响应回来不上屏', () async {
    final _FakeClient live = _FakeClient(live: true);
    live.pendingStatus = Completer<Map<String, dynamic>>();
    final AppStore store = _store(
      config: _configured,
      mock: _FakeClient(),
      live: live,
    );
    final Future<void> inFlight = store.refresh(reason: 'poll');
    await Future<void>.delayed(Duration.zero);
    expect(live.statusCalls, 1);

    await store.logout();
    expect(store.needsLogin, isTrue);
    expect(store.vehicleStatus, isNull);

    live.pendingStatus!.complete(<String, dynamic>{
      'soc': 99,
      'latitude': 31.0,
      'longitude': 121.0,
    });
    await inFlight;
    // 登出前发起的请求即使成功返回，也不能把敏感状态写回登录页。
    expect(store.vehicleStatus, isNull);
    expect(store.vehicleLocation, isNull);
    expect(store.needsLogin, isTrue);
    expect(store.dataMode, V2DataSource.needsLogin);
  });

  test('生命周期：inactive 不轮询停止；hidden/paused 停止，回前台补刷', () async {
    final _FakeClient live = _FakeClient(live: true);
    final AppStore store = _store(
      config: _configured,
      mock: _FakeClient(),
      live: live,
    );
    await store.refresh(reason: 'startup');
    store.startPolling();
    expect(store.polling, isTrue);

    store.handleAppLifecycleState(AppLifecycleState.inactive);
    expect(store.polling, isTrue);
    store.handleAppLifecycleState(AppLifecycleState.paused);
    expect(store.polling, isFalse);
    store.handleAppLifecycleState(AppLifecycleState.hidden);
    store.handleAppLifecycleState(AppLifecycleState.inactive);
    store.handleAppLifecycleState(AppLifecycleState.resumed);
    await store.refresh(reason: 'await-resume');

    // 1（startup）+1（回前台补刷）：中间 inactive→resumed 不重复刷。
    expect(store.refreshCount, 2);
    expect(store.polling, isTrue);
    store.dispose();
  });

  test('设置切换：关地图清旧站/不拉天气；切 mock 立即改数据源', () async {
    final _FakeClient live = _FakeClient(live: true);
    final SettingsStore settings = SettingsStore(
      storage: MemorySettingsStorage(),
    );
    await settings.load();
    final AppStore store = _store(
      config: _configured,
      mock: _FakeClient(),
      live: live,
      settings: settings,
      weatherLoader: (double lat, double lng) async => <String, dynamic>{
        'temp': 21,
        'text': '晴',
      },
    );
    await store.refresh(reason: 'startup');
    expect(store.nearbyStations, hasLength(1));
    expect(store.weather?['temp'], 21);

    await settings.setMapEnabled(false);
    await store.handleSettingsChanged();
    expect(store.nearbyStations, isEmpty);
    expect(store.weather, isNull);
    expect(store.dataMode, V2DataSource.live);

    await settings.setPreferMock(true);
    await store.handleSettingsChanged();
    expect(store.usesMockClient, isTrue);
    expect(store.dataMode, V2DataSource.mock);
  });

  test('能力集/附近站单项失败：清掉旧值，不把上一轮缓存当本轮结果', () async {
    final _FakeClient live = _FakeClient(live: true);
    final AppStore store = _store(
      config: _configured,
      mock: _FakeClient(),
      live: live,
    );
    await store.refresh(reason: 'startup');
    expect(store.capabilities, isNotEmpty);
    expect(store.nearbyStations, hasLength(1));

    live.capabilitiesError = const ZeekrAPIError('500', 'cap down');
    live.nearbyError = const ZeekrAPIError('500', 'station down');
    await store.refresh(reason: 'poll');
    expect(store.dataMode, V2DataSource.live);
    expect(store.capabilities, isEmpty);
    expect(store.permissions, isEmpty);
    expect(store.chargePlan, isNull);
    expect(store.nearbyStations, isEmpty);
    expect(store.locationError, '附近充电站暂不可用');
    expect(store.vehicleStatus?['soc'], 68);
  });

  group('车控对齐官方：参数透传 / ZAF 选路 / 结果轮询 / 空调方向', () {
    test('params 原样透传，空调按官方 isSupportedZAF 自动补 mode', () async {
      final live = _FakeClient(live: true)
        ..capabilitiesExtra = <String, dynamic>{
          'acControlTypeSupported': '2',
          'displayVersion': '5.3.0',
          'appinnerCode': 'DC1E',
          'modelCode': 'DC1E',
        }
        ..sendResult = const <String, dynamic>{'success': true};
      final settings = SettingsStore(storage: MemorySettingsStorage())
        ..commandsEnabled = true;
      final store = _store(
        config: _configuredAllow,
        mock: _FakeClient(),
        live: live,
        settings: settings,
      );
      await store.refresh(reason: 'startup');
      expect(store.acControlTypeSupported, '2');
      expect(store.displayVersion, '5.3.0');

      // 非空调指令 params 原样透传（不篡改）。
      await store.sendCommand(
        'seatHeat',
        params: {'level': '2', 'duration': 20},
      );
      expect(live.sentCommands.last, 'seatHeat');
      expect(live.sentParams.last, {'level': '2', 'duration': 20});

      // DC1E + OS 5.3 + acControlTypeSupported=2 → ZAF。
      await store.sendCommand('climateOn');
      expect(live.sentParams.last, {'mode': 'zaf'});

      // 显式传 mode 时不覆盖。
      await store.sendCommand('climateOn', params: {'mode': 'rce', 'temp': 24});
      expect(live.sentParams.last, {'mode': 'rce', 'temp': 24});

      // 非 '2' 能力值 → RCE。
      store.acControlTypeSupported = '1';
      await store.sendCommand('climateOn');
      expect(live.sentParams.last, {'mode': 'rce'});

      // DC1E-A2 需 OS >= 6.2。
      store.acControlTypeSupported = '2';
      store.appinnerCode = 'DC1E-A2';
      store.displayVersion = '5.3.0';
      await store.sendCommand('climateOff');
      expect(live.sentParams.last, {'mode': 'rce'});
      store.displayVersion = '6.2.0';
      await store.sendCommand('climateOn');
      expect(live.sentParams.last, {'mode': 'zaf'});

      // 无能力信息时安全回退 RCE。
      store.acControlTypeSupported = null;
      store.appinnerCode = null;
      store.modelCode = null;
      store.displayVersion = null;
      await store.sendCommand('climateOn');
      expect(live.sentParams.last, {'mode': 'rce'});
    });

    test('有 sessionId 时轮询到官方成功描述后刷新车况', () async {
      final live = _FakeClient(live: true)
        ..sendResult = const <String, dynamic>{
          'success': true,
          'sessionId': 'sess-1',
        }
        ..commandResultQueue.addAll([
          <String, dynamic>{'status': 'pending'},
          <String, dynamic>{'status': 'pending'},
          <String, dynamic>{
            'status': 'done',
            'message': '已查询车端执行结果',
            'raw': <String, dynamic>{
              'data': <String, dynamic>{'description': '车门已解锁'},
            },
          },
        ]);
      final settings = SettingsStore(storage: MemorySettingsStorage())
        ..commandsEnabled = true;
      final store = _store(
        config: _configuredAllow,
        mock: _FakeClient(),
        live: live,
        settings: settings,
      );
      await store.refresh(reason: 'startup');
      final beforeStatusCalls = live.statusCalls;

      final result = await store.sendCommand('unlock');
      expect(result['success'], isTrue);
      expect(result['status'], 'done');
      expect(result['message'], '车门已解锁');
      expect(live.resultIds, ['sess-1', 'sess-1', 'sess-1']);
      expect(live.statusCalls, greaterThan(beforeStatusCalls));
    });

    test('轮询到失败或超时时如实返回，不把提交成功当车端成功', () async {
      final live = _FakeClient(live: true)
        ..sendResult = const <String, dynamic>{
          'success': true,
          'sessionId': 'sess-fail',
        }
        ..commandResultQueue.add(<String, dynamic>{
          'status': 'failed',
          'raw': <String, dynamic>{
            'data': <String, dynamic>{'description': '车辆未驻车，无法执行'},
          },
        });
      final settings = SettingsStore(storage: MemorySettingsStorage())
        ..commandsEnabled = true;
      final store = _store(
        config: _configuredAllow,
        mock: _FakeClient(),
        live: live,
        settings: settings,
      );

      final failed = await store.sendCommand('lock');
      expect(failed['success'], isFalse);
      expect(failed['status'], 'failed');
      expect(failed['message'], '车辆未驻车，无法执行');

      // 超时场景：持续 pending → success:false 且 timeout:true。
      live.sendResult = const <String, dynamic>{
        'success': true,
        'sessionId': 'sess-pending',
      };
      live.commandResultQueue
        ..clear()
        ..add(<String, dynamic>{'status': 'pending'});
      final timeoutStore = _store(
        config: _configuredAllow,
        mock: _FakeClient(),
        live: live,
        settings: settings,
        commandPollInterval: const Duration(milliseconds: 4),
        commandPollTimeout: const Duration(milliseconds: 20),
      );
      await timeoutStore.refresh(reason: 'startup');
      final beforeCalls = live.statusCalls;
      final timeout = await timeoutStore.sendCommand('lock');
      expect(timeout['success'], isFalse);
      expect(timeout['status'], 'pending');
      expect(timeout['timeout'], isTrue);
      expect(live.statusCalls, beforeCalls); // 超时未确认终态，不触发额外车况刷新
      expect(live.resultIds.last, 'sess-pending');
    });

    test('轮询期间退出/会话失效时取消确认且不再刷新', () async {
      final live = _FakeClient(live: true)
        ..sendResult = const <String, dynamic>{
          'success': true,
          'sessionId': 'sess-cancel',
        }
        ..commandResultQueue.add(<String, dynamic>{'status': 'pending'});
      final settings = SettingsStore(storage: MemorySettingsStorage())
        ..commandsEnabled = true;
      final store = _store(
        config: _configuredAllow,
        mock: _FakeClient(),
        live: live,
        settings: settings,
        commandPollInterval: const Duration(milliseconds: 20),
        commandPollTimeout: const Duration(seconds: 2),
      );

      final pending = store.sendCommand('lock');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      store.dispose();
      final result = await pending;
      expect(result['success'], isFalse);
      expect(result['message'], contains('已取消'));
      final callsAtCancel = live.resultIds.length;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(live.resultIds, hasLength(callsAtCancel));
    });

    test('toggleClimate 安全闸门未开时 0 下发 0 额外网络请求', () async {
      final live = _FakeClient(live: true);
      final settings = SettingsStore(storage: MemorySettingsStorage());
      final store = _store(
        config: _configuredAllow,
        mock: _FakeClient(),
        live: live,
        settings: settings,
      );
      final r1 = await store.toggleClimate();
      expect(r1['success'], isFalse);
      expect(live.sentCommands, isEmpty);
      expect(live.statusCalls, 0);

      settings.commandsEnabled = true;
      final lockedStore = _store(
        config: _configured, // allowCommands=false
        mock: _FakeClient(),
        live: live,
        settings: settings,
      );
      final r2 = await lockedStore.toggleClimate();
      expect(r2['success'], isFalse);
      expect(live.sentCommands, isEmpty);
      expect(live.statusCalls, 0);
    });

    test('toggleClimate 按最新状态选方向，超时旧数据先刷新防反向', () async {
      final now = DateTime(2026, 12, 23, 11).millisecondsSinceEpoch;
      final settings = SettingsStore(storage: MemorySettingsStorage())
        ..commandsEnabled = true;

      // 1) 新鲜状态且空调已开 → 下发关闭空调。
      final liveOn = _FakeClient(live: true)
        ..status = <String, dynamic>{
          'soc': 68,
          'climateOn': true,
          'climateUpdateTime': now,
        }
        ..sendResult = const <String, dynamic>{'success': true};
      final storeOn = _store(
        config: _configuredAllow,
        mock: _FakeClient(),
        live: liveOn,
        settings: settings,
      );
      await storeOn.refresh(reason: 'startup');
      final offResult = await storeOn.toggleClimate();
      expect(offResult['success'], isTrue);
      expect(liveOn.sentCommands, ['climateOff']);
      expect(storeOn.toast, contains('关闭空调'));

      // 2) 本地缓存的 climateOn=false 已超 10 分钟，服务端真实空调其实是开的：
      // 必须先预检刷新，再发 climateOff，而不是按旧缓存再发 climateOn。
      final staleMs = now - 11 * 60 * 1000;
      final liveStale = _FakeClient(live: true)
        ..status = <String, dynamic>{
          'soc': 68,
          'climateOn': false,
          'climateUpdateTime': staleMs,
        }
        ..sendResult = const <String, dynamic>{'success': true};
      final storeStale = _store(
        config: _configuredAllow,
        mock: _FakeClient(),
        live: liveStale,
        settings: settings,
      );
      await storeStale.refresh(reason: 'startup');
      expect(storeStale.vehicleStatus?['climateOn'], isFalse);
      // 模拟车端最新状态（预检刷新将拉到它）。
      liveStale.status = <String, dynamic>{
        'soc': 68,
        'climateOn': true,
        'climateUpdateTime': now,
      };
      final r = await storeStale.toggleClimate();
      expect(r['success'], isTrue);
      expect(liveStale.sentCommands, ['climateOff']);
      expect(storeStale.toast, contains('关闭空调'));
    });
  });
  group('附近站「重新定位」手机单次定位与降级', () {
    test('平时 refresh 不请求手机定位；手动定位成功按手机坐标拉站', () async {
      final _FakeClient mock = _FakeClient();
      int phoneCalls = 0;
      final AppStore store = _store(
        config: const AppConfig(),
        mock: mock,
        phoneLocationLoader: () async {
          phoneCalls++;
          return const PhoneLocationResult.success(30.0, 120.0);
        },
      );
      addTearDown(store.dispose);
      await store.refresh(reason: 'startup');
      expect(phoneCalls, 0);
      expect(mock.nearbyQueries, contains((31.23, 121.47)));

      await store.relocateNearbyStations();
      expect(phoneCalls, 1);
      expect(mock.nearbyQueries.last, (30.0, 120.0));
      expect(store.nearbyStations, hasLength(1));
      expect(store.nearbyStations.first['distanceKm'], 0.0);
      expect(store.locationError, isNull);
      expect(store.phoneLocating, isFalse);
    });

    for (final PhoneLocationFailure failure in PhoneLocationFailure.values) {
      test('手机定位失败（$failure）有车位置时回退车坐标', () async {
        final _FakeClient mock = _FakeClient();
        final AppStore store = _store(
          config: const AppConfig(),
          mock: mock,
          phoneLocationLoader: () async => PhoneLocationResult.failure(failure),
        );
        addTearDown(store.dispose);
        await store.refresh(reason: 'startup');
        mock.nearbyQueries.clear();

        await store.relocateNearbyStations();
        expect(mock.nearbyQueries, <(double, double)>[(31.23, 121.47)]);
        expect(store.nearbyStations, hasLength(1));
        expect(store.locationError, isNull);
        expect(store.phoneLocating, isFalse);
      });
    }

    test('手机定位失败且无车位置：空态+合并原因文案，不抛异常不编造坐标', () async {
      final _FakeClient mock = _FakeClient()
        ..status = <String, dynamic>{'soc': 68, 'rangeKm': 500};
      final AppStore store = _store(
        config: const AppConfig(),
        mock: mock,
        phoneLocationLoader: () async =>
            const PhoneLocationResult.failure(PhoneLocationFailure.denied),
      );
      addTearDown(store.dispose);
      await store.refresh(reason: 'startup');
      expect(store.vehicleLocation, isNull);

      await store.relocateNearbyStations();
      expect(store.nearbyStations, isEmpty);
      expect(store.locationError, contains('手机定位权限未授权'));
      expect(store.locationError, contains('车辆位置不可用'));
      expect(store.phoneLocating, isFalse);
    });

    test('注入的 loader 意外抛异常也按定位失败回退，不冒泡崩溃', () async {
      final _FakeClient mock = _FakeClient();
      final AppStore store = _store(
        config: const AppConfig(),
        mock: mock,
        phoneLocationLoader: () async => throw StateError('platform boom'),
      );
      addTearDown(store.dispose);
      await store.refresh(reason: 'startup');

      await store.relocateNearbyStations();
      expect(mock.nearbyQueries.last, (31.23, 121.47));
      expect(store.nearbyStations, hasLength(1));
      expect(store.phoneLocating, isFalse);
    });

    test('地图开关关闭时手动定位不请求权限，直接提示地图已关闭', () async {
      final _FakeClient mock = _FakeClient();
      final SettingsStore settings = SettingsStore(
        storage: MemorySettingsStorage(),
      );
      await settings.setMapEnabled(false);
      int phoneCalls = 0;
      final AppStore store = _store(
        config: const AppConfig(),
        mock: mock,
        settings: settings,
        phoneLocationLoader: () async {
          phoneCalls++;
          return const PhoneLocationResult.success(30.0, 120.0);
        },
      );
      addTearDown(store.dispose);
      await store.refresh(reason: 'startup');
      mock.nearbyQueries.clear();

      await store.relocateNearbyStations();
      expect(phoneCalls, 0);
      expect(mock.nearbyQueries, isEmpty);
      expect(store.nearbyStations, isEmpty);
      expect(store.locationError, contains('地图开关已关闭'));
    });

    test('定位进行中重复点击去重，不并发请求两次', () async {
      final _FakeClient mock = _FakeClient();
      final Completer<PhoneLocationResult> gate =
          Completer<PhoneLocationResult>();
      int phoneCalls = 0;
      final AppStore store = _store(
        config: const AppConfig(),
        mock: mock,
        phoneLocationLoader: () {
          phoneCalls++;
          return gate.future;
        },
      );
      addTearDown(store.dispose);
      await store.refresh(reason: 'startup');

      final Future<void> first = store.relocateNearbyStations();
      expect(store.phoneLocating, isTrue);
      final Future<void> second = store.relocateNearbyStations();
      gate.complete(const PhoneLocationResult.success(30.0, 120.0));
      await Future.wait<void>(<Future<void>>[first, second]);
      expect(phoneCalls, 1);
      expect(store.phoneLocating, isFalse);
    });
  });
}

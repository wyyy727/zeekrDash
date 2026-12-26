import 'package:flutter_test/flutter_test.dart';
import 'package:zeekr_core/app_state.dart';
import 'package:zeekr_dash/state/app_store.dart';
import 'package:zeekr_dash/state/settings_store.dart';
import 'package:zeekr_dash/widgets/pill.dart';

const AppConfig _configured = AppConfig(
  hmacAccessKey: 'dummy-access',
  hmacSecretKey: 'dummy-secret',
  passwordPublicKey: 'dummy-public-key',
  prodSecret: 'dummy-prod-secret',
  vinKey: 'dummy-vin-key',
  vinIv: 'dummy-vin-iv',
);

class _StubLiveClient extends MockZeekrClient {
  _StubLiveClient({required this.configs, this.throwOnConfig = false});

  final List<Map<String, dynamic>> configs;
  final bool throwOnConfig;
  int configCalls = 0;

  @override
  bool get isMock => false;

  @override
  Future<bool> isAuthenticated() async => true;

  @override
  Future<List<Map<String, dynamic>>> getVehicleConfigByVin({
    String? vin,
    List<String>? vins,
  }) async {
    configCalls++;
    if (throwOnConfig) throw StateError('sub-account order forbidden');
    return configs;
  }
}

void main() {
  group('真车车漆状态链路（只读 getConfigByVin，不触发车控）', () {
    test('SettingsStore 持久化合法车漆编码并忽略非法值与重复写', () async {
      final MemorySettingsStorage storage = MemorySettingsStorage();
      final SettingsStore first = SettingsStore(storage: storage);
      await first.load();
      expect(first.paintCode, kVehicle00126DefaultPaintCode);

      int notifications = 0;
      first.addListener(() => notifications++);
      await first.setPaintCode('Z001PC064');
      expect(notifications, 1);
      await first.setPaintCode('Z001PC064');
      await first.setPaintCode('NOT_A_PAINT');
      expect(notifications, 1);
      expect(first.paintCode, 'Z001PC064');

      final SettingsStore second = SettingsStore(storage: storage);
      await second.load();
      expect(second.paintCode, 'Z001PC064');
    });

    test('live 会话只拉取一次车漆、提取暗夜紫并落盘，二次刷新不重复请求', () async {
      final MemorySettingsStorage storage = MemorySettingsStorage();
      final SettingsStore settings = SettingsStore(storage: storage);
      await settings.load();
      final _StubLiveClient live = _StubLiveClient(
        configs: <Map<String, dynamic>>[
          <String, dynamic>{
            'productList': <String>['Z001PC023', 'Z001PC064', 'Z001PC068'],
          },
        ],
      );
      final AppStore store = AppStore(
        config: _configured,
        settings: settings,
        mockClient: MockZeekrClient(),
        liveClient: live,
      );
      addTearDown(store.dispose);

      await store.refresh(reason: 'test');
      expect(store.vehicleStatus, isNotNull);
      expect(store.dataMode, V2DataSource.live);
      expect(store.vehiclePaintCode, 'Z001PC064');
      expect(store.vehiclePaint.displayName, '暗夜紫');
      expect(settings.paintCode, 'Z001PC064');
      expect(live.configCalls, 1);

      await store.refresh(reason: 'poll');
      expect(live.configCalls, 1);
      expect(store.vehiclePaintCode, 'Z001PC064');
    });

    test('车漆接口异常不影响车况主数据，并保留本地缓存色', () async {
      final MemorySettingsStorage storage = MemorySettingsStorage(
        <String, String>{SettingsStore.keyPaintCode: 'Z001PC064'},
      );
      final SettingsStore settings = SettingsStore(storage: storage);
      await settings.load();
      final _StubLiveClient live = _StubLiveClient(
        configs: const <Map<String, dynamic>>[],
        throwOnConfig: true,
      );
      final AppStore store = AppStore(
        config: _configured,
        settings: settings,
        mockClient: MockZeekrClient(),
        liveClient: live,
      );
      addTearDown(store.dispose);

      await store.refresh(reason: 'test');
      expect(store.dataMode, V2DataSource.live);
      expect(store.vehicleStatus, isNotNull);
      expect(store.errorMessage, isNull);
      expect(store.vehiclePaintCode, 'Z001PC064');
    });

    test('mock 预览模式不调用 getVehicleConfigByVin，沿用本地缓存车漆', () async {
      final MemorySettingsStorage storage = MemorySettingsStorage(
        <String, String>{SettingsStore.keyPaintCode: 'Z001PC064'},
      );
      final SettingsStore settings = SettingsStore(storage: storage);
      await settings.load();
      final AppStore store = AppStore(
        config: const AppConfig(),
        settings: settings,
        mockClient: MockZeekrClient(),
      );
      addTearDown(store.dispose);

      await store.refresh(reason: 'startup');
      expect(store.usesMockClient, isTrue);
      expect(store.vehiclePaintCode, 'Z001PC064');
      expect(store.vehiclePaint.displayName, '暗夜紫');
    });
  });

  group('真车轮毂状态链路（与车漆共用一次只读 getConfigByVin）', () {
    test('live 拉取同时写入轮毂编码并持久化，local 二次启动可复用', () async {
      final MemorySettingsStorage storage = MemorySettingsStorage();
      final SettingsStore settings = SettingsStore(storage: storage);
      await settings.load();
      final _StubLiveClient live = _StubLiveClient(
        configs: <Map<String, dynamic>>[
          <String, dynamic>{
            'productList': <String>['Z001PC064', 'Z001PC068', 'Z001PC023'],
          },
        ],
      );
      final AppStore store = AppStore(
        config: _configured,
        settings: settings,
        mockClient: MockZeekrClient(),
        liveClient: live,
      );
      addTearDown(store.dispose);

      await store.refresh(reason: 'test');
      expect(store.vehiclePaintCode, 'Z001PC064');
      expect(store.vehicleHubCode, 'Z001PC068');
      expect(store.vehicleHub.tirePrefab, '00126_Tire_21_new');
      expect(settings.hubCode, 'Z001PC068');
      expect(live.configCalls, 1);

      final SettingsStore reloaded = SettingsStore(storage: storage);
      await reloaded.load();
      expect(reloaded.hubCode, 'Z001PC068');
    });

    test('mock 模式不联网查询轮毂，沿用 SettingsStore 缓存轮毂编码', () async {
      final MemorySettingsStorage storage = MemorySettingsStorage(
        <String, String>{SettingsStore.keyHubCode: 'Z001PC069'},
      );
      final SettingsStore settings = SettingsStore(storage: storage);
      await settings.load();
      final AppStore store = AppStore(
        config: const AppConfig(),
        settings: settings,
        mockClient: MockZeekrClient(),
      );
      addTearDown(store.dispose);

      await store.refresh(reason: 'startup');
      expect(store.vehicleHubCode, 'Z001PC069');
      expect(store.vehicleHub.tirePrefab, '00126_Tire_22_new');
    });
  });
}

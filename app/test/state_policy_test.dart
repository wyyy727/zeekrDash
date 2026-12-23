import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:zeekr_dash/state/data_source.dart';
import 'package:zeekr_dash/state/poll_policy.dart';
import 'package:zeekr_dash/state/settings_store.dart';
import 'package:zeekr_dash/widgets/pill.dart';

void main() {
  group('数据源三态判定', () {
    test('未配置或用户偏好模拟 → mock（优先于登录态）', () {
      expect(
        resolveDataSource(
          configured: false,
          preferMock: false,
          authenticated: true,
          requestSucceeded: true,
        ),
        V2DataSource.mock,
      );
      expect(
        resolveDataSource(
          configured: true,
          preferMock: true,
          authenticated: false,
          requestSucceeded: false,
        ),
        V2DataSource.mock,
      );
    });

    test('真 key 但未登录 → needsLogin', () {
      expect(
        resolveDataSource(
          configured: true,
          preferMock: false,
          authenticated: false,
          requestSucceeded: false,
        ),
        V2DataSource.needsLogin,
      );
    });

    test('真 key 且请求成功 → live（无胶囊）', () {
      expect(
        resolveDataSource(
          configured: true,
          preferMock: false,
          authenticated: true,
          requestSucceeded: true,
        ),
        V2DataSource.live,
      );
    });

    test('真 key 请求失败回落 → offline', () {
      expect(
        resolveDataSource(
          configured: true,
          preferMock: false,
          authenticated: true,
          requestSucceeded: false,
        ),
        V2DataSource.offline,
      );
    });

    test('回落提示文案稳定', () {
      expect(kDataSourceNotice, contains('模拟数据'));
      expect(kStaleNotice, contains('模拟数据'));
      expect(kNeedsLoginNotice, contains('登录'));
      expect(fallbackNotice('超时'), contains('超时'));
      expect(fallbackNotice(null), isNot(contains('\n\n\n')));
    });
  });

  group('轮询策略', () {
    test('空闲 300s / 充电中 60s', () {
      expect(
        PollPolicy.interval(isCharging: false),
        const Duration(seconds: 300),
      );
      expect(
        PollPolicy.interval(isCharging: true),
        const Duration(seconds: 60),
      );
    });

    test('只有 resumed 才跑定时器', () {
      expect(PollPolicy.shouldRun(AppLifecycleState.resumed), isTrue);
      expect(PollPolicy.shouldRun(AppLifecycleState.paused), isFalse);
      expect(PollPolicy.shouldRun(AppLifecycleState.inactive), isFalse);
      expect(PollPolicy.shouldRun(AppLifecycleState.hidden), isFalse);
    });

    test('回前台立即刷新一次', () {
      expect(
        PollPolicy.shouldRefreshImmediately(
          AppLifecycleState.paused,
          AppLifecycleState.resumed,
        ),
        isTrue,
      );
      expect(
        PollPolicy.shouldRefreshImmediately(
          AppLifecycleState.resumed,
          AppLifecycleState.resumed,
        ),
        isFalse,
      );
      // inactive → resumed 不补刷（Swift: 只有 fromBackground 才算）。
      expect(
        PollPolicy.shouldRefreshImmediately(
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ),
        isFalse,
      );
    });
  });

  group('SettingsStore', () {
    test('车控总开关默认关，其余按默认值', () {
      final SettingsStore store = SettingsStore();
      expect(store.commandsEnabled, isFalse);
      expect(store.mapEnabled, isTrue);
      expect(store.ocrEnabled, isTrue);
      expect(store.preferMock, isFalse);
      expect(store.loaded, isFalse);
    });

    test('写入与 load 往返，并通知监听者', () async {
      final MemorySettingsStorage storage = MemorySettingsStorage();
      final SettingsStore first = SettingsStore(storage: storage);
      int notifications = 0;
      first.addListener(() => notifications++);
      await first.load();
      expect(first.loaded, isTrue);
      expect(notifications, 1);

      await first.setCommandsEnabled(true);
      await first.setPreferMock(true);
      expect(notifications, 3);

      final SettingsStore second = SettingsStore(storage: storage);
      await second.load();
      expect(second.commandsEnabled, isTrue);
      expect(second.preferMock, isTrue);
      expect(second.mapEnabled, isTrue);
    });

    test('损坏的旧值回落到默认，不抛异常', () async {
      final SettingsStore store = SettingsStore(
        storage: MemorySettingsStorage(<String, String>{
          SettingsStore.keyCommandsEnabled: 'not-a-bool',
          SettingsStore.keyMapEnabled: 'garbage',
        }),
      );
      await store.load();
      expect(store.commandsEnabled, isFalse);
      expect(store.mapEnabled, isTrue);
    });
  });
}

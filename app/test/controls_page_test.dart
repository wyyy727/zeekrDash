import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/config/app_config.dart';
import 'package:zeekr_dash/features/controls/controls_page.dart';
import 'package:zeekr_dash/features/shell/app_shell.dart';
import 'package:zeekr_dash/state/app_scope.dart';
import 'package:zeekr_dash/state/app_store.dart';
import 'package:zeekr_dash/state/settings_store.dart';
import 'package:zeekr_dash/widgets/control_grid.dart';
import 'package:zeekr_dash/widgets/v2_icon.dart';

void main() {
  Future<void> bootControls(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppScope(
        config: const AppConfig(),
        settingsStore: SettingsStore(storage: MemorySettingsStorage()),
        child: MaterialApp(
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const AppShell(),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    // 从车况页「更多车控」进入真实导航栈上的 ControlsPage，确保 V2Toast 也由
    // AppShell 的真实监听链路弹出（纯 mock，不下发任何真实车控）。
    final Finder more = find.byKey(
      const ValueKey<String>('quick-controls-more'),
    );
    await tester.ensureVisible(more);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(more);
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (find.byType(ControlsPage).evaluate().isNotEmpty &&
          find.text('车锁').evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(ControlsPage), findsOneWidget);
    expect(find.text('全部车控'), findsOneWidget);
  }

  Finder cell(String label) => find.widgetWithText(V2ControlButton, label);

  V2ControlGrid gridOf(WidgetTester tester) =>
      tester.widget<V2ControlGrid>(find.byType(V2ControlGrid));

  V2ControlItem itemOf(WidgetTester tester, String id) =>
      gridOf(tester).items.firstWhere((V2ControlItem e) => e.id == id);

  Semantics buttonSemantics(WidgetTester tester, String label) =>
      tester.widget<Semantics>(
        find.byWidgetPredicate(
          (Widget w) =>
              w is Semantics &&
              w.properties.label == label &&
              w.properties.button == true,
        ),
      );

  Future<void> tapCell(WidgetTester tester, String label) async {
    final Finder target = cell(label);
    await tester.ensureVisible(target);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(target);
  }

  testWidgets('Controls 按能力位过滤按钮；默认关闭车控时网格禁用且点击零下发', (
    WidgetTester tester,
  ) async {
    await bootControls(tester);
    final AppStore store = AppScope.of(
      tester.element(find.byType(ControlsPage)),
    );

    // Mock 能力位 seatVent=false 过滤；支持的能力项保留。
    final List<String> ids = gridOf(tester).items
        .map((V2ControlItem e) => e.id)
        .toList();
    expect(ids, isNot(contains('seatVent')));
    for (final String expected in <String>[
      'doorLock',
      'climate',
      'defrost',
      'seatHeat',
      'flash',
      'honk',
      'carFinder',
      'refresh',
    ]) {
      expect(ids, contains(expected), reason: expected);
    }
    expect(cell('座椅通风'), findsNothing);
    expect(cell('车锁'), findsOneWidget);
    expect(cell('空调'), findsOneWidget);
    expect(cell('前除霜'), findsOneWidget);
    expect(cell('座椅加热'), findsOneWidget);
    expect(cell('闪灯'), findsOneWidget);
    expect(cell('鸣笛'), findsOneWidget);
    expect(cell('寻车'), findsOneWidget);
    expect(cell('立即刷新'), findsOneWidget);

    // 默认 commandsEnabled=false：网格禁用、提示文案在，点击不触发下发/toast。
    expect(gridOf(tester).enabled, isFalse);
    expect(buttonSemantics(tester, '车锁').properties.enabled, isFalse);
    expect(find.text('在「设置」中开启控制指令开关后可用'), findsOneWidget);
    expect(find.text('已禁用'), findsOneWidget);

    final int refreshBefore = store.refreshCount;
    await tapCell(tester, '车锁');
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      gridOf(tester).items
          .every((V2ControlItem e) => e.phase == V2ControlPhase.idle),
      isTrue,
    );
    expect(store.refreshCount, refreshBefore);
    expect(store.toast, isNull);

    // 不支持的能力提示行「画出来不藏掉」且不可点。
    expect(find.text('天窗'), findsOneWidget);
    expect(find.text('后备箱'), findsOneWidget);
  });

  testWidgets('Controls 开启开关后「立即刷新」只刷数据、不触发车控 toast', (
    WidgetTester tester,
  ) async {
    await bootControls(tester);
    final BuildContext context = tester.element(find.byType(ControlsPage));
    final AppStore store = AppScope.of(context);
    final SettingsStore settings = AppScope.settingsOf(context);

    await tester.runAsync(() => settings.setCommandsEnabled(true));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(gridOf(tester).enabled, isTrue);
    expect(find.text('在「设置」中开启控制指令开关后可用'), findsNothing);

    final int before = store.refreshCount;
    await tapCell(tester, '立即刷新');
    for (var i = 0; i < 20 && store.refreshCount == before; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(store.refreshCount, greaterThan(before));
    expect(store.toast, isNull);
    // refresh 分支不走三态，按钮保持 idle。
    expect(itemOf(tester, 'refresh').phase, V2ControlPhase.idle);
  });

  testWidgets('Controls 成功链路：车锁与空调下发后进入 done 并在 1.6s 后回 idle', (
    WidgetTester tester,
  ) async {
    await bootControls(tester);
    final BuildContext context = tester.element(find.byType(ControlsPage));
    final SettingsStore settings = AppScope.settingsOf(context);
    await tester.runAsync(() => settings.setCommandsEnabled(true));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    await tapCell(tester, '车锁');
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      if (itemOf(tester, 'doorLock').phase == V2ControlPhase.done) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(itemOf(tester, 'doorLock').phase, V2ControlPhase.done);
    // done 态图标换成 ic-check，按钮边框变绿。
    final V2Icon doneIcon = tester.widget<V2Icon>(
      find.descendant(of: cell('车锁'), matching: find.byType(V2Icon)),
    );
    expect(doneIcon.asset, 'assets/icons/ic-check.svg');
    expect(itemOf(tester, 'doorLock').label, '车锁');

    // 超过 1600ms 自动回 idle（恢复车锁原图标）。
    await tester.pump(const Duration(milliseconds: 1650));
    await tester.pump(const Duration(milliseconds: 50));
    expect(itemOf(tester, 'doorLock').phase, V2ControlPhase.idle);
    final V2Icon idleIcon = tester.widget<V2Icon>(
      find.descendant(of: cell('车锁'), matching: find.byType(V2Icon)),
    );
    expect(idleIcon.asset, 'assets/icons/ctrl-lock.svg');

    // 空调走 toggleClimate 分支，同样完成 done 并 toast 提示方向。
    await tapCell(tester, '空调');
    for (var i = 0; i < 40; i++) {
      if (itemOf(tester, 'climate').phase == V2ControlPhase.done) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(itemOf(tester, 'climate').phase, V2ControlPhase.done);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('Controls pending 图标态与失败链路 fail 常驻 + V2Toast 提示', (
    WidgetTester tester,
  ) async {
    // pending 图标态组件契约（Mock 下发太快时也能确定性覆盖转圈态）。
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: V2ControlButton(
            enabled: true,
            item: V2ControlItem(
              id: 'doorLock',
              cmd: 'lock',
              label: '车锁',
              icon: 'ctrl-lock',
              color: const Color(0xFF7C6CFF),
              kind: V2ControlKind.toggle,
              phase: V2ControlPhase.pending,
            ),
            onTap: () {},
          ),
        ),
      ),
    );
    expect(
      find.descendant(
        of: cell('车锁'),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );

    await bootControls(tester);
    final BuildContext context = tester.element(find.byType(ControlsPage));
    final AppStore store = AppScope.of(context);
    final SettingsStore settings = AppScope.settingsOf(context);
    await tester.runAsync(() => settings.setCommandsEnabled(true));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(gridOf(tester).enabled, isTrue);

    // 模拟开关开着但指令被 store 闸门拒绝（不触发 notify 保留网格可点）：
    // store.sendCommand 直接返回「请先在设置中开启远程车控」，全程零网络。
    settings.commandsEnabled = false;
    await tapCell(tester, '闪灯');
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      if (itemOf(tester, 'flash').phase == V2ControlPhase.fail) break;
    }
    expect(itemOf(tester, 'flash').phase, V2ControlPhase.fail);

    // AppShell post-frame 弹出 V2Toast，且Overlay 内文字无黄色下划线。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final Finder toastText = find.text('请先在设置中开启远程车控');
    expect(toastText, findsWidgets);
    expect(store.toast, isNull); // AppShell 消费后已 clearToast

    // fail 态不设自动回弹计时器，3 秒后仍保持 fail（toast 到点消失不影响）。
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 50));
    expect(itemOf(tester, 'flash').phase, V2ControlPhase.fail);
    expect(toastText, findsNothing);
  });
}

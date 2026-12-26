import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/config/app_config.dart';
import 'package:zeekr_dash/features/shell/app_shell.dart';
import 'package:zeekr_dash/features/trips/trips_page.dart';
import 'package:zeekr_dash/state/app_scope.dart';
import 'package:zeekr_dash/state/settings_store.dart';
import 'package:zeekr_dash/widgets/count_up.dart';
import 'package:zeekr_dash/widgets/page_activation.dart';

void main() {
  Future<void> boot(
    WidgetTester tester, {
    bool disableAnimations = true,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppScope(
        config: const AppConfig(),
        settingsStore: SettingsStore(storage: MemorySettingsStorage()),
        child: MaterialApp(
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: disableAnimations),
            child: child!,
          ),
          home: const AppShell(),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  Future<void> openTrips(WidgetTester tester) async {
    await tester.tap(find.text('行程').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    for (int i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 80));
      if (find
          .byKey(const ValueKey<String>('trips-bars-chart'))
          .evaluate()
          .isNotEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final Finder chart = find.byKey(const ValueKey<String>('trips-bars-chart'));
    await tester.ensureVisible(chart);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  testWidgets('底部导航移除「数据」后只剩四个入口，其余页面均有数字递增组件', (WidgetTester tester) async {
    await boot(tester);
    expect(find.text('数据'), findsNothing);
    expect(find.text('行程'), findsWidgets);
    expect(find.text('充电'), findsWidgets);
    expect(find.text('设置'), findsWidgets);
    expect(find.byType(V2CountUpText), findsWidgets); // 车况页续航/电量等

    await tester.tap(find.text('行程').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(V2CountUpText), findsWidgets); // 行程页指标卡

    await tester.tap(find.text('充电').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(V2CountUpText), findsWidgets); // 充电页指标

    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(V2CountUpText), findsWidgets); // 设置页已行驶里程
  });

  testWidgets('行程页柱状图点击任意柱子展示当天电耗与里程，切窗口恢复提示', (WidgetTester tester) async {
    await boot(tester, disableAnimations: true);
    await openTrips(tester);

    expect(find.byType(TripsPage), findsOneWidget);
    expect(find.text('点击柱子查看当天电耗和里程'), findsOneWidget);

    final Finder chartFinder = find.byKey(
      const ValueKey<String>('trips-bars-chart'),
    );
    Rect rect = tester.getRect(chartFinder);
    // 7 天窗口：点击第 2 根柱子中心
    final double slotW = rect.width / 7;
    await tester.tapAt(
      Offset(rect.left + slotW * 1.5, rect.top + rect.height * 0.5),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    expect(
      find.byKey(const ValueKey<String>('trips-day-detail')),
      findsOneWidget,
    );
    expect(find.text('当天里程'), findsOneWidget);
    expect(find.text('当天电耗'), findsOneWidget);
    expect(find.text('百公里电耗'), findsOneWidget);
    expect(find.text('点击柱子查看当天电耗和里程'), findsNothing);

    // 点击第 5 根柱子切换选中天
    await tester.tapAt(
      Offset(rect.left + slotW * 4.5, rect.top + rect.height * 0.5),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(
      find.byKey(const ValueKey<String>('trips-day-detail')),
      findsOneWidget,
    );

    // 切到 30 天窗口：重新弹出柱状图并回到提示态
    await tester.tap(find.text('30 天'));
    for (int i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 80));
      if (find.text('点击柱子查看当天电耗和里程').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('点击柱子查看当天电耗和里程'), findsOneWidget);

    // 30 天窗口下点击第 10 根柱子仍可展示详情
    rect = tester.getRect(chartFinder);
    final double slot30 = rect.width / 30;
    await tester.tapAt(
      Offset(rect.left + slot30 * 9.5, rect.top + rect.height * 0.5),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(
      find.byKey(const ValueKey<String>('trips-day-detail')),
      findsOneWidget,
    );
    expect(find.text('当天里程'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('开启动画时柱状图弹出过程与选中点击无异常', (WidgetTester tester) async {
    await boot(tester, disableAnimations: false);
    await openTrips(tester);
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.takeException(), isNull);
    final Rect rect = tester.getRect(
      find.byKey(const ValueKey<String>('trips-bars-chart')),
    );
    await tester.tapAt(Offset(rect.left + rect.width * 0.3, rect.center.dy));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.byKey(const ValueKey<String>('trips-day-detail')),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 1200));
    expect(tester.takeException(), isNull);
  });

  testWidgets('V2CountUpText 支持自定义 formatter/prefix/千分位小数/null 占位', (
    WidgetTester tester,
  ) async {
    Widget host(Widget child, {bool reduce = true}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: Center(child: child),
      ),
    );

    await tester.pumpWidget(
      host(
        const V2CountUpText(
          value: 1234.56,
          decimals: 1,
          groupThousands: true,
          prefix: '¥',
          suffix: ' 度',
        ),
      ),
    );
    expect(find.text('¥1,234.6 度'), findsOneWidget);

    await tester.pumpWidget(
      host(
        V2CountUpText(
          value: 125,
          formatter: (double v) => '${(v / 60).floor()}小时${(v % 60).round()}分',
        ),
      ),
    );
    expect(find.text('2小时5分'), findsOneWidget);

    await tester.pumpWidget(
      host(const V2CountUpText(value: null, placeholder: '里程 --')),
    );
    expect(find.text('里程 --'), findsOneWidget);

    // 非 reduceMotion 下从 0 递增到目标值
    await tester.pumpWidget(
      host(const V2CountUpText(value: 200, suffix: 'km'), reduce: false),
    );
    expect(find.text('0km'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('200km'), findsNothing);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('200km'), findsOneWidget);
  });

  testWidgets('激活计数变化时数字与页面过渡重播，同次访问内目标变化平滑衔接', (WidgetTester tester) async {
    int activation = 1;
    double target = 200;
    late StateSetter setHost;

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: false),
          child: StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              setHost = setState;
              return V2PageActivationScope(
                activation: activation,
                child: Center(
                  child: V2PageSwitchTransition(
                    child: V2CountUpText(value: target, suffix: 'km'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    expect(find.text('0km'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('200km'), findsOneWidget);

    // 切回同一 Tab（activation 递增）：数字从 0 重播，过渡透明度重新从低值淡入
    setHost(() => activation = 2);
    await tester.pump();
    expect(find.text('0km'), findsOneWidget);
    Opacity opacityWidget = tester.widget<Opacity>(find.byType(Opacity).first);
    expect(opacityWidget.opacity, lessThan(0.1));
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('200km'), findsOneWidget);

    // 同次访问内仅目标变化：不重置回 0，而是平滑过渡到新目标
    setHost(() => target = 300);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('0km'), findsNothing);
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('300km'), findsOneWidget);
  });

  testWidgets('AppShell 切回已访问 Tab 时保留页面 State 并重播续航数字递增', (
    WidgetTester tester,
  ) async {
    await boot(tester, disableAnimations: false);

    Finder heroCountUp() => find.byType(V2CountUpText).first;
    String heroText() => (tester.widget<Text>(
      find.descendant(of: heroCountUp(), matching: find.byType(Text)),
    )).data!;

    await tester.pump(const Duration(milliseconds: 1000));
    final String settledHomeRange = heroText();
    expect(settledHomeRange, isNot('0km'));

    await tester.tap(find.text('行程').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    for (int i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 80));
      if (find
          .byKey(const ValueKey<String>('trips-bars-chart'))
          .evaluate()
          .isNotEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 1000));
    final Element tripsElementBefore = tester.element(find.byType(TripsPage));

    // 切去充电页再切回行程页：原 TripsPage State 保留（未被销毁重建）
    await tester.tap(find.text('充电').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 800));
    await tester.tap(find.text('行程').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 1000));
    expect(
      identical(tester.element(find.byType(TripsPage)), tripsElementBefore),
      isTrue,
    );

    // 切回车况页：保留的 Dashboard State 里续航数字重新从 0 递增
    await tester.tap(find.text('车况').last);
    await tester.pump(const Duration(milliseconds: 30));
    expect(heroText(), isNot(settledHomeRange));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(heroText(), settledHomeRange);
    expect(tester.takeException(), isNull);
  });
}

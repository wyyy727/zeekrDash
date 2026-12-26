import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/config/app_config.dart';
import 'package:zeekr_dash/features/dashboard/dashboard_page.dart';
import 'package:zeekr_dash/features/shell/app_shell.dart';
import 'package:zeekr_dash/features/settings/settings_page.dart';
import 'package:zeekr_dash/state/app_scope.dart';
import 'package:zeekr_dash/state/settings_store.dart';
import 'package:zeekr_dash/theme/app_palette.dart';
import 'package:zeekr_dash/theme/tokens.dart';
import 'package:zeekr_dash/widgets/bottom_sheet.dart';

void main() {
  Future<void> openThemePickerFromSettings(WidgetTester tester) async {
    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final Finder tile = find.text('外观主题');
    await tester.scrollUntilVisible(
      tile,
      200,
      scrollable: find.descendant(
        of: find.byType(SettingsPage),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(tile);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  Future<void> boot(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppScope(
        config: const AppConfig(),
        settingsStore: SettingsStore(storage: MemorySettingsStorage()),
        child: MaterialApp(
          builder: (BuildContext context, Widget? child) => MediaQuery(
            // MockZeekrClient 会随机给出「正在充电」；测试统一关系统动画保证确定性。
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const AppShell(),
        ),
      ),
    );
    // AppScope 在 initState 里异步 bootstrap（读设置 → refresh）；用 runAsync
    // 放一小段真实时间让 mock 首屏完成，再回到 fake async 驱动重建。
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    // 等首屏 mock 数据落地；轮询定时器不排帧，不阻塞 settle。
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  testWidgets('新版车况屏展示 Hero、快捷车控、座舱与健康卡', (WidgetTester tester) async {
    await boot(tester);
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.text('模拟数据'), findsWidgets);
    expect(find.text('ZEEKR 001 · 我的车'), findsNothing);
    // 演示数据下保留车漆颜色标识；主题按钮只在设置页保留。
    expect(
      find.byKey(const ValueKey<String>('hero-paint-pill')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('hero-theme-entry')),
      findsNothing,
    );
    expect(find.textContaining('主题 · '), findsNothing);
    // 电量与锁车标识仍直接展示在续航数字下方。
    expect(find.text('电量 '), findsOneWidget);
    expect(
      find.text('已锁车').evaluate().isNotEmpty ||
          find.text('未锁车').evaluate().isNotEmpty ||
          find.text('状态 --').evaluate().isNotEmpty,
      isTrue,
    );
    expect(find.text('快捷车控'), findsOneWidget);
    expect(find.text('闪灯鸣笛'), findsOneWidget);
    expect(find.text('座舱环境'), findsOneWidget);
    expect(find.text('车辆健康'), findsOneWidget);
    expect(find.text('车身状态'), findsNothing);
    expect(find.text('数据'), findsNothing);
  });

  testWidgets('P5 顶栏来源胶囊与更新时间都靠右（Swift ScreenContainer.topBar）', (
    WidgetTester tester,
  ) async {
    await boot(tester);
    final Rect pill = tester.getRect(
      find.byKey(const ValueKey<String>('v2-source-pill')),
    );
    final Rect updated = tester.getRect(
      find.byKey(const ValueKey<String>('v2-updated-label')),
    );
    expect(pill.left, greaterThan(390 / 2));
    expect(updated.left, greaterThan(pill.right));
    expect((390 - updated.right - 16).abs(), lessThan(1.5));
  });

  testWidgets('P5 四个 tab 都能切到真实页面（数据页已移除）', (WidgetTester tester) async {
    await boot(tester);
    expect(find.text('数据'), findsNothing);

    await tester.tap(find.text('行程').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('行驶里程'), findsWidgets);
    expect(find.text('数据'), findsNothing);
    expect(find.textContaining('主题 · '), findsNothing);

    await tester.tap(find.text('充电').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('本月充电'), findsOneWidget);
    expect(find.textContaining('主题 · '), findsNothing);
    await tester.tap(find.text('附近'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('附近充电站'), findsWidgets);

    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('车辆权限'), findsOneWidget);
    expect(find.text('数据与能力'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('关于 ZeekrDash'),
      300,
      scrollable: find.descendant(
        of: find.byType(SettingsPage),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('关于 ZeekrDash'), findsOneWidget);
  });

  testWidgets('车况页更多车控与主题弹层切换', (WidgetTester tester) async {
    addTearDown(() {
      V2Color.applyPalette(AppPalettes.seasonSpring);
    });
    await boot(tester);
    await tester.tap(find.byKey(const ValueKey<String>('quick-controls-more')));
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('车锁').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('全部车控'), findsOneWidget);
    expect(find.text('车锁'), findsOneWidget);
    expect(find.text('立即刷新'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(
      find.byKey(const ValueKey<String>('hero-theme-entry')),
      findsNothing,
    );
    await openThemePickerFromSettings(tester);
    expect(find.text('霜叶流金'), findsOneWidget);
    expect(find.text('寒梅映雪'), findsOneWidget);

    await tester.tap(find.text('霜叶流金'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(V2Color.accent, const Color(0xFFC05232));
  });

  testWidgets('外观主题内含四时山色雅名并联动全局配色与车模背景', (WidgetTester tester) async {
    addTearDown(() {
      V2Color.applyPalette(AppPalettes.seasonSpring);
    });
    await boot(tester);
    await openThemePickerFromSettings(tester);
    expect(find.text('杏雨江南'), findsOneWidget);
    expect(find.text('竹露清风'), findsOneWidget);
    expect(find.text('霜叶流金'), findsOneWidget);
    expect(find.text('寒梅映雪'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('theme-option-season_summer')),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(V2BottomSheet), findsNothing);
    expect(V2Color.accent, const Color(0xFF177A66));

    // 切回车况页：背景与全局配色联动，但不再出现主题入口胶囊。
    await tester.tap(find.text('车况').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(
      find.byKey(const ValueKey<String>('hero-bg-season_summer')),
      findsOneWidget,
    );
    expect(find.textContaining('主题 · '), findsNothing);
  });

  testWidgets('充电中实时充电卡展示功率电压电流与剩余时间，缺值显示 --', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: ChargingStatusCard(
              status: <String, dynamic>{
                'isCharging': true,
                'chargePowerKw': 76.4,
                'chargeVoltage': 396.0,
                'chargeCurrent': 193.2,
                'minutesToFull': 52,
                'chargeLimit': 90.0,
              },
            ),
          ),
        ),
      ),
    );
    expect(find.text('实时充电'), findsOneWidget);
    expect(find.text('充电中'), findsOneWidget);
    expect(find.text('76.4 kW', findRichText: true), findsOneWidget);
    expect(find.text('396 V', findRichText: true), findsOneWidget);
    expect(find.text('193.2 A', findRichText: true), findsOneWidget);
    expect(find.text('预计充满还需 52 分钟 · 充至 90% 停止'), findsOneWidget);

    expect(ChargingStatusCard.shouldShow(const {'isCharging': false}), isFalse);
    expect(ChargingStatusCard.shouldShow(const {'chargePowerKw': 0}), isFalse);
    expect(
      ChargingStatusCard.shouldShow(const {'chargePowerKw': 45.2}),
      isTrue,
    );

    // 部分字段缺失时显示 --，不补 0、不崩布局。
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: ChargingStatusCard(
              status: <String, dynamic>{'isCharging': true},
            ),
          ),
        ),
      ),
    );
    expect(find.text('-- kW', findRichText: true), findsOneWidget);
    expect(find.text('-- V', findRichText: true), findsOneWidget);
    expect(find.text('-- A', findRichText: true), findsOneWidget);
    expect(find.textContaining('预计充满'), findsNothing);
  });

  testWidgets('P5 充电页手写补录：选流水 → 填金额 → 保存后进入已补录汇总', (WidgetTester tester) async {
    await boot(tester);
    await tester.tap(find.text('充电').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final Finder manualBtn = find.text('手写录入');
    await tester.ensureVisible(manualBtn);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(manualBtn);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('选择要补录的流水'), findsOneWidget);
    final Finder sheetKwh = find.descendant(
      of: find.byType(V2BottomSheet),
      matching: find.textContaining('kWh'),
    );
    await tester.tap(sheetKwh.first);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('补录支付记录'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '68.50');
    final Finder saveBtn = find.text('保存补录');
    await tester.ensureVisible(saveBtn);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(saveBtn);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('补录支付记录'), findsNothing);
    expect(find.textContaining('已补录 1/'), findsOneWidget);
  });
}

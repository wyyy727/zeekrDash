import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/config/app_config.dart';
import 'package:zeekr_dash/features/shell/app_shell.dart';
import 'package:zeekr_dash/features/settings/settings_page.dart';
import 'package:zeekr_dash/state/app_scope.dart';
import 'package:zeekr_dash/state/settings_store.dart';
import 'package:zeekr_dash/theme/app_palette.dart';
import 'package:zeekr_dash/theme/tokens.dart';
import 'package:zeekr_dash/widgets/bottom_sheet.dart';

void main() {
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
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: true),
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
    expect(find.text('ZEEKR 001 · 我的车'), findsOneWidget);
    expect(find.text('快捷车控'), findsOneWidget);
    expect(find.text('闪灯鸣笛'), findsOneWidget);
    expect(find.text('座舱环境'), findsOneWidget);
    expect(find.text('车辆健康'), findsOneWidget);
    expect(find.text('车身状态'), findsNothing);
    expect(find.text('数据'), findsWidgets);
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

  testWidgets('P5 五个 tab 都能切到真实页面', (WidgetTester tester) async {
    await boot(tester);

    await tester.tap(find.text('行程').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('行驶里程'), findsWidgets);

    await tester.tap(find.text('充电').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('本月充电'), findsOneWidget);
    await tester.tap(find.text('附近'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('附近充电站'), findsWidgets);

    await tester.tap(find.text('数据').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('当前能耗与续航'), findsOneWidget);
    expect(find.text('本月能耗汇总'), findsOneWidget);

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
      V2Color.applyPalette(AppPalettes.studio);
    });
    await boot(tester);
    await tester.tap(
      find.byKey(const ValueKey<String>('quick-controls-more')),
    );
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
    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('hero-theme-entry')),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(
      find.byKey(const ValueKey<String>('hero-theme-entry')),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('外观主题'), findsOneWidget);
    expect(find.text('冰河暮蓝'), findsOneWidget);
    expect(find.text('雪原晨雾'), findsOneWidget);

    await tester.tap(find.text('冰河暮蓝'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(V2Color.accent, const Color(0xFF1677A8));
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

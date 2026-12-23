import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/config/app_config.dart';
import 'package:zeekr_dash/features/charges/charges_page.dart';
import 'package:zeekr_dash/features/shell/app_shell.dart';
import 'package:zeekr_dash/features/settings/settings_page.dart';
import 'package:zeekr_dash/state/app_scope.dart';
import 'package:zeekr_dash/state/settings_store.dart';

void main() {
  Future<void> boot(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (BuildContext context, Widget? child) => MediaQuery(
          // MockZeekrClient 会随机给出「正在充电」；充电时车况圆环的呼吸动画
          // 是无限循环，pumpAndSettle 永远等不到空闲。测试统一关系统动画，
          // 也让随机数据下的首屏测试保持确定性。
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: AppScope(
          config: const AppConfig(),
          settingsStore: SettingsStore(storage: MemorySettingsStorage()),
          child: const AppShell(),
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

  testWidgets('P5 车况屏展示状态卡与底栏', (WidgetTester tester) async {
    await boot(tester);
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.text('模拟数据'), findsWidgets);
    expect(find.text('车身状态'), findsOneWidget);
    expect(find.text('车辆位置'), findsOneWidget);
    expect(find.text('车况'), findsWidgets);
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
    expect(find.text('本月里程'), findsOneWidget);

    await tester.tap(find.text('充电').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('附近充电站'), findsOneWidget);

    await tester.tap(find.text('车控').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('远程车控'), findsNothing);
    expect(find.text('未开启'), findsNothing);
    expect(find.text('立即刷新'), findsOneWidget);

    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('我的极氪'), findsOneWidget);
    expect(find.text('数据与能力'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('关于'),
      300,
      scrollable: find.descendant(
        of: find.byType(SettingsPage),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('关于'), findsOneWidget);
  });

  testWidgets('P5 充电页手写补录：选流水 → 填金额 → 保存后进入已补录汇总', (WidgetTester tester) async {
    await boot(tester);
    await tester.tap(find.text('充电').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final Finder list = find
        .descendant(
          of: find.byType(ChargesPage),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(find.text('手写录入'), 250, scrollable: list);
    await tester.tap(find.text('手写录入'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('选择要补录的流水'), findsOneWidget);
    await tester.tap(find.textContaining('kWh').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('补录支付记录'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '68.50');
    await tester.tap(find.text('保存补录'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('补录支付记录'), findsNothing);
    expect(find.textContaining('已补录 1 笔'), findsOneWidget);
  });
}

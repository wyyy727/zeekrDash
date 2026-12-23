import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/config/app_config.dart';
import 'package:zeekr_dash/features/charges/nearby_stations_card.dart';
import 'package:zeekr_dash/features/shell/app_shell.dart';
import 'package:zeekr_dash/state/app_scope.dart';
import 'package:zeekr_dash/state/settings_store.dart';
import 'package:zeekr_dash/widgets/bottom_sheet.dart';

void main() {
  Future<void> bootCharges(WidgetTester tester) async {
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
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('充电').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  testWidgets('附近充电站卡片展示三种推荐位', (WidgetTester tester) async {
    await bootCharges(tester);
    expect(find.byType(V2NearbyStationsCard), findsOneWidget);
    expect(find.text('附近充电站'), findsOneWidget);
    expect(find.text('最近自营'), findsOneWidget);
    expect(find.text('最便宜快充'), findsOneWidget);
    expect(find.text('空闲最多'), findsOneWidget);
  });

  testWidgets('附近充电站面板有 Material 兜底且能滚动加载全部站点', (WidgetTester tester) async {
    await bootCharges(tester);
    await tester.tap(find.textContaining('站 ›'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    expect(find.byType(V2BottomSheet), findsOneWidget);
    final Finder hint = find.text('点卡片看分时电价');
    expect(hint, findsOneWidget);
    // 面板是独立 route，必须在 Material 内，否则文字会继承 MaterialApp 的黄色下划线兜底样式。
    expect(
      find.ancestor(of: hint, matching: find.byType(Material)),
      findsWidgets,
    );

    final Finder listScrollable = find.descendant(
      of: find.byType(ListView).last,
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('已全部显示'),
      300,
      scrollable: listScrollable,
      maxScrolls: 80,
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('已全部显示'), findsOneWidget);
    expect(find.textContaining('演示站 X'), findsWidgets);
  });
}

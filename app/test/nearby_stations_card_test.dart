import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/config/app_config.dart';
import 'package:zeekr_dash/features/charges/nearby_stations_card.dart';
import 'package:zeekr_dash/features/shell/app_shell.dart';
import 'package:zeekr_dash/state/app_scope.dart';
import 'package:zeekr_dash/state/settings_store.dart';
import 'package:zeekr_dash/widgets/bottom_sheet.dart';

void main() {
  Future<void> bootNearby(WidgetTester tester) async {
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
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.text('充电').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    // 切到充电页的「附近」分段（新版 07 附近充电站独立页签）。
    await tester.tap(find.text('附近').first);
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (find.textContaining('站 ›').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  testWidgets('附近充电站面板展示排序筛选与站点推荐', (WidgetTester tester) async {
    await bootNearby(tester);
    expect(find.byType(NearbyStationsPanel), findsOneWidget);
    expect(find.text('附近充电站'), findsOneWidget);
    expect(find.text('距离优先'), findsOneWidget);
    expect(find.text('价格优先'), findsOneWidget);
    expect(find.text('快充'), findsOneWidget);
    expect(find.text('极氪自营'), findsWidgets);
    expect(find.textContaining('演示站'), findsWidgets);
  });

  testWidgets('附近充电站支持全部展开且详情弹层在 Material 内', (
    WidgetTester tester,
  ) async {
    await bootNearby(tester);
    final Finder expand = find.textContaining('站 ›');
    expect(expand, findsOneWidget);
    await tester.ensureVisible(expand);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(expand);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('收起'), findsOneWidget);

    // 点首张站点卡打开新版站点详情底弹（09 分时电价 + 导航）。
    final Finder firstStation = find.textContaining('演示站').first;
    await tester.ensureVisible(firstStation);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(firstStation);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    expect(find.byType(V2BottomSheet), findsOneWidget);
    final Finder tariff = find.text('分时电价');
    expect(tariff, findsOneWidget);
    // 面板是独立 route，必须在 Material 内，避免继承黄色下划线兜底样式。
    expect(
      find.ancestor(of: tariff, matching: find.byType(Material)),
      findsWidgets,
    );
    expect(find.textContaining('导航到这里'), findsWidgets);
  });
}

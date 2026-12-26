import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:zeekr_dash/config/app_config.dart';
import 'package:zeekr_dash/features/charges/nearby_stations_card.dart';
import 'package:zeekr_dash/features/shell/app_shell.dart';
import 'package:zeekr_dash/state/app_scope.dart';
import 'package:zeekr_dash/state/settings_store.dart';
import 'package:zeekr_dash/widgets/bottom_sheet.dart';

class _FakeUrlLauncherPlatform extends UrlLauncherPlatform {
  bool result = true;
  final List<String> launched = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => result;

  @override
  Future<bool> launch(
    String url, {
    required bool useSafariVC,
    required bool useWebView,
    required bool enableJavaScript,
    required bool enableDomStorage,
    required bool universalLinksOnly,
    required Map<String, String> headers,
    String? webOnlyWindowName,
  }) async {
    launched.add(url);
    return result;
  }
}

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

  testWidgets('附近充电站支持全部展开且详情弹层在 Material 内', (WidgetTester tester) async {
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
  Future<void> openFirstStationDetail(WidgetTester tester) async {
    final Finder firstStation = find.textContaining('演示站').first;
    await tester.ensureVisible(firstStation);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(firstStation);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(V2BottomSheet), findsOneWidget);
  }

  Future<void> tapSheetNav(WidgetTester tester) async {
    final Finder nav = find.text('导航到这里').last;
    await tester.ensureVisible(nav);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(nav);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('用地图导航？'), findsOneWidget);
  }

  testWidgets('详情「导航到这里」确认后调用 url_launcher 打开高德驾车路线，取消则不拉起', (
    WidgetTester tester,
  ) async {
    final _FakeUrlLauncherPlatform fake = _FakeUrlLauncherPlatform();
    final UrlLauncherPlatform original = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = fake;
    addTearDown(() => UrlLauncherPlatform.instance = original);

    await bootNearby(tester);
    await openFirstStationDetail(tester);
    await tapSheetNav(tester);

    // 取消分支：不触发任何外部拉起。
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(fake.launched, isEmpty);

    // 再次打开确认 → 调用 url_launcher。
    await tapSheetNav(tester);
    await tester.tap(find.text('打开地图'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 30));
      if (fake.launched.isNotEmpty) break;
    }
    expect(fake.launched, hasLength(1));
    final Uri uri = Uri.parse(fake.launched.single);
    expect(uri.scheme, 'https');
    expect(uri.host, 'uri.amap.com');
    expect(uri.path, '/navigation');
    expect(uri.queryParameters['mode'], 'car');
    expect(uri.queryParameters['callnative'], '1');
    expect(uri.queryParameters['to'], isNotNull);
    expect(uri.queryParameters['to'], contains(','));
  });

  testWidgets('url_launcher 返回 false 时提示「没有可用的地图应用」且文字无下划线', (
    WidgetTester tester,
  ) async {
    final _FakeUrlLauncherPlatform fake = _FakeUrlLauncherPlatform()
      ..result = false;
    final UrlLauncherPlatform original = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = fake;
    addTearDown(() => UrlLauncherPlatform.instance = original);

    await bootNearby(tester);
    await openFirstStationDetail(tester);
    await tapSheetNav(tester);
    await tester.tap(find.text('打开地图'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 30));
      if (find.text('没有可用的地图应用').evaluate().isNotEmpty) break;
    }
    expect(fake.launched, hasLength(1));
    final Finder toastText = find.text('没有可用的地图应用');
    expect(toastText, findsOneWidget);
    final Text textWidget = tester.widget<Text>(toastText);
    expect(textWidget.style?.decoration, TextDecoration.none);
    expect(
      find.ancestor(of: toastText, matching: find.byType(Material)),
      findsWidgets,
    );
    await tester.pump(const Duration(seconds: 3));
  });
}

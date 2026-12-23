// P0.5 visual Spike contract tests: design tokens, the static dashboard,
// custom-painted chart helpers, the SVG icon set, and the two glass layers.

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/features/dashboard/dashboard_spike_page.dart';
import 'package:zeekr_dash/theme/tokens.dart';
import 'package:zeekr_dash/widgets/bar_chart.dart';
import 'package:zeekr_dash/widgets/glass_card.dart';
import 'package:zeekr_dash/widgets/glass_tab_bar.dart';
import 'package:zeekr_dash/widgets/soc_ring.dart';
import 'package:zeekr_dash/widgets/v2_icon.dart';

Widget _app(Widget home) => MaterialApp(home: home);

void _phoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(780, 1688); // 390×844 @2x
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('V2 design tokens', () {
    test('palette and glass values match V2Theme / HTML calibration', () {
      expect(V2Color.text1, const Color(0xFF1B2233));
      expect(V2Color.text2, const Color(0xFF5E6775));
      expect(V2Color.text3, const Color(0xFF666F7E));
      expect(V2Color.accent, const Color(0xFF6742E8));
      expect(V2Color.good, const Color(0xFF0F7F58));
      expect(V2Color.bad, const Color(0xFFC0392B));
      // Three-stop screen background.
      expect(V2Color.bgTop, const Color(0xFFF7F8FC));
      expect(V2Color.bgMiddle, const Color(0xFFEEF2FA));
      expect(V2Color.bgBottom, const Color(0xFFE8EEF7));
      // Faux-glass card: white .55 fill, white .90 edge, #4A5778 @ .12 shadow.
      expect(V2Color.glassFill, const Color(0x8CFFFFFF));
      expect(V2Color.glassEdge, const Color(0xE6FFFFFF));
      expect(V2Color.glassShadow, const Color(0x1F4A5778));
      // Bottom bar gradient and shadows.
      expect(V2Color.tabBarTop, const Color(0x8CFFFFFF));
      expect(V2Color.tabBarBottom, const Color(0x42FFFFFF));
      expect(V2Metrics.tabBarRadius, 36);
      expect(V2Metrics.tabBarSideInset, 21);
      expect(V2Metrics.tabBarBottomGap, 14);
    });

    test('metrics retain the 390×844 design geometry', () {
      expect(V2Metrics.designWidth, 390);
      expect(V2Metrics.cardRadius, 20);
      expect(V2Metrics.cardPadding, 16);
      expect(V2Metrics.dashGap, 12);
      expect(V2Metrics.tabBarHeight, 62);
      expect(V2Metrics.tabIconSize, 24);
      expect(V2Metrics.cardShadowBlur, 24);
      expect(V2Metrics.cardShadowOffsetY, 8);
      expect(V2Metrics.chartBarWidth, 26);
      expect(V2Metrics.chartBarGap, 30);
      expect(V2Metrics.screenBottomClearance, 105);
    });

    test('typography specs and tabular figures', () {
      const V2TextSpec hero = V2Type.hero26;
      expect(hero.size, 26);
      expect(hero.weight, FontWeight.w700);
      expect(hero.lineHeight, 31);
      expect(hero.tracking, -0.4);
      final TextStyle style = hero.style();
      expect(style.fontFamily, 'Inter');
      expect(style.height, closeTo(31 / 26, 1e-9));
      expect(style.letterSpacing, -0.4);
      expect(style.leadingDistribution, TextLeadingDistribution.even);

      final TextStyle plain = V2Type.num16.style();
      final TextStyle tabular = V2Type.num16.style(tabular: true);
      expect(plain.fontFeatures, isNull);
      expect(
        tabular.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      expect(
        const V2TextSpec(10, FontWeight.w400, 16, 0).scaled(2).lineHeight,
        32,
      );
      expect(V2Type.label11.copyWith(lineHeight: 16).height, 16 / 11);
      expect(V2Type.label11.bumped(1).size, 12);
      expect(V2Type.label11.style(color: V2Color.good).color, V2Color.good);
    });
  });

  group('V2 bar-chart helpers', () {
    test('nice-max rounds to the 1/1.5/2/2.5/3/4/5/6/8/10 family', () {
      expect(v2NiceMax(0), 1);
      expect(v2NiceMax(-4), 1);
      expect(v2NiceMax(double.nan), 1);
      expect(v2NiceMax(9), 10);
      expect(v2NiceMax(42), 50);
      expect(v2NiceMax(68), 80);
      expect(v2NiceMax(118), 150);
      expect(v2NiceMax(150), 150);
      expect(v2NiceMax(151), 200);
    });

    test('ticks are [max, 2/3, 1/3, 0] rounded to 0.1', () {
      expect(v2Ticks(150), <double>[150, 100, 50, 0]);
      expect(v2FormatTick(100, 150), '100');
      expect(v2FormatTick(50, 150), '50');
      expect(v2FormatTick(0, 150), '0');
    });

    test('bar points distinguish missing from real zero and split totals', () {
      const V2BarPoint split = V2BarPoint(label: 'a', value: 12, stacked: 8);
      expect(split.total, 20);
      expect(split.missing, isFalse);
      const V2BarPoint zero = V2BarPoint(label: 'b', value: 0);
      expect(zero.total, 0);
      expect(zero.missing, isFalse);
      const V2BarPoint missing = V2BarPoint.missing(label: 'c');
      expect(missing.total, isNull);
      expect(missing.missing, isTrue);
    });

    test('spike appendix data has the seven contract days', () {
      expect(v2SpikeMileagePoints, hasLength(7));
      expect(
        v2SpikeMileagePoints.map((V2BarPoint p) => p.label).toList(),
        <String>['16', '17', '18', '19', '20', '21', '22'],
      );
      expect(v2SpikeMileagePoints[3].missing, isTrue);
      expect(v2SpikeMileagePoints[2].total, 0);
      expect(v2SpikeMileagePoints[4].total, 54);
      expect(v2SpikeMileagePoints[5].total, 118);
      expect(v2SpikeMileagePoints[6].total, 81);
    });
  });

  group('V2 SVG icons', () {
    test('representative set covers five tabs and three specimens', () {
      expect(V2Icons.all, hasLength(8));
      expect(V2Icons.all.toSet(), hasLength(8));
      expect(
        V2Tabs.all.map((V2TabDestination d) => d.iconAsset),
        V2Icons.all.take(5),
      );
    });

    testWidgets('all eight SVG assets render and tint without error', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Wrap(
              children: <Widget>[
                for (final String asset in V2Icons.all)
                  V2Icon(asset, color: V2Color.accent, semanticsLabel: asset),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SvgPicture), findsNWidgets(8));
      expect(find.byType(V2Icon), findsNWidgets(8));
    });
  });

  group('glass layers', () {
    testWidgets('content cards are faux glass (no BackdropFilter)', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_app(const V2GlassCard(child: Text('sample'))));
      expect(find.text('sample'), findsOneWidget);
      // Faux glass = translucent white + border + highlight + outer shadow.
      // Only the bottom pill pays for a real backdrop filter.
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.byType(CustomPaint), findsWidgets);
      expect(find.byType(V2GlassCard), findsOneWidget);
    });

    testWidgets('tab bar paints five destinations and selects the first', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: Center(child: SizedBox(width: 348, child: V2TabBar())),
          ),
        ),
      );
      expect(find.byType(V2TabBar), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.byType(V2Icon), findsNWidgets(5));
      for (final V2TabDestination d in V2Tabs.all) {
        expect(find.byKey(ValueKey<String>('v2-tab-${d.id}')), findsOneWidget);
        expect(find.text(d.label), findsOneWidget);
      }
      expect(tester.getSize(find.byType(V2TabBar)).height, 62);
    });
  });

  group('DashboardSpikeScreen', () {
    testWidgets('390×844 shows every dashboard value and label', (
      WidgetTester tester,
    ) async {
      _phoneViewport(tester);
      await tester.pumpWidget(
        _app(DashboardSpikeScreen(now: DateTime(2026, 10, 19, 10, 48))),
      );
      await tester.pump();
      // V2CountUpText counts up from 0 on first appearance; let the 620ms
      // entrance finish before asserting the settled SOC value.
      await tester.pump(const Duration(milliseconds: 700));
      expect(tester.takeException(), isNull);

      expect(find.byKey(const ValueKey('v2-phone-frame')), findsOneWidget);
      expect(find.text('模拟数据'), findsOneWidget);
      expect(find.text('更新于 10:48'), findsOneWidget);

      // SOC card.
      expect(find.byType(V2SocRing), findsOneWidget);
      expect(find.text('68%'), findsOneWidget);
      expect(find.text('沪A·D8821'), findsOneWidget);
      expect(find.text('续航'), findsOneWidget);
      expect(find.text('510'), findsOneWidget);
      expect(find.text('总里程'), findsOneWidget);
      expect(find.text('8,642'), findsOneWidget);
      expect(find.text('km'), findsNWidgets(2));

      // Metrics, tyres, body status, location.
      for (final String text in <String>[
        '车内温度',
        '23.5',
        '°C',
        '当前气温',
        '22',
        '平均能耗',
        '15.8',
        'kWh/100km',
        '12V 电瓶',
        '13.2',
        'V',
        '胎压',
        'kPa',
        '左前',
        '右前',
        '左后',
        '右后',
        '250',
        '248',
        '252',
        '249',
        '车身状态',
        '锁车 · ',
        '已锁',
        '车门 · ',
        '空调 · ',
        '关闭',
        '车窗 · ',
        '后备箱 · ',
        '前备箱 · ',
        '车辆位置',
        '最后上报 10月19日 10:48',
        '演示园区 · 地下车库 B2',
        '演示市演示区演示路 88 号',
        '位置取自车辆最后一次上报，车辆移动后可能不会立即更新。',
        '数据来自非官方接口，仅供参考',
      ]) {
        expect(find.text(text), findsWidgets, reason: 'missing text: $text');
      }
      expect(find.text('全部关闭'), findsNWidgets(2));
      expect(find.text('已关'), findsNWidgets(2));
      expect(find.text('°C'), findsNWidgets(2));

      // Glass: five cards + the one real BackdropFilter on the bottom bar.
      expect(find.byType(V2GlassCard), findsNWidgets(6)); // 5 cards + chart
      expect(find.byType(V2TabBar), findsOneWidget);
      expect(find.byType(V2Icon), findsNWidgets(5));
      final Finder tabFilter = find.descendant(
        of: find.byType(V2TabBar),
        matching: find.byType(BackdropFilter),
      );
      expect(tabFilter, findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);

      // Tabular digits on live numeric displays.
      final TextStyle numStyle = tester.widget<Text>(find.text('510')).style!;
      expect(
        numStyle.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      final TextStyle odoStyle = tester.widget<Text>(find.text('8,642')).style!;
      expect(
        odoStyle.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      for (final String tyre in <String>['250', '248', '252', '249']) {
        expect(
          tester.widget<Text>(find.text(tyre)).style!.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
      }

      // The static chart appendix is present below the fold.
      expect(find.byType(V2BarChart), findsOneWidget);
      expect(find.text('近 7 日里程 (km)'), findsOneWidget);

      // Scroll to the chart and confirm it is reachable without exceptions.
      await tester.drag(
        find.byKey(const ValueKey('v2-dashboard-scroll')),
        const Offset(0, -700),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final Offset chartTopLeft = tester.getTopLeft(find.byType(V2BarChart));
      expect(chartTopLeft.dy, lessThan(844));
      expect(
        chartTopLeft.dy + tester.getSize(find.byType(V2BarChart)).height,
        greaterThan(0),
      );
    });

    testWidgets('wide desktop centers the same 390×844 frame', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _app(DashboardSpikeScreen(now: DateTime(2026, 10, 19, 10, 48))),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      final Rect frame = tester.getRect(
        find.byKey(const ValueKey('v2-phone-frame')),
      );
      expect(frame.center.dx, closeTo(640, 0.01));
      expect(frame.size, const Size(390, 844));
      expect(frame.top, 28);
    });

    testWidgets('clock label pads single-digit hours and minutes', (
      WidgetTester tester,
    ) async {
      _phoneViewport(tester);
      await tester.pumpWidget(
        _app(DashboardSpikeScreen(now: DateTime(2026, 1, 2, 3, 4))),
      );
      await tester.pump();
      expect(find.text('更新于 03:04'), findsOneWidget);
    });
  });
}

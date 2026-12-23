// P3 production-component behaviour tests: control grid placement, SOC ring
// state branches, linked-chart scrolling/selection and reduce-motion fallback.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/theme/tokens.dart';
import 'package:zeekr_dash/widgets/bar_chart.dart'
    show V2BarPoint, V2ChartLink, v2NiceMax;
import 'package:zeekr_dash/widgets/bar_chart_linked.dart';
import 'package:zeekr_dash/widgets/control_grid.dart';
import 'package:zeekr_dash/widgets/soc_ring.dart';

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(body: Center(child: child)),
  ),
);

List<V2ControlItem> _items() => <V2ControlItem>[
  for (int i = 0; i < 12; i++)
    V2ControlItem(
      id: 'c$i',
      cmd: 'cmd-$i',
      label: '控制$i',
      icon: 'ctrl-lock',
      color: V2Color.accent,
      kind: V2ControlKind.action,
    ),
  const V2ControlItem(
    id: 'find',
    cmd: 'ctrl-find-car',
    label: '寻车',
    icon: 'ctrl-find-car',
    color: V2Color.accent,
    kind: V2ControlKind.action,
    wide: true,
  ),
  const V2ControlItem(
    id: 'refresh',
    cmd: 'ctrl-refresh',
    label: '刷新',
    icon: 'ctrl-refresh',
    color: V2Color.accent,
    kind: V2ControlKind.action,
  ),
];

const List<V2BarPoint> _points = <V2BarPoint>[
  V2BarPoint(label: '周一', value: 12),
  V2BarPoint(label: '周二', value: 30),
  V2BarPoint(label: '周三', value: 22),
  V2BarPoint(label: '周四', value: 41),
  V2BarPoint(label: '周五', value: 18),
  V2BarPoint.missing(label: '周六'),
  V2BarPoint(label: '周日', value: 36),
];

/// Scroll position of the horizontal bar scroll view in chart [chartIndex].
ScrollPosition _scrollOf(WidgetTester tester, int chartIndex) {
  final Finder scrollable = find.descendant(
    of: find.byType(V2LinkedBarChart).at(chartIndex),
    matching: find.byType(Scrollable),
  );
  return tester.state<ScrollableState>(scrollable).position;
}

/// Full-growth height of a 7-day bar (bars area 112px, missing = 8px stub).
double _fullBarHeight(V2BarPoint point, double max) {
  final double? total = point.total;
  return total == null ? 8 : math.max(2, (total / max * 112).roundToDouble());
}

void main() {
  test('V2ControlGrid rowsOf keeps wide items on the same line', () {
    final List<List<V2ControlItem>> rows = V2ControlGrid.rowsOf(_items());
    expect(rows.length, 5);
    for (final List<V2ControlItem> row in rows) {
      expect(
        row.fold<int>(0, (int s, V2ControlItem e) => s + e.span),
        lessThanOrEqualTo(3),
      );
    }
    expect(rows.last.map((V2ControlItem e) => e.id).toList(), <String>[
      'find',
      'refresh',
    ]);
  });

  testWidgets('V2ControlGrid taps honour enabled and report the item', (
    WidgetTester tester,
  ) async {
    final List<String> taps = <String>[];
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 390,
          child: V2ControlGrid(
            items: _items(),
            onTap: (V2ControlItem item) => taps.add(item.id),
          ),
        ),
      ),
    );
    await tester.tap(find.text('寻车'));
    await tester.pump();
    expect(taps, <String>['find']);

    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 390,
          child: V2ControlGrid(
            items: _items(),
            enabled: false,
            onTap: (V2ControlItem item) => taps.add(item.id),
          ),
        ),
      ),
    );
    await tester.tap(find.text('寻车'));
    await tester.pump();
    expect(taps, <String>['find']);
  });

  group('V2SocRing state branches', () {
    testWidgets('unknown value shows -- and never a misleading 0%', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_host(const V2SocRing(value: null)));
      expect(find.text('--'), findsOneWidget);
      expect(find.text('0%'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('charging shows the caption and semantics', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(const V2SocRing(value: 68, isCharging: true)),
      );
      // The charging breathe is an infinite repeat — pumpAndSettle would hang.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('充电中'), findsOneWidget);
      expect(find.bySemanticsLabel('电量 68 百分比，正在充电'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('low battery capsule is static under reduce motion', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(const V2SocRing(value: 18), reduceMotion: true),
      );
      await tester.pumpAndSettle();
      expect(find.text('电量偏低'), findsOneWidget);
      expect(find.bySemanticsLabel('电量 18 百分比，电量偏低'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('V2LinkedBarChart', () {
    testWidgets('two charts share one link and scroll together', (
      WidgetTester tester,
    ) async {
      final V2ChartLink link = V2ChartLink();
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 390,
            height: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                V2LinkedBarChart(
                  title: '近 7 日里程 (km)',
                  points: _points,
                  link: link,
                ),
                V2LinkedBarChart(
                  title: '近 7 日能耗 (kWh)',
                  points: _points,
                  link: link,
                  baseDelay: 0.12,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(V2LinkedBarChart), findsNWidgets(2));
      expect(find.text('近 7 日里程 (km)'), findsOneWidget);
      // initOffsetIfNeeded parks the shared offset at the newest days.
      expect(link.offset, greaterThan(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('selecting via the link shows the tooltip', (
      WidgetTester tester,
    ) async {
      final V2ChartLink link = V2ChartLink();
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 390,
            child: V2LinkedBarChart(
              title: '近 7 日里程 (km)',
              points: _points,
              unit: 'km',
              link: link,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      link.select(3);
      await tester.pump();
      expect(find.textContaining('周四'), findsWidgets);
      expect(find.textContaining('41 km'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduce motion settles without a running entrance animation', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 390,
            child: V2LinkedBarChart(title: '近 7 日里程 (km)', points: _points),
          ),
          reduceMotion: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(V2LinkedBarChart), findsOneWidget);
      // Reduce motion shows the final state immediately: growth == 1, so every
      // bar body is drawn at its full target height (not mid-growth).
      final double max = v2NiceMax(41);
      expect(max, 50);
      for (int i = 0; i < _points.length; i++) {
        final Size size = tester.getSize(
          find.byKey(ValueKey<String>('v2-linked-bar-body-$i')),
        );
        expect(
          size.height,
          _fullBarHeight(_points[i], max),
          reason: 'bar $i height at growth=1',
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'reduce motion still parks the linked charts at the newest day',
      (WidgetTester tester) async {
        final V2ChartLink link = V2ChartLink();
        await tester.pumpWidget(
          _host(
            SizedBox(
              width: 390,
              height: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  V2LinkedBarChart(
                    title: '近 7 日里程 (km)',
                    points: _points,
                    link: link,
                  ),
                  V2LinkedBarChart(
                    title: '近 7 日能耗 (kWh)',
                    points: _points,
                    link: link,
                    baseDelay: 0.12,
                  ),
                ],
              ),
            ),
            reduceMotion: true,
          ),
        );
        await tester.pumpAndSettle();
        for (int i = 0; i < 2; i++) {
          final ScrollPosition position = _scrollOf(tester, i);
          expect(
            position.maxScrollExtent,
            greaterThan(0),
            reason: 'chart $i must overflow so scrolling is observable',
          );
          expect(
            position.pixels,
            closeTo(position.maxScrollExtent, 0.01),
            reason: 'chart $i must start at the newest day under reduce motion',
          );
        }
        expect(link.offset, greaterThan(0));
        expect(
          link.offset,
          closeTo(_scrollOf(tester, 0).maxScrollExtent, 0.01),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('a dependency change does not replay the entrance', (
      WidgetTester tester,
    ) async {
      final V2ChartLink link = V2ChartLink();
      Widget build(Brightness brightness) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            disableAnimations: false,
            platformBrightness: brightness,
          ),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 390,
                child: V2LinkedBarChart(
                  title: '近 7 日里程 (km)',
                  points: _points,
                  link: link,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(build(Brightness.light));
      await tester.pumpAndSettle();
      final Finder thursday = find.byKey(
        const ValueKey<String>('v2-linked-bar-body-3'),
      );
      final Finder monday = find.byKey(
        const ValueKey<String>('v2-linked-bar-body-0'),
      );
      final double full = tester.getSize(thursday).height;
      final double short = tester.getSize(monday).height;
      expect(full, 92); // 41 / 50 * 112 = 91.84 → 92
      expect(short, 27); // 12 / 50 * 112 = 26.88 → 27
      expect(link.offset, greaterThan(0));

      // Only MediaQuery data changes (no new points, no size change): the
      // entrance must not restart from 0.
      await tester.pumpWidget(build(Brightness.dark));
      await tester.pump();
      expect(tester.getSize(thursday).height, full);
      expect(tester.getSize(monday).height, short);
      expect(tester.takeException(), isNull);
    });

    testWidgets('new data replays the entrance once from zero', (
      WidgetTester tester,
    ) async {
      final V2ChartLink link = V2ChartLink();
      Widget build(List<V2BarPoint> points) => _host(
        SizedBox(
          width: 390,
          child: V2LinkedBarChart(
            title: '近 7 日里程 (km)',
            points: points,
            link: link,
          ),
        ),
      );
      await tester.pumpWidget(build(_points));
      await tester.pumpAndSettle();
      final Finder body = find.byKey(
        const ValueKey<String>('v2-linked-bar-body-3'),
      );
      expect(tester.getSize(body).height, 92);

      final List<V2BarPoint> next = <V2BarPoint>[
        for (final V2BarPoint p in _points)
          if (p.label == '周四') const V2BarPoint(label: '周四', value: 50) else p,
      ];
      await tester.pumpWidget(build(next));
      // 100ms into the replayed 0.82s entrance: the final bar (stagger 132ms)
      // has not started growing yet, so its body is 0 high.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getSize(body).height, lessThan(92));
      await tester.pumpAndSettle();
      // New target: 50 / 50 * 112 = 112, full growth.
      expect(tester.getSize(body).height, 112);
      expect(tester.takeException(), isNull);
    });
  });
}

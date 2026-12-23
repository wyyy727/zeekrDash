// P3 component-library smoke & behaviour tests.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/theme/motion.dart';
import 'package:zeekr_dash/theme/tokens.dart';
import 'package:zeekr_dash/widgets/count_up.dart';
import 'package:zeekr_dash/widgets/keyboard.dart';
import 'package:zeekr_dash/widgets/network_progress_bar.dart';
import 'package:zeekr_dash/widgets/pill.dart';
import 'package:zeekr_dash/widgets/segmented.dart';
import 'package:zeekr_dash/widgets/skeleton.dart';
import 'package:zeekr_dash/widgets/states.dart';

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  group('V2SourcePill', () {
    testWidgets('shows the four data-source captions', (
      WidgetTester tester,
    ) async {
      for (final (V2DataSource source, String? label)
          in <(V2DataSource, String?)>[
            (V2DataSource.mock, '模拟数据'),
            (V2DataSource.offline, '离线 · 模拟数据'),
            (V2DataSource.needsLogin, '未登录'),
            (V2DataSource.live, null),
          ]) {
        await tester.pumpWidget(_host(V2SourcePill(source: source)));
        if (label == null) {
          expect(find.text('模拟数据'), findsNothing);
        } else {
          expect(find.text(label), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });

  testWidgets('V2Chip reports taps and selection', (WidgetTester tester) async {
    int taps = 0;
    await tester.pumpWidget(
      _host(V2Chip(label: '10月', selected: true, onTap: () => taps++)),
    );
    expect(find.text('10月'), findsOneWidget);
    await tester.tap(find.text('10月'));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('V2Segmented fires onChanged', (WidgetTester tester) async {
    int? picked;
    await tester.pumpWidget(
      _host(
        V2Segmented(
          labels: const <String>['近7天', '近30天'],
          selectedIndex: 0,
          onChanged: (int i) => picked = i,
        ),
      ),
    );
    await tester.tap(find.text('近30天'));
    await tester.pump();
    expect(picked, 1);
  });

  testWidgets('V2StateView switches between all four states', (
    WidgetTester tester,
  ) async {
    for (final (V2ViewState state, String? text) in <(V2ViewState, String?)>[
      (V2ViewState.ready, 'OK'),
      (V2ViewState.loading, null),
      (V2ViewState.empty, '暂无数据'),
      (V2ViewState.error, '数据没有读到'),
    ]) {
      await tester.pumpWidget(
        _host(V2StateView(state: state, ready: const Text('OK'))),
      );
      if (text == null) {
        // Loading is a semantic-only state: shimmer bars, no visible caption.
        expect(find.byType(V2SkeletonCard), findsNWidgets(2));
      } else {
        expect(find.text(text), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  test('V2CountUpText formats decimals and thousands', () {
    expect(
      const V2CountUpText(value: 8642, groupThousands: true).format(8642),
      '8,642',
    );
    expect(
      const V2CountUpText(
        value: 15.8,
        decimals: 1,
        suffix: ' kWh/100km',
      ).format(15.8),
      '15.8 kWh/100km',
    );
  });

  testWidgets('reduce-motion collapses shimmer and progress animation', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[V2SkeletonCard(lines: 2), V2NetworkProgressBar()],
        ),
        reduceMotion: true,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final Color staticColor = _skeletonColor(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect(_skeletonColor(tester), staticColor);
    // No shimmer ticker may be running under reduce motion.
    expect(tester.binding.transientCallbackCount, 0);
    final V2MotionPolicy policy = V2MotionPolicy.of(
      tester.element(find.byType(V2SkeletonCard)),
    );
    expect(policy.animationsDisabled, isTrue);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    // Indeterminate progress is pinned to a static 0.35 value under reduce.
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.35,
    );
  });

  testWidgets('V2SkeletonBar uses the Swift 14px / radius-7 geometry', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host(const V2SkeletonBar(), reduceMotion: true));
    expect(tester.getSize(find.byType(V2SkeletonBar)).height, 14);
    final BoxDecoration decoration = _skeletonDecoration(tester);
    expect(decoration.borderRadius, BorderRadius.circular(7));
    // Swift: skeletonFill.opacity(reduceMotion ? 0.7 : ...).
    expect(
      decoration.color,
      V2Color.skeletonFill.withValues(alpha: V2Color.skeletonFill.a * 0.7),
    );
  });

  testWidgets('V2SkeletonBar shimmers between lerped alpha values', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host(const V2SkeletonBar()));
    final Color start = _skeletonColor(tester);
    expect(
      start,
      V2Color.skeletonFill.withValues(alpha: V2Color.skeletonFill.a * 0.55),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final Color mid = _skeletonColor(tester);
    expect(mid, isNot(start));
    expect(mid.a, greaterThan(start.a));
    expect(mid.a, lessThanOrEqualTo(V2Color.skeletonFill.a * 0.9 + 1e-6));
    // Stop the repeating ticker so the test can end cleanly.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('V2NetworkProgressBar keeps a determinate value', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(const V2NetworkProgressBar(progress: 0.6), reduceMotion: true),
    );
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.6,
    );
    await tester.pumpWidget(_host(const V2NetworkProgressBar()));
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      isNull,
    );
  });

  group('V2CountUpText', () {
    testWidgets('first appearance counts up from 0 to the value', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(const V2CountUpText(value: 8642, groupThousands: true)),
      );
      expect(find.text('0'), findsOneWidget);
      expect(find.text('8,642'), findsNothing);
      await tester.pump(const Duration(milliseconds: 150));
      // Mid-flight: neither 0 nor the final value.
      expect(find.text('0'), findsNothing);
      expect(find.text('8,642'), findsNothing);
      expect(find.textContaining(','), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('8,642'), findsOneWidget);
    });

    testWidgets('reduce motion shows the final value on the first frame', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(const V2CountUpText(value: 68, suffix: '%'), reduceMotion: true),
      );
      expect(find.text('68%'), findsOneWidget);
      expect(find.text('0%'), findsNothing);
    });
  });

  testWidgets('loading state announces once and hides skeleton labels', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(const V2LoadingState()));
    expect(find.bySemanticsLabel('正在加载…'), findsOneWidget);
    expect(find.bySemanticsLabel('加载中'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    handle.dispose();
  });

  testWidgets('V2KeyboardDismiss wraps its child', (WidgetTester tester) async {
    await tester.pumpWidget(
      _host(const V2KeyboardDismiss(child: Text('wrapped'))),
    );
    expect(find.text('wrapped'), findsOneWidget);
    expect(
      V2KeyboardHeight.isVisible(tester.element(find.text('wrapped'))),
      isFalse,
    );
  });

  test('theme tokens remain the P0.5 contract', () {
    expect(V2Metrics.tabBarHeight, 62);
    expect(V2Color.accent, const Color(0xFF6742E8));
    expect(V2MotionDuration.sheetIn, const Duration(milliseconds: 320));
  });
}

BoxDecoration _skeletonDecoration(WidgetTester tester) {
  final Container bar = tester.widget<Container>(
    find
        .descendant(
          of: find.byType(V2SkeletonBar),
          matching: find.byType(Container),
        )
        .first,
  );
  return bar.decoration! as BoxDecoration;
}

Color _skeletonColor(WidgetTester tester) => _skeletonDecoration(tester).color!;

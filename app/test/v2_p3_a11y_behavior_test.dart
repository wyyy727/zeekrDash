// P3 regression: screen-reader activation (SemanticsAction.tap), 44px hit
// targets, glass reduce-motion policy, alert barrier behaviour and the
// date-wheel tap clamp. Audit findings: P3 §4 items 1, 6, 7, 8, 9, 10, 20.

import 'dart:ui' show SemanticsAction;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart' show SemanticsNode;
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/theme/tokens.dart';
import 'package:zeekr_dash/widgets/alert.dart';
import 'package:zeekr_dash/widgets/bottom_sheet.dart';
import 'package:zeekr_dash/widgets/date_time_picker.dart';
import 'package:zeekr_dash/widgets/glass_tab_bar.dart';
import 'package:zeekr_dash/widgets/login_wall.dart';
import 'package:zeekr_dash/widgets/pill.dart';
import 'package:zeekr_dash/widgets/segmented.dart';
import 'package:zeekr_dash/widgets/stale_banner.dart';

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(body: Center(child: child)),
  ),
);

/// True when the semantics node with [label] advertises a tap action, i.e. a
/// screen reader can activate it (the GestureDetector below must not be the
/// only handler).
bool _hasTap(WidgetTester tester, String label) {
  final SemanticsNode node = tester.getSemantics(find.bySemanticsLabel(label));
  return node.getSemanticsData().hasAction(SemanticsAction.tap);
}

/// Every GestureDetector below [root] must be at least 44 logical pixels tall.
void _expectMinTapHeight(WidgetTester tester, Finder root) {
  final Finder gestures = find.descendant(
    of: root,
    matching: find.byType(GestureDetector),
  );
  expect(gestures, findsWidgets);
  for (final Element element in gestures.evaluate()) {
    final Size size = tester.getSize(
      find.byElementPredicate((Element e) => e == element),
    );
    expect(size.height, greaterThanOrEqualTo(44), reason: '$size');
    expect(size.width, greaterThanOrEqualTo(44), reason: '$size');
  }
}

void main() {
  group('Semantics tap actions', () {
    testWidgets('V2TabBar exposes a tap action for all five tabs', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      int? tapped;
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 348,
            child: V2TabBar(onSelected: (int i) => tapped = i),
          ),
        ),
      );
      for (final V2TabDestination destination in V2Tabs.all) {
        expect(
          _hasTap(tester, destination.label),
          isTrue,
          reason: destination.label,
        );
      }
      await tester.tap(find.text('行程'));
      await tester.pump();
      expect(tapped, 1);
      handle.dispose();
    });

    testWidgets('V2Chip exposes Semantics tap and a 44px hit box', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      int taps = 0;
      await tester.pumpWidget(_host(V2Chip(label: '10月', onTap: () => taps++)));
      expect(_hasTap(tester, '10月'), isTrue);
      _expectMinTapHeight(tester, find.byType(V2Chip));
      expect(
        tester.getSize(find.byType(V2Chip)).width,
        greaterThanOrEqualTo(V2Metrics.monthChipMinWidth),
      );
      // Visual capsule stays 32 high.
      final Size visual = tester.getSize(
        find.descendant(
          of: find.byType(V2Chip),
          matching: find.byType(Container),
        ),
      );
      expect(visual.height, V2Metrics.monthChipHeight);
      await tester.tap(find.text('10月'));
      await tester.pump();
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('V2Segmented exposes tap actions and >=44px cells', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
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
      expect(_hasTap(tester, '近7天'), isTrue);
      expect(_hasTap(tester, '近30天'), isTrue);
      _expectMinTapHeight(tester, find.byType(V2Segmented));
      // The visual capsule keeps its 30px height; only the hit box grew.
      expect(
        tester
            .getSize(
              find
                  .descendant(
                    of: find.byType(V2Segmented),
                    matching: find.byType(IgnorePointer),
                  )
                  .first,
            )
            .height,
        V2Metrics.segHeight,
      );
      expect(tester.getSize(find.byType(V2Segmented)).height, 44);
      await tester.tap(find.text('近30天'));
      await tester.pump();
      expect(picked, 1);
      handle.dispose();
    });

    testWidgets('V2StaleBanner retry has a 44px hit box and tap action', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      int retries = 0;
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: V2StaleBanner(
              text: '这一轮没读到最新车况',
              detail: '上次更新较早',
              onRetry: () => retries++,
            ),
          ),
        ),
      );
      expect(_hasTap(tester, '重试'), isTrue);
      final Finder retryGesture = find.descendant(
        of: find.byType(V2StaleBanner),
        matching: find.byType(GestureDetector),
      );
      expect(tester.getSize(retryGesture).height, greaterThanOrEqualTo(44));
      expect(tester.getSize(retryGesture).width, greaterThanOrEqualTo(44));
      await tester.tap(find.text('重试'));
      await tester.pump();
      expect(retries, 1);
      handle.dispose();
    });

    testWidgets('V2BottomSheet header buttons expose tap actions', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      int closed = 0;
      int trailing = 0;
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 390,
            height: 560,
            child: V2BottomSheet(
              title: '筛选',
              trailingTitle: '保存',
              onTrailing: () => trailing++,
              onClose: () => closed++,
              child: const Text('内容'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(_hasTap(tester, '关闭'), isTrue);
      expect(_hasTap(tester, '保存'), isTrue);
      await tester.tap(find.text('关闭'));
      await tester.pump();
      expect(closed, 1);
      await tester.tap(find.text('保存'));
      await tester.pump();
      expect(trailing, 1);
      handle.dispose();
    });

    testWidgets('V2LoginWall button exposes tap action', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      int go = 0;
      await tester.pumpWidget(
        _host(
          SizedBox(width: 320, child: V2LoginWall(onGoSettings: () => go++)),
        ),
      );
      expect(_hasTap(tester, '去登录'), isTrue);
      expect(tester.getSize(find.byType(GestureDetector)).height, 44);
      await tester.tap(find.text('去登录'));
      await tester.pump();
      expect(go, 1);
      handle.dispose();
    });

    testWidgets('V2AlertCard buttons expose tap actions and 44px hit boxes', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      int cancels = 0;
      int confirms = 0;
      await tester.pumpWidget(
        _host(
          V2AlertCard(
            title: '删除站点',
            message: '确认删除这个站点吗？',
            cancelTitle: '先不删',
            confirmTitle: '确定删除',
            onCancel: () => cancels++,
            onConfirm: () => confirms++,
          ),
        ),
      );
      expect(_hasTap(tester, '先不删'), isTrue);
      expect(_hasTap(tester, '确定删除'), isTrue);
      final Finder gestures = find.descendant(
        of: find.byType(V2AlertCard),
        matching: find.byType(GestureDetector),
      );
      expect(gestures, findsNWidgets(2));
      for (int i = 0; i < 2; i++) {
        expect(tester.getSize(gestures.at(i)).height, greaterThanOrEqualTo(44));
      }
      await tester.tap(find.text('先不删'));
      await tester.pump();
      await tester.tap(find.text('确定删除'));
      await tester.pump();
      expect(cancels, 1);
      expect(confirms, 1);
      handle.dispose();
    });

    testWidgets('V2DateTimePickerSheet header and wheel rows are tappable', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final int year = DateTime.now().year;
      int cancels = 0;
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 390,
            child: V2DateTimePickerSheet(
              title: '选择时间',
              initialText: '$year-03-31 10:00',
              onDone: (_) {},
              onCancel: () => cancels++,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(_hasTap(tester, '取消'), isTrue);
      expect(_hasTap(tester, '完成'), isTrue);
      expect(_hasTap(tester, '月 5'), isTrue);
      expect(_hasTap(tester, '日 31'), isTrue);
      // Tapping a month row is the only interaction here: it must use the
      // Semantics tap path.
      final SemanticsNode month = tester.getSemantics(
        find.bySemanticsLabel('月 5'),
      );
      tester.binding.renderViews.first.owner!.semanticsOwner!.performAction(
        month.id,
        SemanticsAction.tap,
      );
      await tester.pumpAndSettle();
      expect(_hasTap(tester, '月 5'), isTrue);
      await tester.tap(find.text('取消'));
      await tester.pump();
      expect(cancels, 1);
      handle.dispose();
    });
  });

  testWidgets('tapping alert content keeps it open; barrier tap dismisses', (
    WidgetTester tester,
  ) async {
    int confirmed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => Center(
              child: TextButton(
                onPressed: () {
                  showV2Alert<int>(
                    context: context,
                    item: 7,
                    title: '删除站点',
                    message: '确认删除这个站点吗？',
                    confirmTitle: '确定删除',
                    onConfirm: (int value) => confirmed = value,
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('确认删除这个站点吗？'), findsOneWidget);

    // A tap on the card's own title/message must not dismiss the dialog.
    await tester.tap(find.text('确认删除这个站点吗？'));
    await tester.pumpAndSettle();
    expect(find.text('确认删除这个站点吗？'), findsOneWidget);
    expect(confirmed, 0);

    // Only the barrier (outside the card) dismisses.
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('确认删除这个站点吗？'), findsNothing);
    expect(confirmed, 0);
  });

  testWidgets('date wheel tap 3/31 -> 5月 passes April without clamping to 30', (
    WidgetTester tester,
  ) async {
    final int year = DateTime.now().year;
    String? done;
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 390,
          child: V2DateTimePickerSheet(
            title: '选择时间',
            initialText: '$year-03-31 10:00',
            onDone: (String value) => done = value,
            onCancel: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('月 5'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50)); // mid-animation
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pump();
    expect(done, '$year-05-31 10:00');
  });

  testWidgets('date wheel tap 10/31 -> 12月 crosses November without clamping', (
    WidgetTester tester,
  ) async {
    final int year = DateTime.now().year;
    String? done;
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 390,
          child: V2DateTimePickerSheet(
            title: '选择时间',
            initialText: '$year-10-31 10:00',
            onDone: (String value) => done = value,
            onCancel: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    // The wheel is still showing 12月 in the visible window (initial 10月).
    await tester.tap(find.bySemanticsLabel('月 12'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50)); // passes November
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pump();
    expect(done, '$year-12-31 10:00');
  });

  group('glass policy', () {
    testWidgets('tab bar stays opaque white pill without blur in all motion modes', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(SizedBox(width: 348, child: V2TabBar(onSelected: (_) {}))),
      );
      expect(
        find.descendant(
          of: find.byType(V2TabBar),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );

      await tester.pumpWidget(
        _host(
          SizedBox(width: 348, child: V2TabBar(onSelected: (_) {})),
          reduceMotion: true,
        ),
      );
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(V2TabBar),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('tab press scale does not animate under reduce motion', (
      WidgetTester tester,
    ) async {
      Future<void> pressAndRead(bool reduce, double expectedScale) async {
        await tester.pumpWidget(
          _host(
            SizedBox(width: 348, child: V2TabBar(onSelected: (_) {})),
            reduceMotion: reduce,
          ),
        );
        final TestGesture gesture = await tester.startGesture(
          tester.getCenter(find.text('车况')),
        );
        await tester.pump(const Duration(milliseconds: 160));
        final Iterable<AnimatedScale> scales = tester.widgetList<AnimatedScale>(
          find.descendant(
            of: find.byType(V2TabBar),
            matching: find.byType(AnimatedScale),
          ),
        );
        expect(scales, isNotEmpty);
        if (reduce) {
          // No pressed scale at all under reduce motion: every tab stays at 1.
          for (final AnimatedScale scale in scales) {
            expect(scale.scale, 1.0);
            expect(scale.duration, Duration.zero);
          }
        } else {
          // Only the pressed tab scales down (target property of AnimatedScale).
          expect(
            scales.map((AnimatedScale s) => s.scale),
            contains(expectedScale),
          );
        }
        await gesture.cancel();
        await tester.pump();
      }

      await pressAndRead(false, V2Motion.tabPressedScale);
      await tester.pumpWidget(const SizedBox.shrink());
      await pressAndRead(true, 1.0);
      expect(tester.takeException(), isNull);
    });
  });
}

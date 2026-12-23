// P3 acceptance: the Chrome five-state showcase renders standalone and every
// state switch leaves the tree valid. Truth: docs/v3-重构总计划.md §P3.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zeekr_dash/features/showcase/components_showcase_page.dart';
import 'package:zeekr_dash/widgets/network_progress_bar.dart';
import 'package:zeekr_dash/widgets/skeleton.dart';

Widget _host() => MaterialApp(
  // Must sit INSIDE MaterialApp (builder): a MediaQuery above MaterialApp is
  // replaced by WidgetsApp with the test view's 800×600 / animations-on data.
  builder: (BuildContext context, Widget? child) => MediaQuery(
    data: const MediaQueryData(
      size: Size(390, 844),
      devicePixelRatio: 2,
      disableAnimations: true,
    ),
    child: child!,
  ),
  home: ComponentsShowcasePage(updatedAt: DateTime(2026, 12, 23, 9, 5)),
);

Future<void> _switchTo(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('showcase renders the mock chrome and the component catalogue', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host());
    await tester.pumpAndSettle();

    final BuildContext page = tester.element(
      find.byType(ComponentsShowcasePage),
    );
    expect(MediaQuery.sizeOf(page), const Size(390, 844));
    expect(MediaQuery.maybeDisableAnimationsOf(page), isTrue);
    expect(find.text('V2 组件展示 · 五状态验收'), findsOneWidget);
    expect(find.text('更新于 09:05'), findsOneWidget);
    expect(find.text('模拟数据'), findsWidgets);
    expect(find.text('总里程'), findsOneWidget);
    expect(find.byType(V2SkeletonCard), findsWidgets);
    expect(find.byType(V2NetworkProgressBar), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('five-state switcher covers loading / empty / error / stale', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host());
    await tester.pumpAndSettle();

    await _switchTo(tester, '加载');
    expect(find.byType(V2NetworkProgressBar), findsWidgets);
    expect(find.text('总里程'), findsNothing);

    await _switchTo(tester, '空');
    expect(find.text('能耗数据没有读到'), findsOneWidget);
    expect(find.text('下拉刷新可以再试一次'), findsOneWidget);

    await _switchTo(tester, '错');
    expect(find.textContaining('数据没有读到'), findsWidgets);

    await _switchTo(tester, '过期');
    expect(find.text('重试'), findsWidgets);
    // Stale keeps cached content visible underneath the banner.
    expect(find.text('总里程'), findsOneWidget);

    await _switchTo(tester, '默认');
    expect(find.text('总里程'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

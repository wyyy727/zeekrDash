import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/config/app_config.dart';
import 'package:zeekr_dash/features/shell/app_shell.dart';
import 'package:zeekr_dash/main.dart';
import 'package:zeekr_dash/p0_shell.dart';
import 'package:zeekr_dash/state/app_scope.dart';
import 'package:zeekr_dash/widgets/bottom_sheet.dart';
import 'package:zeekr_dash/widgets/toast.dart';

Widget _p0Shell(AppConfig config) => MaterialApp(home: P0Shell(config: config));

void main() {
  testWidgets('无密钥构建进入 mock 空壳', (WidgetTester tester) async {
    await tester.pumpWidget(_p0Shell(const AppConfig()));

    expect(find.text('极氪看板'), findsOneWidget);
    expect(find.text('模拟数据'), findsOneWidget);
    expect(find.text('缺少 6 项极氪配置，使用演示数据'), findsOneWidget);
    expect(find.text('已配置密钥'), findsNothing);
  });

  testWidgets('已配置密钥时空壳不再显示 mock', (WidgetTester tester) async {
    const config = AppConfig(
      hmacAccessKey: 'dummy-access',
      hmacSecretKey: 'dummy-secret',
      passwordPublicKey: 'dummy-public-key',
      prodSecret: 'dummy-prod-secret',
      vinKey: 'dummy-vin-key',
      vinIv: 'dummy-vin-iv',
    );
    await tester.pumpWidget(_p0Shell(config));

    expect(find.text('已配置密钥'), findsOneWidget);
    expect(find.text('真车链路待 P1 接入'), findsOneWidget);
    expect(find.text('模拟数据'), findsNothing);
  });

  testWidgets('根应用根主题锁定浅色模式，首屏为 P4 接线骨架', (WidgetTester tester) async {
    await tester.pumpWidget(const ZeekrDashApp(config: AppConfig()));
    await tester.pump();
    final MaterialApp app = tester.widget<MaterialApp>(
      find.byType(MaterialApp),
    );

    expect(app.themeMode, ThemeMode.light);
    expect(app.theme?.brightness, Brightness.light);
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.text('车况'), findsWidgets);
  });

  testWidgets('AppScope 在 rootNavigator 推的浮层里仍可访问', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ZeekrDashApp(config: AppConfig()));
    await tester.pump();

    bool reached = false;
    final Future<void> sheet = showV2BottomSheet<void>(
      context: tester.element(find.byType(AppShell)),
      title: '测试浮层',
      child: Builder(
        builder: (BuildContext context) {
          // 验证码弹层等 rootNavigator 路由里要调用 AppScope.of(context)。
          reached =
              AppScope.of(context).settings == AppScope.settingsOf(context);
          return const SizedBox.shrink();
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(reached, isTrue);
    Navigator.of(
      tester.element(find.byType(AppShell)),
      rootNavigator: true,
    ).pop();
    await sheet;
  });

  testWidgets('V2Toast 通过根 Overlay 弹出时文字无下划线且有 Material 祖先', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => Center(
              child: TextButton(
                onPressed: () => V2Toast.show(context, '指令已提交至车辆'),
                child: const Text('弹提示'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('弹提示'));
    await tester.pump(const Duration(milliseconds: 300));

    final Finder toastText = find.text('指令已提交至车辆');
    expect(toastText, findsOneWidget);
    final Text textWidget = tester.widget<Text>(toastText);
    expect(textWidget.style?.decoration, TextDecoration.none);
    final DefaultTextStyle defaultStyle = DefaultTextStyle.of(
      tester.element(toastText),
    );
    expect(defaultStyle.style.decoration, isNot(TextDecoration.underline));
    expect(
      find.ancestor(of: toastText, matching: find.byType(Material)),
      findsWidgets,
    );

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(toastText, findsNothing);
  });
}

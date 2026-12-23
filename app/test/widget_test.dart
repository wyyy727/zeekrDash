import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/config/app_config.dart';
import 'package:zeekr_dash/features/shell/app_shell.dart';
import 'package:zeekr_dash/main.dart';
import 'package:zeekr_dash/p0_shell.dart';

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
}

import 'package:material_ui/material_ui.dart';

import 'config/app_config.dart';
import 'features/dashboard/dashboard_spike_page.dart';
import 'theme/tokens.dart';

void main() {
  runApp(ZeekrDashApp(config: AppConfig.fromEnvironment()));
}

/// v3 根应用。P0.5 首屏是静态视觉 Spike（全部为合成演示数据），
/// 真车链路仍从 P1/P4 起才接入。
class ZeekrDashApp extends StatelessWidget {
  const ZeekrDashApp({super.key, required this.config});

  /// 保留 P0 的环境配置加载（构建注入 / mock 判定），供后续阶段接线。
  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '极氪看板',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.light,
      theme: ThemeData(
        brightness: Brightness.light,
        fontFamily: 'Inter',
        colorScheme: ColorScheme.fromSeed(seedColor: V2Color.accent),
        scaffoldBackgroundColor: V2Color.bgBottom,
      ),
      home: const DashboardSpikeScreen(),
    );
  }
}

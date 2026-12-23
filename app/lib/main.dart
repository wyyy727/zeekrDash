import 'package:material_ui/material_ui.dart';

import 'config/app_config.dart';
import 'features/shell/app_shell.dart';
import 'state/app_scope.dart';
import 'theme/theme.dart';

void main() {
  runApp(ZeekrDashApp(config: AppConfig.fromEnvironment()));
}

/// v3 根应用。P4 起首屏是 [AppShell]（状态层接线的五 tab 骨架），
/// [AppScope] 负责注入 AppStore / SettingsStore 并驱动刷新与轮询。
class ZeekrDashApp extends StatelessWidget {
  const ZeekrDashApp({super.key, required this.config});

  /// 保留 P0 的环境配置加载（构建注入 / mock 判定），供后续阶段接线。
  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    // AppScope 必须包在 MaterialApp 之外：rootNavigator 推的浮层（如验证码
    // bottom sheet）不在 home 路由子树里，放 home 内会让 AppScope.of(sheetContext)
    // 找不到 InheritedNotifier 而抛空检查错。
    return AppScope(
      config: config,
      child: MaterialApp(
        title: '极氪看板',
        debugShowCheckedModeBanner: false,
        themeMode: ThemeMode.light,
        theme: V2Theme.light(),
        builder: (BuildContext context, Widget? child) =>
            V2Theme.withFixedTextScale(
              context,
              child: child ?? const SizedBox.shrink(),
            ),
        home: const AppShell(),
      ),
    );
  }
}

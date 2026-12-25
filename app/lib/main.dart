import 'package:material_ui/material_ui.dart';

import 'config/app_config.dart';
import 'features/shell/app_shell.dart';
import 'state/app_scope.dart';
import 'state/settings_store.dart';
import 'theme/app_palette.dart';
import 'theme/theme.dart';
import 'theme/tokens.dart';

void main() {
  runApp(ZeekrDashApp(config: AppConfig.fromEnvironment()));
}

/// v3 根应用。[AppScope] 负责注入 AppStore / SettingsStore 并驱动刷新与轮询。
/// 外观主题（themeId）变化时同步色板并重建 home 子树，使读取 V2Color 的页面全部换肤。
class ZeekrDashApp extends StatelessWidget {
  const ZeekrDashApp({super.key, required this.config});

  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    // AppScope 必须包在 MaterialApp 之外：rootNavigator 推的浮层（如验证码
    // bottom sheet）不在 home 路由子树里，放 home 内会让 AppScope.of(sheetContext)
    // 找不到 InheritedNotifier 而抛空检查错。
    return AppScope(
      config: config,
      child: Builder(
        builder: (BuildContext context) {
          final SettingsStore settings = AppScope.settingsOf(context);
          final AppPalette palette = AppPalettes.byId(settings.themeId);
          V2Color.applyPalette(palette);
          return MaterialApp(
            title: '极氪看板',
            debugShowCheckedModeBanner: false,
            themeMode: ThemeMode.light,
            theme: V2Theme.light(),
            builder: (BuildContext context, Widget? child) =>
                V2Theme.withFixedTextScale(
                  context,
                  child: child ?? const SizedBox.shrink(),
                ),
            home: KeyedSubtree(
              key: ValueKey<String>('app-home-${palette.id}'),
              child: const AppShell(),
            ),
          );
        },
      ),
    );
  }
}

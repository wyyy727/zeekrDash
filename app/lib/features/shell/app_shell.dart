// 新版五屏壳层：车况 / 行程 / 充电 / 数据 / 设置（车控融入车况页）。
//
// 只负责 tab 切换、全局 V2Background + 底部 V2TabBar、回落提示和 toast；
// 各页自己读取 AppStore / AppScope 并处理登录墙、stale 横幅与刷新入口。

import 'package:material_ui/material_ui.dart';

import '../../state/app_scope.dart';
import '../../state/app_store.dart';
import '../../theme/tokens.dart';
import '../../widgets/glass_tab_bar.dart';
import '../../widgets/toast.dart';
import '../../widgets/v2_background.dart';
import '../charges/charges_page.dart';
import '../data_stats/data_stats_page.dart';
import '../dashboard/dashboard_page.dart';
import '../settings/settings_page.dart';
import '../trips/trips_page.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  bool _transientScheduled = false;
  final List<Widget?> _pages = List<Widget?>.filled(5, null);

  void _go(int index) {
    if (_index == index) return;
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    final AppStore store = AppScope.of(context);
    _handleTransient(context, store);
    final List<Widget> pages = <Widget>[
      DashboardPage(onGoSettings: () => _go(4)),
      TripsPage(onGoSettings: () => _go(4)),
      ChargesPage(onGoSettings: () => _go(4)),
      DataStatsPage(onGoSettings: () => _go(4)),
      SettingsPage(onGoHome: () => _go(0)),
    ];
    _pages[_index] ??= pages[_index];
    return Scaffold(
      backgroundColor: V2Color.bgTop,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: SizedBox.expand(
            child: Stack(
              children: <Widget>[
                const V2Background(),
                SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.only(
                      bottom: V2Metrics.tabBarHeight,
                    ),
                    child: IndexedStack(
                      index: _index,
                      sizing: StackFit.expand,
                      children: <Widget>[
                        for (int i = 0; i < 5; i++)
                          _pages[i] ?? const SizedBox.shrink(),
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      V2Metrics.screenPadding,
                      0,
                      V2Metrics.screenPadding,
                      V2Metrics.tabBarBottomGap,
                    ),
                    child: V2TabBar(selectedIndex: _index, onSelected: _go),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 回落弹框 / toast 都延到帧后，避免在 build 里弹路由或改状态。
  void _handleTransient(BuildContext context, AppStore store) {
    final String? notice = store.pendingDataSourceNotice;
    final String? toast = store.toast;
    if ((notice != null || toast != null) && !_transientScheduled) {
      _transientScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _transientScheduled = false;
        if (!mounted) return;
        if (toast != null) {
          store.clearToast();
          V2Toast.show(context, toast);
        }
        if (notice != null) {
          store.consumeDataSourceNotice();
          showDialog<void>(
            context: context,
            builder: (BuildContext dialogContext) => AlertDialog(
              title: const Text('已切换到模拟数据'),
              content: Text(notice),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('知道了'),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    _go(4);
                  },
                  child: const Text('去设置'),
                ),
              ],
            ),
          );
        }
      });
    }
  }
}

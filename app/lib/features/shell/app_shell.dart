// P4 接线骨架：五个 tab 可点，首屏读 AppStore 的只读链路。
//
// P5 会把这里除「车况」之外的四个占位体换成真实页面；本阶段只负责
// 状态层接线可验证：数据源徽标、stale 横幅、回落弹框、登录入口、
// 设置项与下拉刷新都走同一个 AppStore.refresh() 入口。

import 'package:material_ui/material_ui.dart';

import '../../state/app_scope.dart';
import '../../state/app_store.dart';
import '../../state/data_source.dart';
import '../../state/settings_store.dart';
import '../../theme/tokens.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/glass_tab_bar.dart';
import '../../widgets/pill.dart';
import '../../widgets/stale_banner.dart';
import '../../widgets/states.dart';
import '../../widgets/toast.dart';
import '../../widgets/top_bar.dart';
import '../../widgets/v2_background.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  bool _loginOpen = false;
  bool _transientScheduled = false;

  @override
  Widget build(BuildContext context) {
    final AppStore store = AppScope.of(context);
    _handleTransient(context, store);
    return Scaffold(
      body: SizedBox.expand(
        child: Stack(
          children: <Widget>[
            const V2Background(),
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: V2Metrics.tabBarHeight),
                child: Column(
                  children: <Widget>[
                    V2TopBar(
                      source: _sourceOf(store),
                      updatedAt: store.lastRefresh,
                      trailing: TextButton(
                        onPressed: () => store.refresh(reason: 'top-bar'),
                        child: const Text('刷新'),
                      ),
                    ),
                    if (store.showStaleBanner)
                      V2StaleBanner(
                        text: store.staleBannerText,
                        detail: store.errorMessage,
                        onRetry: () => store.refresh(reason: 'stale-retry'),
                      ),
                    Expanded(child: _body(store)),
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
                child: V2TabBar(
                  selectedIndex: _index,
                  onSelected: (int i) => setState(() => _index = i),
                ),
              ),
            ),
            if (_loginOpen)
              Positioned.fill(
                child: _LoginPanel(
                  store: store,
                  onClose: () => setState(() => _loginOpen = false),
                ),
              ),
          ],
        ),
      ),
    );
  }

  V2DataSource _sourceOf(AppStore store) {
    return store.needsLogin ? V2DataSource.needsLogin : store.dataMode;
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
                    setState(() => _index = 4);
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

  Widget _body(AppStore store) {
    if (_index == 4) return _settings(store);
    if (_index != 0) return _placeholder(store);
    return RefreshIndicator(
      onRefresh: () => store.refresh(reason: 'pull-to-refresh'),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(V2Metrics.screenPadding),
        children: <Widget>[
          if (store.needsLogin) _loginCard(store),
          V2StateView(
            state: _viewState(store),
            ready: store.vehicleStatus == null
                ? const SizedBox.shrink()
                : _vehicleCard(store),
            errorMessage: kStaleNotice,
            onRetry: () => store.refresh(reason: 'state-retry'),
          ),
        ],
      ),
    );
  }

  V2ViewState _viewState(AppStore store) {
    if (store.isLoading && store.vehicleStatus == null) {
      return V2ViewState.loading;
    }
    if (store.vehicleStatus == null) {
      return store.errorMessage == null ? V2ViewState.empty : V2ViewState.error;
    }
    return V2ViewState.ready;
  }

  Widget _vehicleCard(AppStore store) {
    final Map<String, dynamic> s = store.vehicleStatus!;
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('车况', style: V2Type.title14.style()),
          const SizedBox(height: V2Metrics.screenGap),
          Text('电量 ${s['soc'] ?? '--'}% · 续航 ${s['rangeKm'] ?? '--'} km'),
          Text('总里程 ${s['odometerKm'] ?? '--'} km'),
          Text(
            '车内 ${s['interiorTemp'] ?? '--'}°C · 车外 '
            '${s['exteriorTemp'] ?? '--'}°C',
          ),
          const SizedBox(height: V2Metrics.screenGap),
          Text(
            '数据源 ${store.dataMode} · 刷新轮次 ${store.refreshCount}',
            style: V2Type.note11.style(color: V2Color.text2),
          ),
        ],
      ),
    );
  }

  Widget _loginCard(AppStore store) => Padding(
    padding: const EdgeInsets.only(bottom: V2Metrics.screenGap),
    child: V2EmptyState(
      title: '未登录',
      description: kNeedsLoginNotice,
      actionLabel: '登录极氪账号',
      onAction: () => setState(() => _loginOpen = true),
    ),
  );

  Widget _placeholder(AppStore store) {
    final V2TabDestination tab = V2Tabs.all[_index];
    return ListView(
      padding: const EdgeInsets.all(V2Metrics.screenPadding),
      children: <Widget>[
        V2GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(tab.label, style: V2Type.title14.style()),
              const SizedBox(height: V2Metrics.screenGap),
              const Text('P4 骨架占位，真实页面在 P5 接线。'),
              const SizedBox(height: V2Metrics.screenGap),
              Text(
                '当前数据源 ${store.dataMode.name}',
                style: V2Type.note11.style(color: V2Color.text2),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _settings(AppStore store) {
    final SettingsStore settings = AppScope.settingsOf(context);
    return ListView(
      padding: const EdgeInsets.all(V2Metrics.screenPadding),
      children: <Widget>[
        V2GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('设置', style: V2Type.title14.style()),
              const SizedBox(height: V2Metrics.screenGap),
              _toggle(
                '优先使用模拟数据',
                settings.preferMock,
                (bool v) => _saveSetting(() => settings.setPreferMock(v)),
              ),
              _toggle(
                '车控指令总开关',
                settings.commandsEnabled,
                (bool v) => _saveSetting(() => settings.setCommandsEnabled(v)),
              ),
              _toggle(
                '地图能力',
                settings.mapEnabled,
                (bool v) => _saveSetting(() => settings.setMapEnabled(v)),
              ),
              _toggle(
                'OCR 能力',
                settings.ocrEnabled,
                (bool v) => _saveSetting(() => settings.setOcrEnabled(v)),
              ),
              const SizedBox(height: V2Metrics.screenGap),
              Text(
                '真链路：${store.usesMockClient ? '未接入（模拟数据）' : '已接入'}',
                style: V2Type.note11.style(color: V2Color.text2),
              ),
              if (store.needsLogin)
                TextButton(
                  onPressed: () => setState(() => _loginOpen = true),
                  child: const Text('登录极氪账号'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// 设置开关保存：失败不抛未捕获异常，明确告知用户「保存失败」。
  Future<void> _saveSetting(Future<void> Function() action) async {
    final AppStore store = AppScope.of(context);
    try {
      await action();
    } catch (_) {
      store.showToast('设置保存失败');
    }
  }

  Widget _toggle(String label, bool value, ValueChanged<bool> onChanged) => Row(
    children: <Widget>[
      Expanded(child: Text(label)),
      Switch(value: value, onChanged: onChanged),
    ],
  );
}

class _LoginPanel extends StatefulWidget {
  const _LoginPanel({required this.store, required this.onClose});

  final AppStore store;
  final VoidCallback onClose;

  @override
  State<_LoginPanel> createState() => _LoginPanelState();
}

class _LoginPanelState extends State<_LoginPanel> {
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;
  String? _message;

  static final RegExp _phonePattern = RegExp(r'^1\d{10}$');

  Future<void> _sendCode() async {
    final String phone = _phone.text.trim();
    if (!_phonePattern.hasMatch(phone)) {
      setState(() => _error = '请输入 11 位手机号');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      final Map<String, dynamic> result = await widget.store.sendSmsCode(phone);
      if (!mounted) return;
      if (result['success'] == true) {
        setState(() {
          _codeSent = true;
          _message = '${result['message'] ?? '验证码已发送'}';
        });
      } else {
        setState(() => _error = '${result['message'] ?? '验证码发送失败'}');
      }
    } catch (_) {
      if (mounted) setState(() => _error = '发送验证码失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() async {
    final String phone = _phone.text.trim();
    final String code = _code.text.trim();
    if (!_phonePattern.hasMatch(phone)) {
      setState(() => _error = '请输入 11 位手机号');
      return;
    }
    if (code.length < 4 || code.length > 8) {
      setState(() => _error = '请输入 4–8 位验证码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      final Map<String, dynamic> result = await widget.store.verifySmsCode(
        phone,
        code,
      );
      if (!mounted) return;
      if (result['success'] == true) {
        widget.onClose();
        return;
      }
      setState(() => _error = '${result['message'] ?? '登录失败'}');
    } catch (_) {
      if (mounted) setState(() => _error = '登录失败，请检查网络后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onClose,
      child: ColoredBox(
        color: const Color(0x66000000),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: V2GlassCard(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('登录极氪账号', style: V2Type.title14.style()),
                  const SizedBox(height: V2Metrics.screenGap),
                  const Text('手机号'),
                  TextField(controller: _phone),
                  const SizedBox(height: V2Metrics.screenGap),
                  const Text('验证码（4–8 位）'),
                  TextField(controller: _code),
                  if (_message != null)
                    Padding(
                      padding: const EdgeInsets.only(top: V2Metrics.screenGap),
                      child: Text(
                        _message!,
                        style: V2Type.note11.style(color: V2Color.text2),
                      ),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: V2Metrics.screenGap),
                      child: Text(
                        _error!,
                        style: V2Type.note11.style(color: V2Color.accent),
                      ),
                    ),
                  const SizedBox(height: V2Metrics.screenGap),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      TextButton(
                        onPressed: _busy ? null : widget.onClose,
                        child: const Text('取消'),
                      ),
                      TextButton(
                        onPressed: _busy ? null : _sendCode,
                        child: Text(_codeSent ? '重新发送' : '发送验证码'),
                      ),
                      TextButton(
                        onPressed: _busy ? null : _login,
                        child: Text(_busy ? '请稍候…' : '登录'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

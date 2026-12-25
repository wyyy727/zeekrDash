import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_core/app_state.dart';

import '../services/secure_session_store.dart';
import '../services/secure_settings_storage.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_store.dart';
import 'client_factory.dart';
import 'settings_store.dart';

/// P4 接线根：把 [AppStore] / [SettingsStore] 注入整棵子树。
///
/// 启动顺序：`settings.load()` → `refresh(startup)`（先用 mock 起屏）
/// → 非 web 且已配置时异步构造 live client → attach → 再刷一次
/// → `startPolling()`。真链路构造失败保持 mock 并明确告知用户，
/// 不弹底层异常、不落密钥。
class AppScope extends StatefulWidget {
  const AppScope({
    super.key,
    required this.config,
    required this.child,
    this.settingsStore,
  });

  final AppConfig config;
  final Widget child;
  /// 可选注入：widget 测试用内存设置存储，避免走平台安全存储通道。
  final SettingsStore? settingsStore;

  /// Web 是否显式允许真链路（本地 Edge 验证用）。
  ///
  /// 默认 false：普通 Web 预览不构造 live client；构建时带
  /// `--dart-define=ALLOW_WEB_LIVE=true` 才放行。iOS/Android 不受影响。
  static const bool allowWebLive = bool.fromEnvironment(
    'ALLOW_WEB_LIVE',
    defaultValue: false,
  );

  static AppStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AppStoreScope>()!.notifier!;

  static SettingsStore settingsOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SettingsScope>()!.notifier!;

  @override
  State<AppScope> createState() => _AppScopeState();
}

class _AppScopeState extends State<AppScope> with WidgetsBindingObserver {
  late final AppStore store;
  late final SettingsStore settings;
  ZeekrClient? _liveClient;
  bool _settingsListenerAttached = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    settings =
        widget.settingsStore ??
        SettingsStore(storage: SecureSettingsStorage());
    store = AppStore(
      config: widget.config,
      settings: settings,
      mockClient: MockZeekrClient(),
      mapClient: widget.config.tencentMapKey.isNotEmpty
          ? TencentMapClient(widget.config.tencentMapKey)
          : null,
    );
    unawaited(_bootstrap());
  }

  void _onSettingsChanged() {
    V2Color.applyPalette(AppPalettes.byId(settings.themeId));
    unawaited(store.handleSettingsChanged());
  }

  Future<void> _bootstrap() async {
    await settings.load();
    if (!mounted) return;
    // load() 本身会 notifyListeners；注册放其后，避免启动时与
    // refresh('startup') 重复触发一次「设置变更」刷新。
    settings.addListener(_onSettingsChanged);
    _settingsListenerAttached = true;
    await store.refresh(reason: 'startup');
    if (!mounted) return;
    store.startPolling();
    if (!widget.config.isConfigured) return;
    if (kIsWeb && !AppScope.allowWebLive) {
      store.reportLiveUnavailable(detail: 'Web 预览不支持真链路，当前显示模拟数据');
      return;
    }
    try {
      final ZeekrClient live = await createLiveClient(
        widget.config,
        store: SecureSessionStore(),
      );
      if (!mounted) {
        await live.close();
        return;
      }
      _liveClient = live;
      store.attachLiveClient(live);
      await store.refresh(reason: 'live-attached');
      if (!mounted) return;
      store.startPolling();
    } catch (_) {
      // 不把底层异常原文（可能含请求细节）丢给界面；只给用户可读结论。
      if (mounted) {
        store.reportLiveUnavailable(detail: '真链路客户端初始化失败，当前显示模拟数据');
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    store.handleAppLifecycleState(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_settingsListenerAttached) {
      settings.removeListener(_onSettingsChanged);
      _settingsListenerAttached = false;
    }
    final ZeekrClient? live = _liveClient;
    _liveClient = null;
    if (live != null) unawaited(live.close());
    store.dispose();
    settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _AppStoreScope(
      store: store,
      child: _SettingsScope(settings: settings, child: widget.child),
    );
  }
}

class _AppStoreScope extends InheritedNotifier<AppStore> {
  const _AppStoreScope({required AppStore store, required super.child})
    : super(notifier: store);
}

class _SettingsScope extends InheritedNotifier<SettingsStore> {
  const _SettingsScope({required SettingsStore settings, required super.child})
    : super(notifier: settings);
}

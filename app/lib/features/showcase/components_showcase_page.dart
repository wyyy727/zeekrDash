// P3 component showcase — the Chrome five-state acceptance surface.
//
// Renders standalone under `MaterialApp(home: ComponentsShowcasePage())`:
// the page installs `V2Theme.light()` itself (no main.dart / theme edits), and
// composes the P3 widget catalogue over `V2ScreenContainer`.
//
// v3 plan P3 acceptance: 默认 / 加载 / 空 / 错 / 过期 + mock, Semantics labels,
// `MediaQuery.disableAnimations` fallback via `V2MotionPolicy` (used by
// V2CountUpText / V2NetworkProgressBar / V2Segmented / V2SkeletonCard), and
// `flutter analyze` clean. HTML truth: `.v2-stale`, `.v2-updated`,
// `.v2-pill-src`, `.tabbar`; Swift truth: V2StaleBanner.swift, V2Background.

import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/count_up.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/glass_tab_bar.dart';
import '../../widgets/network_progress_bar.dart';
import '../../widgets/pill.dart';
import '../../widgets/screen_container.dart';
import '../../widgets/segmented.dart';
import '../../widgets/skeleton.dart';
import '../../widgets/states.dart';
import '../../widgets/stale_banner.dart';
import '../../widgets/top_bar.dart';
import '../../widgets/v2_icon.dart';

/// The five states required by the P3 Chrome acceptance checklist.
enum _V2ShowcaseState { ready, loading, empty, error, stale }

/// Standalone V2 component gallery with a five-state switcher.
class ComponentsShowcasePage extends StatefulWidget {
  const ComponentsShowcasePage({super.key, this.updatedAt});

  /// Optional fixed clock for the 「更新于 HH:MM」 caption; `null` uses
  /// `DateTime.now()` so the page works with zero setup.
  final DateTime? updatedAt;

  @override
  State<ComponentsShowcasePage> createState() => _ComponentsShowcasePageState();
}

class _ComponentsShowcasePageState extends State<ComponentsShowcasePage> {
  _V2ShowcaseState _state = _V2ShowcaseState.ready;
  int _tabIndex = 0;
  int _segmentIndex = 0;

  void _select(_V2ShowcaseState value) {
    setState(() {
      _state = value;
    });
  }

  void _selectTab(int index) {
    setState(() {
      _tabIndex = index;
    });
  }

  void _selectSegment(int index) {
    setState(() {
      _segmentIndex = index;
    });
  }

  static String _labelOf(_V2ShowcaseState value) => switch (value) {
    _V2ShowcaseState.ready => '默认',
    _V2ShowcaseState.loading => '加载',
    _V2ShowcaseState.empty => '空',
    _V2ShowcaseState.error => '错',
    _V2ShowcaseState.stale => '过期',
  };

  static V2ViewState _viewStateOf(_V2ShowcaseState value) => switch (value) {
    _V2ShowcaseState.loading => V2ViewState.loading,
    _V2ShowcaseState.empty => V2ViewState.empty,
    _V2ShowcaseState.error => V2ViewState.error,
    // 过期 is a banner over cached content (V2StaleBanner.swift), not a
    // V2StateView branch: the ready content stays visible underneath.
    _V2ShowcaseState.stale || _V2ShowcaseState.ready => V2ViewState.ready,
  };

  @override
  Widget build(BuildContext context) {
    final bool loading = _state == _V2ShowcaseState.loading;
    final DateTime clock = widget.updatedAt ?? DateTime.now();
    final V2ViewState viewState = _viewStateOf(_state);

    // Apply the V2 theme here so `MaterialApp(home: ComponentsShowcasePage())`
    // needs no theme wiring; V2Theme.light() is Swift V2Theme's light palette.
    return Theme(
      data: V2Theme.light(),
      child: Scaffold(
        backgroundColor: V2Color.bgTop,
        body: V2ScreenContainer(
          showProgress: loading,
          topBar: V2TopBar(
            // mock 数据源 → 「模拟数据」 pill (index-v2.html v2SourcePill()).
            source: V2DataSource.mock,
            updatedAt: clock,
            trailing: const V2Chip(label: '10月'),
          ),
          bottomBar: V2TabBar(
            selectedIndex: _tabIndex,
            onSelected: _selectTab,
            destinations: V2Tabs.all,
          ),
          child: SingleChildScrollView(
            key: const ValueKey<String>('v2-showcase-scroll'),
            child: Semantics(
              container: true,
              label: '组件展示页',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _buildHeading(),
                  const SizedBox(height: V2Metrics.screenGap),
                  _buildSwitcher(),
                  const SizedBox(height: V2Metrics.screenGap),
                  if (_state == _V2ShowcaseState.stale) ...<Widget>[
                    V2StaleBanner(
                      text: '数据已过期，显示上次缓存',
                      onRetry: () => _select(_V2ShowcaseState.ready),
                    ),
                    const SizedBox(height: V2Metrics.screenGap),
                  ],
                  _buildStateSection(viewState),
                  const SizedBox(height: V2Metrics.screenGap),
                  _buildComponentsSection(),
                  const SizedBox(height: V2Metrics.screenGap),
                  _buildSkeletonSection(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeading() {
    return Semantics(
      header: true,
      label: 'V2 组件展示 · 五状态验收',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text('V2 组件展示 · 五状态验收', style: V2Type.title14.style()),
          const SizedBox(height: 4),
          Text(
            '数据源：模拟数据（mock） · 顶部栏 36px · 内容内边距 16px',
            style: V2Type.note11.style(color: V2Color.text3),
          ),
        ],
      ),
    );
  }

  /// 五状态切换器: 默认 / 加载 / 空 / 错 / 过期 (+ mock 数据源胶囊在顶部栏).
  Widget _buildSwitcher() {
    return Semantics(
      container: true,
      label: '五状态切换器',
      child: Wrap(
        spacing: V2Metrics.topBarGap,
        runSpacing: V2Metrics.topBarGap,
        children: <Widget>[
          for (final _V2ShowcaseState value in _V2ShowcaseState.values)
            V2Chip(
              label: _labelOf(value),
              selected: _state == value,
              onTap: () => _select(value),
            ),
        ],
      ),
    );
  }

  Widget _buildStateSection(V2ViewState viewState) {
    return Semantics(
      container: true,
      label: '状态视图',
      child: V2StateView(
        state: viewState,
        ready: _buildReadyCard(),
        emptyTitle: '能耗数据没有读到',
        emptyDescription: '下拉刷新可以再试一次',
        errorMessage: '数据没有读到',
        onRetry: () => _select(_V2ShowcaseState.ready),
      ),
    );
  }

  Widget _buildReadyCard() {
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text('总里程', style: V2Type.item12.style(color: V2Color.text2)),
          const SizedBox(height: 6),
          const V2CountUpText(
            value: 8642,
            suffix: ' km',
            groupThousands: true,
            spec: V2Type.num16,
          ),
          const SizedBox(height: V2Metrics.dashGap),
          const Wrap(
            spacing: V2Metrics.topBarGap,
            runSpacing: V2Metrics.topBarGap,
            children: <Widget>[
              V2Pill(
                label: '已锁',
                background: V2Color.tintGood,
                foreground: V2Color.good,
                iconAsset: V2Icons.ctrlLock,
              ),
              V2Pill(label: '模拟数据'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildComponentsSection() {
    final V2TabDestination tab = V2Tabs.all[_tabIndex];
    return Semantics(
      container: true,
      label: '基础组件',
      child: V2GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('基础组件', style: V2Type.title14.style()),
            const SizedBox(height: V2Metrics.dashGap),
            // V2SourcePill for all four V2DataSource values (live = empty).
            const Wrap(
              spacing: V2Metrics.topBarGap,
              runSpacing: V2Metrics.topBarGap,
              children: <Widget>[
                V2SourcePill(source: V2DataSource.mock),
                V2SourcePill(source: V2DataSource.live),
                V2SourcePill(source: V2DataSource.offline),
                V2SourcePill(source: V2DataSource.needsLogin),
              ],
            ),
            const SizedBox(height: V2Metrics.dashGap),
            V2Segmented(
              labels: const <String>['7天', '30天', '全年'],
              selectedIndex: _segmentIndex,
              onChanged: _selectSegment,
              // Two token widths (108 × 2) so three Chinese labels fit.
              width: V2Metrics.segWidth * 2,
            ),
            const SizedBox(height: V2Metrics.dashGap),
            // Determinate network bar (the container's own bar is indeterminate
            // and only visible in the 加载 state).
            Semantics(
              container: true,
              label: '网络进度条示例',
              child: const V2NetworkProgressBar(progress: 0.6),
            ),
            const SizedBox(height: V2Metrics.dashGap),
            const V2CountUpText(
              value: 82.5,
              decimals: 1,
              suffix: ' %',
              spec: V2Type.num16,
              color: V2Color.accent,
            ),
            const SizedBox(height: V2Metrics.dashGap),
            Semantics(
              container: true,
              label: '图标样例',
              child: Wrap(
                spacing: V2Metrics.dashGap,
                runSpacing: V2Metrics.dashGap,
                children: <Widget>[
                  for (final String asset in V2Icons.specimens)
                    V2Icon(
                      asset,
                      size: V2Metrics.tabIconSize,
                      color: V2Color.accent,
                      semanticsLabel: V2Icons.nameOf(asset),
                    ),
                  // V2Icons.byName resolves the semantic ic-* family.
                  V2Icon(
                    V2Icons.byName('ic-bolt'),
                    size: V2Metrics.tabIconSize,
                    color: V2Color.good,
                    semanticsLabel: 'ic-bolt',
                  ),
                ],
              ),
            ),
            const SizedBox(height: V2Metrics.dashGap),
            const Wrap(
              spacing: V2Metrics.topBarGap,
              runSpacing: V2Metrics.topBarGap,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                V2Pill(
                  label: '充电中',
                  background: V2Color.tintInfo,
                  foreground: V2Color.info,
                  iconAsset: V2Icons.ctrlChargeStart,
                ),
                V2Pill(
                  label: '未登录',
                  background: V2Color.tintMuted,
                  foreground: V2Color.text2,
                ),
                V2Chip(label: '未选中'),
                V2Chip(label: '已选中', selected: true),
              ],
            ),
            const SizedBox(height: V2Metrics.dashGap),
            Text(
              '底部栏 V2TabBar：${tab.label}（${V2Tabs.all.length} 项，'
              '${V2Metrics.tabBarHeight.toInt()}px）',
              style: V2Type.note11.style(color: V2Color.text3),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkeletonSection() {
    return Semantics(
      container: true,
      label: '骨架屏示例',
      child: const V2SkeletonCard(lines: 3),
    );
  }
}

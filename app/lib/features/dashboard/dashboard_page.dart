import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../shared/formatters.dart';
import '../../state/app_scope.dart';
import '../../state/app_store.dart';
import '../../theme/app_palette.dart';
import '../../theme/tokens.dart';
import '../../widgets/control_grid.dart' show V2ControlPhase;
import '../../widgets/glass_card.dart';
import '../../widgets/login_wall.dart';
import '../../widgets/pill.dart';
import '../../widgets/stale_banner.dart';
import '../../widgets/theme_picker_sheet.dart';
import '../../widgets/top_bar.dart';
import '../../widgets/v2_icon.dart';
import '../controls/controls_page.dart';

/// 新版车况首页 —— 按 Ardot「01 车况 · 影棚墨绿」重排：
/// 摄影 Hero（续航 / 电量 / 锁车 + 动画模型占位 + 主题入口）→ 位置地图卡 →
/// 快捷车控（4×2 共 8 个，含「更多 ›」进入完整车控）→ 座舱环境 / 车辆健康双卡。
class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.onGoSettings});

  final VoidCallback onGoSettings;

  @override
  Widget build(BuildContext context) {
    final AppStore store = AppScope.of(context);
    final Widget topBar = V2TopBar(
      source: store.badgeSource,
      updatedAt: store.lastRefresh,
    );
    if (store.needsLogin) {
      return Column(
        children: <Widget>[
          topBar,
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              children: <Widget>[V2LoginWall(onGoSettings: onGoSettings)],
            ),
          ),
        ],
      );
    }
    final Map<String, dynamic>? status = store.vehicleStatus;
    final bool hasStatus = status != null && status.isNotEmpty;
    final List<Widget> children = <Widget>[
      _StudioHero(
        store: store,
        status: hasStatus ? status : const <String, dynamic>{},
        onPickTheme: () => showAppThemePickerSheet(context),
      ),
    ];

    if (store.showStaleBanner && hasStatus) {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: V2StaleBanner(
            text: store.staleBannerText,
            detail: store.errorMessage,
            onRetry: () => store.refresh(reason: 'banner'),
          ),
        ),
      );
    }

    if (hasStatus) {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            children: <Widget>[
              _LocationMapCard(store: store),
              const SizedBox(height: V2Metrics.screenGap),
              _QuickControlsCard(
                status: status,
                onOpenMore: () => _openMoreControls(context),
              ),
              const SizedBox(height: V2Metrics.screenGap),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: _CabinCard(status: status)),
                  const SizedBox(width: V2Metrics.screenGap),
                  Expanded(
                    child: _VehicleHealthCard(
                      status: status,
                      showTyre: _cap(store, 'tyrePressure'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '数据来自非官方接口，仅供参考',
                  style: V2Type.foot11.style(color: V2Color.text3),
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: store.isLoading
              ? const _DashboardSkeleton()
              : _DashboardEmpty(store: store),
        ),
      );
    }

    // Hero 顶到屏幕顶部（与 Ardot 01 一致），来源徽标与更新时间叠在 Hero 上。
    return RefreshIndicator(
      color: V2Color.accent,
      onRefresh: () => store.refresh(reason: 'pull'),
      child: ListView(
        padding: EdgeInsets.zero,
        physics: const AlwaysScrollableScrollPhysics(),
        children: children,
      ),
    );
  }

  static bool _cap(AppStore store, String key) =>
      store.capabilities[key] != false;

  void _openMoreControls(BuildContext context) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (BuildContext pageContext) => Scaffold(
          backgroundColor: V2Color.bgBottom,
          appBar: AppBar(
            title: const Text('全部车控'),
            backgroundColor: V2Color.bgTop,
            foregroundColor: V2Color.text1,
            elevation: 0,
          ),
          body: SafeArea(
            top: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: ControlsPage(
                  onGoSettings: () {
                    Navigator.of(pageContext).pop();
                    onGoSettings();
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

bool _cap(AppStore store, String key) => store.capabilities[key] != false;

class _StudioHero extends StatelessWidget {
  const _StudioHero({
    required this.store,
    required this.status,
    required this.onPickTheme,
  });

  final AppStore store;
  final Map<String, dynamic> status;
  final VoidCallback onPickTheme;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = AppPalettes.byId(
      AppScope.settingsOf(context).themeId,
    );
    final double? range = v2Num(status['rangeKm']);
    final double? soc = v2Num(status['soc']);
    final bool? locked = status['isLocked'] is bool
        ? status['isLocked'] as bool
        : null;
    final String rangeText = range == null
        ? '--km'
        : '${v2Fixed(range, digits: 0)}km';
    final String socText = soc == null ? '--' : '${v2Fixed(soc, digits: 0)}%';
    final String lockText = locked == true
        ? '已锁车'
        : locked == false
        ? '未锁车'
        : '状态 --';
    final DateTime? updated = store.lastRefresh;
    final String updatedText = updated == null
        ? ''
        : '更新 ${updated.hour.toString().padLeft(2, '0')}:${updated.minute.toString().padLeft(2, '0')}';

    return SizedBox(
      height: 268,
      width: double.infinity,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: <Widget>[
          Positioned.fill(
            child: Image.asset(
              palette.heroAsset,
              key: ValueKey<String>('hero-bg-${palette.id}'),
              fit: BoxFit.cover,
            ),
          ),
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: <Color>[
                      Color(0xBF05140F),
                      Color(0x3305140F),
                      Color(0x0005140F),
                    ],
                    stops: <double>[0.0, 0.5, 1.0],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 32,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      V2Color.bgTop.withValues(alpha: 0),
                      V2Color.bgTop,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 16,
            top: 18,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                V2SourcePill(source: store.badgeSource),
                const SizedBox(width: 6),
                Text(
                  updatedText.isEmpty ? '--:--' : updatedText,
                  key: const ValueKey<String>('v2-updated-label'),
                  style: V2Type.legLabel.style(color: const Color(0xBFFFFFFF)),
                ),
              ],
            ),
          ),
          Positioned(
            left: 20,
            top: 56,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  rangeText,
                  maxLines: 1,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontFamilyFallback: kV2FontFallback,
                    fontSize: 44,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                    letterSpacing: -0.8,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'ZEEKR 001 · 我的车',
                  style: V2Type.body14m.style(color: const Color(0xEBFFFFFF)),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Container(
                      height: 20,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        lockText,
                        style: V2Type.legLabel.style(color: palette.accent),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '表显续航 · 电量 $socText',
                      style: V2Type.label11.style(
                        color: const Color(0xE6FFFFFF),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            right: 16,
            top: 66,
            width: 178,
            height: 86,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: const Color(0xC008211A),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0x2EFFFFFF), width: 1),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    const V2Icon(
                      'assets/icons/ic-car.svg',
                      size: 22,
                      color: Color(0xE6FFFFFF),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '动画模型占位',
                      maxLines: 1,
                      style: V2Type.label11.style(color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '充电 / 车身 4 态联动 · 待接入',
                        maxLines: 1,
                        style: V2Type.legLabel
                            .copyWith(size: 9, lineHeight: 12)
                            .style(color: const Color(0xB3FFFFFF)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 14,
            child: Semantics(
              button: true,
              label: '切换外观主题',
              child: GestureDetector(
                key: const ValueKey<String>('hero-theme-entry'),
                behavior: HitTestBehavior.opaque,
                onTap: onPickTheme,
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x26000000),
                        offset: Offset(0, 3),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: palette.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '主题 · ${palette.shortLabel}',
                        style: V2Type.label11.style(
                          color: const Color(0xFF16221D),
                        ),
                      ),
                      const SizedBox(width: 4),
                      V2Icon.named(
                        'ic-chevron',
                        size: 11,
                        color: V2Color.text3,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LocationMapCard extends StatelessWidget {
  const _LocationMapCard({required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? loc = store.vehicleLocation;
    final bool hasLocation =
        loc != null && loc['lat'] != null && loc['lng'] != null;
    final String? address = (store.locationAddress?.isNotEmpty ?? false)
        ? store.locationAddress
        : (store.locationTitle?.isNotEmpty ?? false)
        ? store.locationTitle
        : null;
    final String text;
    if (loc == null) {
      text = store.isLoading ? '正在获取位置…' : '车辆尚未上报位置';
    } else if (!hasLocation) {
      text = store.locationError ?? '车辆尚未上报位置';
    } else if (address != null) {
      text = address;
    } else {
      text = '已获取车辆位置 · 地址待解析';
    }

    return Container(
      height: 96,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFFE8EFEA),
        borderRadius: BorderRadius.circular(V2Metrics.cardRadius),
        border: Border.all(color: V2Color.cardStroke, width: 1),
      ),
      child: Stack(
        children: <Widget>[
          const Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _MapRoadPainter()),
            ),
          ),
          Align(
            alignment: const Alignment(0.1, -0.18),
            child: IgnorePointer(
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: V2Color.accent.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: V2Color.accent,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 296),
                child: Container(
                  height: 24,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x1A0F1F17),
                        offset: Offset(0, 2),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      V2Icon.named('ic-pin', size: 12, color: V2Color.accent),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: V2Type.legLabel.style(
                            color: const Color(0xFF16221D),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MapRoadPainter extends CustomPainter {
  const _MapRoadPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 358, size.height / 96);
    // 规整街区色块（参考 Ardot 23:89 地图路网，不用突兀斜线）。
    final Paint block = Paint()..color = const Color(0xFFD4E3D8);
    for (final RRect r in <RRect>[
      RRect.fromLTRBR(8, 4, 66, 16, const Radius.circular(3)),
      RRect.fromLTRBR(84, 4, 198, 16, const Radius.circular(3)),
      RRect.fromLTRBR(218, 4, 296, 16, const Radius.circular(3)),
      RRect.fromLTRBR(314, 4, 352, 16, const Radius.circular(3)),
      RRect.fromLTRBR(8, 32, 66, 58, const Radius.circular(4)),
      RRect.fromLTRBR(86, 32, 196, 58, const Radius.circular(4)),
      RRect.fromLTRBR(218, 32, 296, 58, const Radius.circular(4)),
      RRect.fromLTRBR(314, 32, 352, 58, const Radius.circular(4)),
      RRect.fromLTRBR(8, 74, 66, 92, const Radius.circular(3)),
      RRect.fromLTRBR(86, 74, 196, 92, const Radius.circular(3)),
      RRect.fromLTRBR(218, 74, 296, 92, const Radius.circular(3)),
      RRect.fromLTRBR(314, 74, 352, 92, const Radius.circular(3)),
    ]) {
      canvas.drawRRect(r, block);
    }
    // 道路白线（2 横 3 纵，干净网格）。
    final Paint road = Paint()
      ..color = Colors.white
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.butt;
    for (final (Offset, Offset) seg in const <(Offset, Offset)>[
      (Offset(-6, 24), Offset(364, 24)),
      (Offset(-6, 66), Offset(364, 66)),
      (Offset(76, -6), Offset(76, 102)),
      (Offset(207, -6), Offset(207, 102)),
      (Offset(305, -6), Offset(305, 102)),
    ]) {
      canvas.drawLine(seg.$1, seg.$2, road);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MapRoadPainter oldDelegate) => false;
}

class _QuickAction {
  const _QuickAction({
    required this.id,
    required this.label,
    required this.icon,
    this.solid = false,
    required this.onTap,
    this.on = false,
    this.disabled = false,
    this.cmd = '',
  });

  final String id;
  final String label;
  final String icon;
  final bool solid;
  final bool on;
  final bool disabled;
  final String cmd;
  final VoidCallback onTap;
}

class _QuickControlsCard extends StatefulWidget {
  const _QuickControlsCard({required this.status, required this.onOpenMore});

  final Map<String, dynamic> status;
  final VoidCallback onOpenMore;

  @override
  State<_QuickControlsCard> createState() => _QuickControlsCardState();
}

class _QuickControlsCardState extends State<_QuickControlsCard> {
  final Map<String, V2ControlPhase> _phases = <String, V2ControlPhase>{};
  final Map<String, Timer> _timers = <String, Timer>{};

  @override
  void dispose() {
    for (final Timer timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppStore store = AppScope.of(context);
    final AppPalette palette = AppPalettes.byId(
      AppScope.settingsOf(context).themeId,
    );
    final bool connected = store.dataMode == V2DataSource.live;
    final List<_QuickAction> actions = _buildActions(store);
    final List<List<_QuickAction>> rows = <List<_QuickAction>>[
      actions.sublist(0, 4),
      actions.sublist(4, 8),
    ];

    return V2GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      child: Column(
        children: <Widget>[
          SizedBox(
            height: 24,
            child: Row(
              children: <Widget>[
                Text('快捷车控', style: V2Type.body15.style(color: V2Color.text1)),
                const Spacer(),
                Container(
                  height: 22,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: V2Color.tintAccent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: palette.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        connected ? '已连接' : '演示数据',
                        style: V2Type.label11.style(color: palette.accent),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: '更多车控',
                  child: GestureDetector(
                    key: const ValueKey<String>('quick-controls-more'),
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onOpenMore,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          '更多',
                          style: V2Type.label11.style(color: V2Color.text2),
                        ),
                        const SizedBox(width: 2),
                        V2Icon.named(
                          'ic-chevron',
                          size: 11,
                          color: V2Color.text3,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          for (int r = 0; r < rows.length; r++) ...<Widget>[
            if (r > 0) const SizedBox(height: 24),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final _QuickAction action in rows[r])
                  Expanded(child: _buildButton(action, palette)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildButton(_QuickAction action, AppPalette palette) {
    final V2ControlPhase phase = _phases[action.id] ?? V2ControlPhase.idle;
    final bool blocked = action.disabled || phase == V2ControlPhase.pending;
    final Color circleBg = action.disabled
        ? V2Color.tintMuted
        : (action.solid ? palette.accent : palette.tint);
    final Color iconColor = phase == V2ControlPhase.fail
        ? V2Color.bad
        : action.disabled
        ? V2Color.text3
        : (action.solid ? Colors.white : palette.accent);

    Widget child;
    switch (phase) {
      case V2ControlPhase.pending:
        child = SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            valueColor: AlwaysStoppedAnimation<Color>(iconColor),
          ),
        );
      case V2ControlPhase.done:
        child = V2Icon.named('ic-check', size: 20, color: iconColor);
      case V2ControlPhase.idle:
      case V2ControlPhase.fail:
        child = V2Icon.named(action.icon, size: 20, color: iconColor);
    }

    return Semantics(
      button: true,
      enabled: !blocked,
      label: action.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: blocked ? null : action.onTap,
        child: Column(
          children: <Widget>[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: circleBg,
                shape: BoxShape.circle,
                border: Border.all(
                  color: phase == V2ControlPhase.fail ? V2Color.bad : circleBg,
                  width: phase == V2ControlPhase.fail ? 1.5 : 1,
                ),
              ),
              alignment: Alignment.center,
              child: child,
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 16,
              child: Center(
                child: Text(
                  action.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V2Type.legLabel.style(
                    color: action.disabled
                        ? V2Color.text3
                        : const Color(0xFF3C4B43),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<_QuickAction> _buildActions(AppStore store) {
    final Map<String, dynamic> status = widget.status;
    final bool locked = status['isLocked'] == true;
    final bool climateOn = status['climateOn'] == true;
    final bool charging = status['isCharging'] == true;
    final bool plugged = status['isPlugged'] == true;

    return <_QuickAction>[
      _QuickAction(
        id: 'doorLock',
        label: '车锁',
        icon: 'ctrl-lock',
        cmd: locked ? 'unlock' : 'lock',
        solid: true,
        onTap: () => _run(store, 'doorLock', locked ? 'unlock' : 'lock'),
      ),
      _QuickAction(
        id: 'climate',
        label: '空调',
        icon: 'ctrl-climate',
        on: climateOn,
        disabled: !_cap(store, 'climate'),
        cmd: climateOn ? 'climateOff' : 'climateOn',
        onTap: () =>
            _run(store, 'climate', climateOn ? 'climateOff' : 'climateOn'),
      ),
      _QuickAction(
        id: 'flashHonk',
        label: '闪灯鸣笛',
        icon: 'ctrl-flash',
        onTap: () => _runFlashHonk(store),
      ),
      _QuickAction(
        id: 'charge',
        label: charging ? '结束充电' : '开始充电',
        icon: 'ctrl-charge-start',
        cmd: charging ? 'chargeStop' : 'chargeStart',
        solid: true,
        disabled: !charging && !plugged,
        onTap: () =>
            _run(store, 'charge', charging ? 'chargeStop' : 'chargeStart'),
      ),
      _QuickAction(
        id: 'window',
        label: '关车窗',
        icon: 'ctrl-window-close',
        disabled: !_cap(store, 'window'),
        onTap: () => _run(store, 'window', 'closeWindows'),
      ),
      _QuickAction(
        id: 'defrost',
        label: '前除霜',
        icon: 'ctrl-defrost-front',
        disabled: !_cap(store, 'defrost'),
        onTap: () => _run(store, 'defrost', 'defrost'),
      ),
      _QuickAction(
        id: 'sentinel',
        label: '哨兵',
        icon: 'ctrl-sentry',
        disabled: !_cap(store, 'sentinel'),
        onTap: () => _run(store, 'sentinel', 'sentinel'),
      ),
      _QuickAction(
        id: 'carFinder',
        label: '寻车',
        icon: 'ctrl-find-car',
        onTap: () => _run(store, 'carFinder', 'carFinder'),
      ),
    ];
  }

  bool get _commandsAllowed => AppScope.settingsOf(context).commandsEnabled;

  Future<void> _run(AppStore store, String id, String cmd) async {
    if (!_commandsAllowed) {
      store.showToast('请先在设置中开启远程车控');
      return;
    }
    await _execute(store, id, () => store.sendCommand(cmd));
  }

  /// 「闪灯鸣笛」合成一键：先发闪灯，成功后再发鸣笛；任一失败即停并提示。
  Future<void> _runFlashHonk(AppStore store) async {
    if (!_commandsAllowed) {
      store.showToast('请先在设置中开启远程车控');
      return;
    }
    await _execute(store, 'flashHonk', () async {
      final Map<String, dynamic> first = await store.sendCommand('flash');
      if (first['success'] != true) return first;
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted) return <String, dynamic>{'success': false, 'message': ''};
      return store.sendCommand('honk');
    });
  }

  Future<void> _execute(
    AppStore store,
    String id,
    Future<Map<String, dynamic>> Function() action,
  ) async {
    _timers.remove(id)?.cancel();
    setState(() => _phases[id] = V2ControlPhase.pending);
    Map<String, dynamic> result;
    try {
      result = await action();
    } catch (_) {
      result = <String, dynamic>{'success': false, 'message': '操作失败，请稍后再试'};
    }
    if (!mounted) return;
    final bool ok = result['success'] == true;
    setState(
      () => _phases[id] = ok ? V2ControlPhase.done : V2ControlPhase.fail,
    );
    if (!ok) {
      final String message = (result['message'] ?? '操作没有成功').toString();
      if (message.isNotEmpty) store.showToast(message);
      return;
    }
    _timers[id] = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      if (_phases[id] == V2ControlPhase.done) {
        setState(() => _phases[id] = V2ControlPhase.idle);
      }
    });
  }
}

class _CabinCard extends StatelessWidget {
  const _CabinCard({required this.status});

  final Map<String, dynamic> status;

  @override
  Widget build(BuildContext context) {
    final double? interior = v2Num(status['interiorTemp']);
    final String tempText = interior == null
        ? '--'
        : (interior == interior.roundToDouble()
              ? interior.toStringAsFixed(0)
              : interior.toStringAsFixed(1));
    final bool comfort = interior != null && interior >= 16 && interior <= 26;
    final String comfortLabel = interior == null
        ? '--'
        : comfort
        ? '舒适'
        : (interior < 16 ? '偏冷' : '偏热');
    final double fillRatio = interior == null
        ? 0
        : ((interior - 16) / 10).clamp(0.06, 1.0);

    final TextStyle tickStyle = V2Type.legLabel
        .copyWith(size: 9, lineHeight: 12)
        .style(color: const Color(0xFF94A39B));

    return V2GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: SizedBox(
        height: 134,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '座舱环境',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: V2Type.body15.style(color: V2Color.text1),
                  ),
                ),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: V2Color.tintAccent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: V2Icon.named(
                    'ic-thermo',
                    size: 14,
                    color: V2Color.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomLeft,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Text(
                          tempText,
                          style: V2Type.hero26
                              .copyWith(
                                size: 36,
                                lineHeight: 40,
                                weight: FontWeight.w500,
                              )
                              .style(color: V2Color.accent, tabular: true),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 5, left: 2),
                          child: Text(
                            '°C',
                            style: V2Type.text13m.style(color: V2Color.accent),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (interior != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Container(
                      height: 20,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: comfort ? V2Color.tintAccent : V2Color.tintWarn,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        comfortLabel,
                        style: V2Type.legLabel.style(
                          color: comfort ? V2Color.accent : V2Color.warn,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '舱内温度',
              style: V2Type.legLabel.style(color: const Color(0xFF7B8B82)),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: 12,
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final double w = constraints.maxWidth;
                  final double dotLeft = (w * fillRatio - 6).clamp(0.0, w - 12);
                  return Stack(
                    alignment: Alignment.centerLeft,
                    children: <Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: SizedBox(
                          height: 6,
                          width: w,
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                flex: (fillRatio * 1000).round(),
                                child: ColoredBox(color: V2Color.accent),
                              ),
                              Expanded(
                                flex: ((1 - fillRatio) * 1000).round(),
                                child: ColoredBox(color: V2Color.tintAccent),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: dotLeft,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: V2Color.accent,
                              width: 2.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 1),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text('16°', style: tickStyle),
                Text('26°', style: tickStyle),
              ],
            ),
            const Spacer(),
            const Divider(height: 1, thickness: 1, color: Color(0xFFEEF2EF)),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Text(
                  '车内空气',
                  style: V2Type.legLabel.style(color: const Color(0xFF7B8B82)),
                ),
                const Spacer(),
                Text(
                  'PM2.5 --',
                  style: V2Type.legLabel.style(color: const Color(0xFF94A39B)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VehicleHealthCard extends StatelessWidget {
  const _VehicleHealthCard({required this.status, required this.showTyre});

  final Map<String, dynamic> status;
  final bool showTyre;

  @override
  Widget build(BuildContext context) {
    final double? fl = v2Num(status['tyreFrontLeft']);
    final double? fr = v2Num(status['tyreFrontRight']);
    final double? rl = v2Num(status['tyreRearLeft']);
    final double? rr = v2Num(status['tyreRearRight']);
    final List<double?> tyres = showTyre
        ? <double?>[fl, fr, rl, rr]
        : const <double?>[null, null, null, null];
    final bool anyValue = tyres.any((double? v) => v != null);
    final bool abnormal = tyres.any(
      (double? v) => v != null && (v < 240 || v > 320),
    );
    final String badgeText = !anyValue ? '胎压 --' : (abnormal ? '胎压注意' : '胎压正常');
    final Color badgeColor = abnormal ? V2Color.bad : V2Color.accent;
    final Color badgeBg = abnormal ? V2Color.tintBad : V2Color.tintAccent;

    final double? battery = v2Num(status['battery12vVoltage']);
    final double? odo = v2Num(status['odometerKm']);
    final String batteryText = battery == null
        ? '--'
        : v2Fixed(battery, digits: 1);
    final String footer =
        '12V ${batteryText}V · 里程 ${odo == null ? '--' : v2Fixed(odo, digits: 0, thousands: true)}km';

    Widget tyreCell(String label, double? v) => Expanded(
      child: Align(
        alignment: Alignment.centerLeft,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            v == null ? '$label --' : '$label ${v2Fixed(v, digits: 0)} kPa',
            maxLines: 1,
            style: V2Type.legLabel.style(color: V2Color.text1),
          ),
        ),
      ),
    );

    return V2GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: SizedBox(
        height: 134,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '车辆健康',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: V2Type.body15.style(color: V2Color.text1),
                  ),
                ),
                Container(
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    badgeText,
                    maxLines: 1,
                    style: V2Type.legLabel.style(color: badgeColor),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Row(
              children: <Widget>[
                tyreCell('左前', tyres[0]),
                tyreCell('右前', tyres[1]),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                tyreCell('左后', tyres[2]),
                tyreCell('右后', tyres[3]),
              ],
            ),
            const Spacer(),
            const Divider(height: 1, thickness: 1, color: Color(0xFFEEF2EF)),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                footer,
                maxLines: 1,
                style: V2Type.legLabel.style(color: const Color(0xFF7A8882)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardSkeleton extends StatelessWidget {
  const _DashboardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '正在加载车辆状态',
      child: V2GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text('车辆状态', style: V2Type.title14.style()),
                const Spacer(),
                Text('加载中', style: V2Type.label11.style(color: V2Color.text3)),
              ],
            ),
            const SizedBox(height: 14),
            for (final double w in <double>[0.7, 0.35, 0.55])
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: FractionallySizedBox(
                  widthFactor: w,
                  alignment: Alignment.centerLeft,
                  child: Container(
                    height: 14,
                    decoration: BoxDecoration(
                      color: V2Color.tintAccent,
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DashboardEmpty extends StatelessWidget {
  const _DashboardEmpty({required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final bool hasError = store.errorMessage != null;
    return V2GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
      child: Column(
        children: <Widget>[
          V2Icon('assets/icons/ic-car.svg', size: 28, color: V2Color.text3),
          const SizedBox(height: 10),
          Text(
            hasError ? '车辆数据没有读到' : '尚未获取到车辆数据',
            style: V2Type.body15.style(color: V2Color.text2),
          ),
          const SizedBox(height: 6),
          Text(
            hasError ? '后端可能正在重启，或登录状态已失效' : '请确认服务已启动，且地址配置正确',
            textAlign: TextAlign.center,
            style: V2Type.text12.style(color: V2Color.text3),
          ),
          const SizedBox(height: 14),
          Material(
            color: V2Color.accent,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => store.refresh(reason: 'empty-retry'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 9,
                ),
                child: Text(
                  '重试',
                  style: V2Type.button14.style(color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

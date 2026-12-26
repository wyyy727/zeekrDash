import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../shared/formatters.dart';
import '../../state/app_scope.dart';
import '../../state/app_store.dart';
import '../../state/settings_store.dart';
import '../../theme/tokens.dart';
import '../../widgets/control_grid.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/login_wall.dart';
import '../../widgets/pill.dart' show V2DataSource;
import '../../widgets/stale_banner.dart';

/// 车控页 —— 以 `ZeekrDash/Features/Controls/ControlsView.swift` 为准。
///
/// 按钮清单、门控键、语义固定 key（`doorLock` / `climate` / `charge`）与三态
/// 都照 Swift 搬运；成功态只挂在语义 key 上，1.6 秒后自动回 idle，失败态常驻。
class ControlsPage extends StatefulWidget {
  const ControlsPage({super.key, required this.onGoSettings});

  final VoidCallback onGoSettings;

  @override
  State<ControlsPage> createState() => _ControlsPageState();
}

class _ControlsPageState extends State<ControlsPage> {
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
    final SettingsStore settings = AppScope.settingsOf(context);
    if (store.needsLogin) {
      return V2LoginWall(onGoSettings: widget.onGoSettings);
    }
    final Map<String, dynamic>? status = store.vehicleStatus;
    if (status == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[
          if (store.isLoading)
            const _ControlsSkeleton()
          else
            _EmptyCard(store: store),
        ],
      );
    }

    final bool connected = store.dataMode == V2DataSource.live;
    final bool commandsEnabled = settings.commandsEnabled;
    final List<V2ControlItem> items = _items(store, status);
    final List<String> hints = <String>[
      if (!commandsEnabled) '在「设置」中开启控制指令开关后可用',
      if (commandsEnabled &&
          !store.usesMockClient &&
          !store.config.allowCommands)
        '服务端也没有开启车控，即便本开关打开，指令仍会被拒绝',
    ];

    return RefreshIndicator(
      onRefresh: () => store.refresh(reason: 'controls-pull'),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: connected ? V2Color.tintGood : V2Color.tintMuted,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xE6FFFFFF), width: 1),
                ),
                child: Text(
                  connected ? '已连接' : '未连接',
                  style: V2Type.badge13.style(
                    color: connected ? V2Color.good : V2Color.text2,
                  ),
                ),
              ),
              if (!commandsEnabled) ...<Widget>[
                const SizedBox(width: 10),
                Text('已禁用', style: V2Type.label11.style(color: V2Color.text3)),
              ],
            ],
          ),
          if (store.errorMessage != null && store.hasCachedData) ...<Widget>[
            const SizedBox(height: 12),
            V2StaleBanner(
              text: '这一轮没读到最新车况，下面是上次读到的数据',
              detail: store.errorMessage,
              onRetry: () => store.refresh(reason: 'controls-stale'),
            ),
          ],
          const SizedBox(height: 12),
          V2ControlGrid(
            items: items,
            enabled: commandsEnabled,
            onTap: (V2ControlItem item) => unawaited(_send(store, item)),
          ),
          const SizedBox(height: 12),
          const V2UnsupportedRow(),
          for (final String hint in hints)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                hint,
                style: V2Type.label11.style(
                  color: hint.startsWith('服务端') ? V2Color.warn : V2Color.text3,
                ),
              ),
            ),
          const SizedBox(height: 8),
          if (store.lastRefresh != null)
            Text(
              '更新于 ${v2Time(store.lastRefresh!)}',
              style: V2Type.foot11.style(color: V2Color.text3),
            ),
          const SizedBox(height: 2),
          Text(
            '数据来自非官方接口，仅供参考',
            style: V2Type.foot11.style(color: V2Color.text3),
          ),
        ],
      ),
    );
  }

  bool _cap(AppStore store, String key) => store.capabilities[key] != false;

  V2ControlItem _item(
    String id,
    String cmd,
    String label,
    String icon,
    Color color,
    V2ControlKind kind, {
    bool on = false,
    bool wide = false,
    bool disabled = false,
  }) => V2ControlItem(
    id: id,
    cmd: cmd,
    label: label,
    icon: icon,
    color: color,
    kind: kind,
    on: on,
    phase: _phases[id] ?? V2ControlPhase.idle,
    wide: wide,
    disabled: disabled,
  );

  List<V2ControlItem> _items(AppStore store, Map<String, dynamic> status) {
    final bool locked = status['isLocked'] == true;
    final bool climateOn = status['climateOn'] == true;
    final bool charging = status['isCharging'] == true;
    final bool plugged = status['isPlugged'] == true;
    final bool capClimate = _cap(store, 'climate');
    final bool capDefrost = _cap(store, 'defrost');
    final bool capWheelHeat = _cap(store, 'wheelHeat');
    final bool capSeatHeat = _cap(store, 'seatHeat');
    final bool capSeatVent = _cap(store, 'seatVent');
    final bool capWindow = _cap(store, 'window');
    final bool capSentinel = _cap(store, 'sentinel');
    final bool capTravelPlan = _cap(store, 'travelPlan');

    final Color purple = V2Color.accent;
    const Color blue = Color(0xFF0E96CE);
    const Color amber = Color(0xFFC4862A);
    const Color rose = Color(0xFFE0607C);
    const Color green = Color(0xFF12A06B);

    return <V2ControlItem>[
      _item(
        'doorLock',
        locked ? 'unlock' : 'lock',
        '车锁',
        'ctrl-lock',
        purple,
        V2ControlKind.toggle,
        on: locked,
      ),
      if (capClimate)
        _item(
          'climate',
          climateOn ? 'climateOff' : 'climateOn',
          '空调',
          'ctrl-climate',
          blue,
          V2ControlKind.toggle,
          on: climateOn,
        ),
      if (capDefrost)
        _item(
          'defrost',
          'defrost',
          '前除霜',
          'ctrl-defrost-front',
          amber,
          V2ControlKind.toggle,
        ),
      if (capWheelHeat)
        _item(
          'wheelHeat',
          'wheelHeat',
          '方向盘加热',
          'ctrl-steering-heat',
          rose,
          V2ControlKind.toggle,
        ),
      if (capSeatHeat)
        _item(
          'seatHeat',
          'seatHeat',
          '座椅加热',
          'ctrl-seat-heat',
          rose,
          V2ControlKind.toggle,
        ),
      if (capSeatVent)
        _item(
          'seatVent',
          'ventSeat',
          '座椅通风',
          'ctrl-seat-vent',
          blue,
          V2ControlKind.toggle,
        ),
      _item('flash', 'flash', '闪灯', 'ctrl-flash', amber, V2ControlKind.action),
      _item('honk', 'honk', '鸣笛', 'ctrl-horn', amber, V2ControlKind.action),
      if (capWindow)
        _item(
          'window',
          'closeWindows',
          '关车窗',
          'ctrl-window-close',
          blue,
          V2ControlKind.action,
        ),
      _item(
        'charge',
        charging ? 'chargeStop' : 'chargeStart',
        charging ? '结束充电' : '开始充电',
        'ctrl-charge-start',
        green,
        V2ControlKind.action,
        disabled: !charging && !plugged,
      ),
      if (capSentinel)
        _item(
          'sentinel',
          'sentinel',
          '哨兵',
          'ctrl-sentry',
          amber,
          V2ControlKind.toggle,
        ),
      if (capTravelPlan)
        _item(
          'travelPlan',
          'tripPlan',
          '出行规划',
          'ctrl-trip-plan',
          green,
          V2ControlKind.scene,
        ),
      _item(
        'carFinder',
        'carFinder',
        '寻车',
        'ctrl-find-car',
        amber,
        V2ControlKind.scene,
        wide: true,
      ),
      _item(
        'refresh',
        'refresh',
        '立即刷新',
        'ctrl-refresh',
        purple,
        V2ControlKind.scene,
      ),
    ];
  }

  Future<void> _send(AppStore store, V2ControlItem item) async {
    if (item.kind == V2ControlKind.scene && item.cmd == 'refresh') {
      await store.refresh(reason: 'controls-refresh');
      return;
    }
    _timers.remove(item.id)?.cancel();
    setState(() => _phases[item.id] = V2ControlPhase.pending);
    Map<String, dynamic> result;
    try {
      result = (item.cmd == 'climateOn' || item.cmd == 'climateOff')
          ? await store.toggleClimate()
          : await store.sendCommand(item.cmd);
    } catch (_) {
      result = <String, dynamic>{'success': false, 'message': '操作失败，请稍后再试'};
    }
    if (!mounted) return;
    final bool ok = result['success'] == true;
    setState(
      () => _phases[item.id] = ok ? V2ControlPhase.done : V2ControlPhase.fail,
    );
    if (!ok) {
      final String message = (result['message'] ?? '操作没有成功').toString();
      store.showToast(message);
      return;
    }
    _timers[item.id] = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      if (_phases[item.id] == V2ControlPhase.done) {
        setState(() => _phases[item.id] = V2ControlPhase.idle);
      }
    });
  }
}

class _ControlsSkeleton extends StatelessWidget {
  const _ControlsSkeleton();

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      child: Semantics(
        label: '正在获取车辆状态',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (final double factor in <double>[0.6, 0.4])
              FractionallySizedBox(
                widthFactor: factor,
                alignment: Alignment.centerLeft,
                child: Container(
                  height: 14,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0x8CFFFFFF),
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 22),
      child: Column(
        children: <Widget>[
          Text('车辆数据没有读到', style: V2Type.emptyTitle.style()),
          const SizedBox(height: 6),
          Text(
            store.errorMessage == null
                ? '请确认服务已启动、地址配置正确'
                : '后端可能正在重启，或登录状态已失效',
            textAlign: TextAlign.center,
            style: V2Type.emptyDesc.style(color: V2Color.text3),
          ),
          const SizedBox(height: 16),
          Material(
            color: V2Color.tintAccent,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => store.refresh(reason: 'controls-empty-retry'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Text(
                  '重试',
                  style: V2Type.button14.style(color: V2Color.accent),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

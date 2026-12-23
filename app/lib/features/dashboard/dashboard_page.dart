import 'package:material_ui/material_ui.dart';

import '../../shared/formatters.dart';
import '../../state/app_scope.dart';
import '../../state/app_store.dart';
import '../../theme/tokens.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/login_wall.dart';
import '../../widgets/pill.dart';
import '../../widgets/soc_ring.dart';
import '../../widgets/stale_banner.dart';
import '../../widgets/top_bar.dart';
import '../../widgets/v2_icon.dart';

/// P5 车况首页 —— 以 `ZeekrDash/Features/Dashboard/DashboardView.swift` 为准。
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
    final List<Widget> children = <Widget>[
      if (store.showStaleBanner && status != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: V2StaleBanner(
            text: store.staleBannerText,
            detail: store.errorMessage,
            onRetry: () => store.refresh(reason: 'banner'),
          ),
        ),
    ];
    if (status != null && status.isNotEmpty) {
      children.addAll(<Widget>[
        _SocCard(store: store, status: status),
        if (store.isCharging) ...<Widget>[
          const SizedBox(height: V2Metrics.dashGap),
          _ChargingCard(status: status),
        ],
        const SizedBox(height: V2Metrics.dashGap),
        _MetricsCard(store: store, status: status),
        if (_cap(store, 'tyrePressure')) ...<Widget>[
          const SizedBox(height: V2Metrics.dashGap),
          _TyreCard(status: status),
        ],
        const SizedBox(height: V2Metrics.dashGap),
        _StatusCard(store: store, status: status),
        const SizedBox(height: V2Metrics.dashGap),
        _LocationCard(store: store),
        const SizedBox(height: 8),
        Text(
          '数据来自非官方接口，仅供参考',
          style: V2Type.foot11.style(color: V2Color.text3),
        ),
      ]);
    } else if (store.isLoading) {
      children.add(const _DashboardSkeleton());
    } else {
      children.add(_DashboardEmpty(store: store));
    }
    return Column(
      children: <Widget>[
        topBar,
        Expanded(
          child: RefreshIndicator(
            color: V2Color.accent,
            onRefresh: () => store.refresh(reason: 'pull'),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              physics: const AlwaysScrollableScrollPhysics(),
              children: children,
            ),
          ),
        ),
      ],
    );
  }

  static bool _cap(AppStore store, String key) =>
      store.capabilities[key] != false;
}

/// 仅 `caps[key] == false` 才隐藏；能力集缺失时按「显示」处理（与 Swift 一致）。
bool _cap(AppStore store, String key) => store.capabilities[key] != false;

class _SocCard extends StatelessWidget {
  const _SocCard({required this.store, required this.status});

  final AppStore store;
  final Map<String, dynamic> status;

  @override
  Widget build(BuildContext context) {
    final double? soc = v2Num(status['soc']);
    final String plate = (status['plateNo'] ?? '').toString();
    final double? range = v2Num(status['rangeKm']);
    final double? odo = v2Num(status['odometerKm']);
    return V2GlassCard(
      child: Row(
        children: <Widget>[
          V2SocRing(
            value: soc,
            size: 100,
            strokeWidth: 8,
            isCharging: store.isCharging,
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (plate.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: V2Color.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      plate,
                      style: V2Type.text12.style(color: V2Color.accent),
                    ),
                  ),
                if (plate.isNotEmpty) const SizedBox(height: 8),
                _KeyValueLine(
                  label: '续航',
                  value: v2Fixed(range, digits: 0),
                  unit: 'km',
                ),
                const SizedBox(height: 4),
                _KeyValueLine(
                  label: '总里程',
                  value: v2Fixed(odo, digits: 0, thousands: true),
                  unit: 'km',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyValueLine extends StatelessWidget {
  const _KeyValueLine({
    required this.label,
    required this.value,
    this.unit = '',
  });

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 4,
      runSpacing: 2,
      children: <Widget>[
        Text(label, style: V2Type.body14.style(color: V2Color.text2)),
        Text(
          value,
          style: V2Type.num16.style(tabular: true),
        ),
        if (unit.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 1),
            child: Text(
              unit,
              style: V2Type.label11.style(color: V2Color.text2),
            ),
          ),
      ],
    );
  }
}

class _ChargingCard extends StatelessWidget {
  const _ChargingCard({required this.status});

  final Map<String, dynamic> status;

  @override
  Widget build(BuildContext context) {
    final double? power = v2Num(status['chargePowerKw']);
    final double? voltage = v2Num(status['chargeVoltage']);
    final double? current = v2Num(status['chargeCurrent']);
    final double? minutes = v2Num(status['minutesToFull']);
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('充电中', style: V2Type.title14.style(color: V2Color.info)),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: _MetricBlock(
                  label: '充电功率',
                  value: v2Fixed(power, digits: 1),
                  unit: 'kW',
                ),
              ),
              Expanded(
                child: _MetricBlock(
                  label: '电压',
                  value: v2Fixed(voltage, digits: 0),
                  unit: 'V',
                ),
              ),
              Expanded(
                child: _MetricBlock(
                  label: '电流',
                  value: v2Fixed(current, digits: 0),
                  unit: 'A',
                ),
              ),
            ],
          ),
          if (minutes != null && minutes > 0) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              '预计 ${v2DurationText(minutes)}充满',
              style: V2Type.text12.style(color: V2Color.text2),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricBlock extends StatelessWidget {
  const _MetricBlock({
    required this.label,
    required this.value,
    required this.unit,
  });

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: V2Type.label11.style(color: V2Color.text3)),
        const SizedBox(height: 3),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 4,
          children: <Widget>[
            Text(value, style: V2Type.num16.style(tabular: true)),
            Text(unit, style: V2Type.label11.style(color: V2Color.text2)),
          ],
        ),
      ],
    );
  }
}

class _MetricsCard extends StatelessWidget {
  const _MetricsCard({required this.store, required this.status});

  final AppStore store;
  final Map<String, dynamic> status;

  @override
  Widget build(BuildContext context) {
    final double? interior = v2Num(status['interiorTemp']);
    final Map<String, dynamic>? weather = store.weather;
    final double? outside = weather != null && weather['available'] == true
        ? v2Num(weather['temperature'])
        : null;
    final double? avg = v2Num(status['avgConsumption']);
    final double? battery = v2Num(status['battery12vVoltage']);
    return V2GlassCard(
      child: Column(
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: _MetricBlock(
                  label: '车内温度',
                  value: v2Fixed(interior, digits: 1),
                  unit: '°C',
                ),
              ),
              Expanded(
                child: _MetricBlock(
                  label: '当前气温',
                  value: v2Fixed(outside, digits: 1),
                  unit: '°C',
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: _MetricBlock(
                  label: '平均能耗',
                  value: v2Fixed(avg, digits: 1),
                  unit: 'kWh/100km',
                ),
              ),
              Expanded(
                child: _MetricBlock(
                  label: '12V 电瓶',
                  value: v2Fixed(battery, digits: 1),
                  unit: 'V',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TyreCard extends StatelessWidget {
  const _TyreCard({required this.status});

  final Map<String, dynamic> status;

  @override
  Widget build(BuildContext context) {
    final bool showTemp = _capTemp(status);
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              Text('胎压', style: V2Type.title14.style()),
              const SizedBox(width: 6),
              Text('kPa', style: V2Type.label11.style(color: V2Color.text3)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: _tyre('左前', status['tyreFrontLeft'], status['tyreTempFrontLeft'], showTemp)),
              Expanded(child: _tyre('右前', status['tyreFrontRight'], status['tyreTempFrontRight'], showTemp)),
              Expanded(child: _tyre('左后', status['tyreRearLeft'], status['tyreTempRearLeft'], showTemp)),
              Expanded(child: _tyre('右后', status['tyreRearRight'], status['tyreTempRearRight'], showTemp)),
            ],
          ),
        ],
      ),
    );
  }

  static bool _capTemp(Map<String, dynamic> status) =>
      status['tyreTempFrontLeft'] != null ||
      status['tyreTempFrontRight'] != null ||
      status['tyreTempRearLeft'] != null ||
      status['tyreTempRearRight'] != null;

  Widget _tyre(String label, Object? raw, Object? rawTemp, bool showTemp) {
    final double? value = v2Num(raw);
    final double? temp = v2Num(rawTemp);
    final bool abnormal = value != null && (value < 240 || value > 320);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: V2Type.label11.style(color: V2Color.text3)),
        const SizedBox(height: 4),
        Text(
          v2Fixed(value, digits: 0),
          style: V2Type.num16.style(color: abnormal ? V2Color.bad : V2Color.text1),
        ),
        if (showTemp) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            temp == null ? '--°' : '${v2Fixed(temp, digits: 0)}°',
            style: V2Type.label11.style(color: V2Color.text3),
          ),
        ],
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.store, required this.status});

  final AppStore store;
  final Map<String, dynamic> status;

  static bool? _anyOpen(Object? raw) {
    if (raw is! Map) return null;
    var any = false;
    for (final Object? value in raw.values) {
      if (value == true) any = true;
    }
    return any;
  }

  @override
  Widget build(BuildContext context) {
    final bool? locked = status['isLocked'] is bool ? status['isLocked'] as bool : null;
    final bool? doorsOpen = _anyOpen(status['doors']);
    final bool? windowsOpen = _anyOpen(status['windows']);
    final bool? climateOn = status['climateOn'] is bool ? status['climateOn'] as bool : null;
    final bool? trunkOpen = status['trunkOpen'] is bool ? status['trunkOpen'] as bool : null;
    final bool? frunkOpen = status['frunkOpen'] is bool ? status['frunkOpen'] as bool : null;
    final List<(String, String, Color, bool)> left = <(String, String, Color, bool)>[
      ('锁车', locked == true ? '已锁' : locked == false ? '未锁' : '—', locked == false ? V2Color.bad : V2Color.good, _cap(store, 'doorLock')),
      ('车门', doorsOpen == true ? '有门未关' : doorsOpen == false ? '全部关闭' : '—', doorsOpen == true ? V2Color.bad : V2Color.good, _cap(store, 'doorLock')),
      ('空调', climateOn == true ? '开启' : climateOn == false ? '关闭' : '—', climateOn == true ? V2Color.info : V2Color.text2, _cap(store, 'climate')),
      ('车窗', windowsOpen == true ? '有窗未关' : windowsOpen == false ? '全部关闭' : '—', windowsOpen == true ? V2Color.bad : V2Color.good, _cap(store, 'window')),
      ('后备箱', trunkOpen == true ? '开启' : trunkOpen == false ? '已关' : '—', trunkOpen == true ? V2Color.bad : V2Color.good, _cap(store, 'trunk')),
      ('前备箱', frunkOpen == true ? '开启' : frunkOpen == false ? '已关' : '—', frunkOpen == true ? V2Color.bad : V2Color.good, _cap(store, 'frunk')),
    ];
    final visibleLeft = left.where((e) => e.$4).toList();
    if (visibleLeft.isEmpty) return const SizedBox.shrink();
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('车身状态', style: V2Type.title14.style()),
          const SizedBox(height: 10),
          for (var row = 0; row < visibleLeft.length; row += 3)
            Padding(
              padding: EdgeInsets.only(top: row == 0 ? 0 : 10),
              child: Row(
                children: <Widget>[
                  for (var i = row; i < row + 3; i++)
                    Expanded(
                      child: i < visibleLeft.length
                          ? _StatusCell(item: visibleLeft[i])
                          : const SizedBox.shrink(),
                    ),
                  if (visibleLeft.length - row < 3)
                    for (var i = visibleLeft.length - row; i < 3; i++)
                      const Expanded(child: SizedBox.shrink()),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusCell extends StatelessWidget {
  const _StatusCell({required this.item});

  final (String, String, Color, bool) item;

  @override
  Widget build(BuildContext context) {
    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: V2Type.item12.style(color: V2Color.text2),
        children: <InlineSpan>[
          TextSpan(text: '${item.$1} · '),
          TextSpan(
            text: item.$2,
            style: V2Type.item12.style(color: item.$3),
          ),
        ],
      ),
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? loc = store.vehicleLocation;
    final bool hasLocation = loc != null && loc['lat'] != null && loc['lng'] != null;
    final String reported = loc == null
        ? ''
        : v2ReportedText(loc['reportedAt']);
    final String? address = (store.locationAddress?.isNotEmpty ?? false)
        ? store.locationAddress
        : (store.locationTitle?.isNotEmpty ?? false)
        ? store.locationTitle
        : null;
    final String? recommend = (store.locationRecommend?.isNotEmpty ?? false)
        ? store.locationRecommend
        : null;
    final bool mapConfigured = store.dataMode != V2DataSource.mock || store.locationAddress != null;
    final String body;
    final String hint;
    if (loc == null) {
      body = store.needsLogin || store.isLoading ? '正在获取位置…' : '车辆尚未上报位置';
      hint = '';
    } else if (!hasLocation) {
      body = store.locationError ?? '车辆尚未上报位置';
      hint = '';
    } else if (address != null) {
      body = address;
      hint = '位置取自车辆最后一次上报，车辆移动后可能不会立即更新。';
    } else {
      body = mapConfigured
          ? '地址暂时取不到（可能是第三方额度用完或网络问题）'
          : '尚未配置腾讯地图 key，当前仅显示坐标';
      hint = mapConfigured
          ? '地图服务已配置，稍后会自动重试。'
          : '在构建配置中填入 TENCENT_MAP_KEY 后重新构建，即可显示地址。';
    }
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: Text('车辆位置', style: V2Type.title14.style())),
              if (reported.isNotEmpty)
                Text('最后上报 $reported', style: V2Type.label11.style(color: V2Color.text3)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: V2Type.text13.style(
              color: hasLocation && address != null ? V2Color.text1 : V2Color.text2,
            ),
          ),
          if (hasLocation && address == null) ...<Widget>[
            const SizedBox(height: 6),
            SelectableText(
              '${v2Fixed(v2Num(loc['lat']), digits: 5)}, ${v2Fixed(v2Num(loc['lng']), digits: 5)}',
              style: V2Type.text12.style(color: V2Color.text3, tabular: true),
            ),
          ],
          if (recommend != null && recommend != address) ...<Widget>[
            const SizedBox(height: 4),
            Text(recommend, style: V2Type.label11.style(color: V2Color.text3)),
          ],
          if (hint.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(hint, style: V2Type.foot11.style(color: V2Color.text3)),
          ],
        ],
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
                      color: const Color(0x8CFFFFFF),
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
          const V2Icon('assets/icons/ic-car.svg', size: 28, color: V2Color.text3),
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
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                child: Text('重试', style: V2Type.button14.style(color: Colors.white)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

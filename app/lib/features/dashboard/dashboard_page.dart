import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../shared/formatters.dart';
import '../../state/app_scope.dart';
import '../../state/app_store.dart';
import '../../theme/app_palette.dart';
import '../../theme/tokens.dart';
import '../../widgets/control_grid.dart' show V2ControlPhase;
import '../../widgets/count_up.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/login_wall.dart';
import '../../widgets/pill.dart';
import '../../widgets/section_header.dart';
import '../../widgets/stale_banner.dart';
import '../../widgets/top_bar.dart';
import '../../widgets/v2_icon.dart';
import '../controls/controls_page.dart';
import 'car_model_backdrop.dart';
import 'car_model_hero_view.dart';

/// 新版车况首页 —— 按 Ardot「01 车况 · 影棚墨绿」重排：
/// 3D 车模 Hero（续航 / 电量 / 锁车 + 001 车模）→ 位置地图卡 →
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
              // 充电中优先展示实时功率/电压/电流（Hero 正下方，免下滑即可见）。
              if (ChargingStatusCard.shouldShow(status)) ...<Widget>[
                ChargingStatusCard(status: status),
                const SizedBox(height: V2Metrics.screenGap),
              ],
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
  const _StudioHero({required this.store, required this.status});

  final AppStore store;
  final Map<String, dynamic> status;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = AppPalettes.byId(
      AppScope.settingsOf(context).themeId,
    );
    final bool isDemo = store.usesMockClient;
    final double? range = v2Num(status['rangeKm']);
    final double? soc = v2Num(status['soc']);
    final bool? locked = status['isLocked'] is bool
        ? status['isLocked'] as bool
        : null;
    final String lockText = locked == true
        ? '已锁车'
        : locked == false
        ? '未锁车'
        : '状态 --';
    final DateTime? updated = store.lastRefresh;
    final String updatedText = updated == null
        ? ''
        : '更新 ${updated.hour.toString().padLeft(2, '0')}:${updated.minute.toString().padLeft(2, '0')}';

    const Color frostInk = Color(0xA81A2823);
    return SizedBox(
      height: 284,
      width: double.infinity,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: <Widget>[
          Positioned.fill(
            key: ValueKey<String>('hero-bg-${palette.id}'),
            child: IgnorePointer(
              child: CarModelBackdrop(
                accent: palette.accent,
                season: carSeasonForThemeId(palette.id),
              ),
            ),
          ),
          Positioned.fill(
            child: CarModelHeroView(
              status: status,
              paintCode: store.vehiclePaintCode,
              hubCode: store.vehicleHubCode,
              showDemoToggle: isDemo,
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 60,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      V2Color.bgTop.withValues(alpha: 0),
                      V2Color.bgTop.withValues(alpha: 0.65),
                      V2Color.bgTop,
                    ],
                    stops: const <double>[0, 0.58, 1],
                  ),
                ),
              ),
            ),
          ),
          if (isDemo)
            Positioned(
              left: 16,
              bottom: 12,
              child: Container(
                key: const ValueKey<String>('hero-paint-pill'),
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                decoration: BoxDecoration(
                  color: frostInk,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: const Color(0x38FFFFFF),
                    width: 0.8,
                  ),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x22000000),
                      offset: Offset(0, 2),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(store.vehiclePaint.swatchArgb),
                        border: Border.all(
                          color: const Color(0xD9FFFFFF),
                          width: 1.6,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      store.vehiclePaint.displayName,
                      style: V2Type.label11
                          .copyWith(size: 11, weight: FontWeight.w600)
                          .style(color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          Positioned(
            right: 16,
            top: 16,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                V2SourcePill(source: store.badgeSource),
                const SizedBox(width: 6),
                Container(
                  key: const ValueKey<String>('v2-updated-label'),
                  height: 22,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: frostInk,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: const Color(0x2EFFFFFF),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    updatedText.isEmpty ? '--:--' : updatedText,
                    style: V2Type.legLabel
                        .copyWith(size: 10, weight: FontWeight.w500)
                        .style(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 20,
            top: 50,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                V2CountUpText(
                  value: range,
                  suffix: 'km',
                  placeholder: '--km',
                  maxLines: 1,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontFamilyFallback: kV2FontFallback,
                    fontSize: 46,
                    fontWeight: FontWeight.w800,
                    height: 1.08,
                    letterSpacing: -1.0,
                    color: Colors.white,
                    shadows: <Shadow>[
                      Shadow(
                        color: Color(0x5C081410),
                        blurRadius: 20,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Container(
                      height: 22,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xF7FFFFFF),
                        borderRadius: BorderRadius.circular(11),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x1F000000),
                            offset: Offset(0, 2),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          V2Icon.named(
                            locked == false ? 'ic-unlock' : 'ic-lock',
                            size: 11,
                            color: palette.accent,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            lockText,
                            style: V2Type.label11
                                .copyWith(size: 10.5, weight: FontWeight.w700)
                                .style(color: palette.accent),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 7),
                    Container(
                      height: 22,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: frostInk,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: const Color(0x2EFFFFFF),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            '电量 ',
                            style: V2Type.label11
                                .copyWith(size: 10.5)
                                .style(color: const Color(0xE6FFFFFF)),
                          ),
                          V2CountUpText(
                            value: soc,
                            suffix: '%',
                            style: V2Type.label11
                                .copyWith(size: 10.5, weight: FontWeight.w700)
                                .style(color: Colors.white),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 26,
                            height: 4,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: Stack(
                                fit: StackFit.expand,
                                children: <Widget>[
                                  ColoredBox(color: const Color(0x38FFFFFF)),
                                  FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: ((soc ?? 0) / 100).clamp(
                                      0.0,
                                      1.0,
                                    ),
                                    child: const ColoredBox(
                                      color: Color(0xFF9CE8C8),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 充电中实时充电状态卡：功率（kW）、电压（V）、电流（A）与预计充满剩余时间。
///
/// 字段来自 `normalizeStatus` / MockZeekrClient 的 `chargePowerKw` /
/// `chargeVoltage` / `chargeCurrent` / `minutesToFull` / `chargeLimit`；
/// 任一项缺失时显示 `--`，不编造数值。
class ChargingStatusCard extends StatelessWidget {
  const ChargingStatusCard({super.key, required this.status});

  final Map<String, dynamic> status;

  /// 充电中（`isCharging` 为 true 或实测充电功率 > 0）时展示此卡。
  static bool shouldShow(Map<String, dynamic> status) {
    if (status['isCharging'] == true) return true;
    final power = v2Num(status['chargePowerKw']);
    return power != null && power > 0;
  }

  static Widget _metricBox({
    required String label,
    required String value,
    required String unit,
    required bool highlight,
  }) {
    final Color valueColor = highlight ? V2Color.accent : V2Color.text1;
    final TextStyle valueStyle = V2Type.title28
        .copyWith(size: 23, weight: FontWeight.w800, tracking: -0.4)
        .style(color: valueColor);
    final TextStyle unitStyle = V2Type.label11
        .copyWith(size: 11.5, weight: FontWeight.w600)
        .style(color: valueColor.withValues(alpha: 0.85));
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: highlight
              ? V2Color.tintAccent
              : V2Color.cardFillBottom.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: highlight
                ? V2Color.accent.withValues(alpha: 0.18)
                : V2Color.cardStroke,
            width: 0.9,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: V2Type.label11.style(
                color: highlight ? V2Color.accent : V2Color.text2,
              ),
            ),
            const SizedBox(height: 5),
            Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  TextSpan(text: value, style: valueStyle),
                  TextSpan(text: ' $unit', style: unitStyle),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.visible,
              style: valueStyle.copyWith(decoration: TextDecoration.none),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double? power = v2Num(status['chargePowerKw']);
    final double? voltage = v2Num(status['chargeVoltage']);
    final double? current = v2Num(status['chargeCurrent']);
    final num? minutes = v2Num(status['minutesToFull']);
    final num? limit = v2Num(status['chargeLimit']);
    final bool hasLimit = limit != null && limit > 0 && limit <= 100;

    final List<String> footNotes = <String>[
      if (minutes != null && minutes > 0) '预计充满还需 ${v2DurationText(minutes)}',
      if (hasLimit) '充至 ${v2Fixed(limit, digits: 0)}% 停止',
    ];

    return V2GlassCard(
      key: const ValueKey<String>('charging-status-card'),
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          V2SectionHeader(
            title: '实时充电',
            trailing: V2MetaTag(
              label: '充电中',
              showDot: true,
              color: V2Color.accent,
              background: V2Color.tintAccent,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              _metricBox(
                label: '功率',
                value: v2Fixed(
                  power,
                  digits: power != null && power < 10 ? 2 : 1,
                ),
                unit: 'kW',
                highlight: true,
              ),
              const SizedBox(width: 8),
              _metricBox(
                label: '电压',
                value: v2Fixed(voltage, digits: 0),
                unit: 'V',
                highlight: false,
              ),
              const SizedBox(width: 8),
              _metricBox(
                label: '电流',
                value: v2Fixed(current, digits: 1),
                unit: 'A',
                highlight: false,
              ),
            ],
          ),
          if (footNotes.isNotEmpty) ...<Widget>[
            const SizedBox(height: 11),
            Row(
              children: <Widget>[
                V2Icon.named('ic-bolt', size: 13, color: V2Color.accent),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    footNotes.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: V2Type.text12.style(color: V2Color.text2),
                  ),
                ),
              ],
            ),
          ],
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
      height: 104,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFFEBF2EE),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: V2Color.cardStroke, width: 1),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: V2Color.cardShadowAccent,
            offset: const Offset(0, 10),
            blurRadius: 24,
            spreadRadius: -6,
          ),
        ],
      ),
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _MapRoadPainter(accent: V2Color.accent),
              ),
            ),
          ),
          Align(
            alignment: const Alignment(0.26, -0.34),
            child: IgnorePointer(
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: V2Color.accent.withValues(alpha: 0.09),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: V2Color.accent.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: V2Color.accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3.5),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: V2Color.accent.withValues(alpha: 0.4),
                          offset: const Offset(0, 3),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(9, 0, 9, 9),
              child: Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: const Color(0xF5FFFFFF),
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x140F1F17),
                      offset: Offset(0, 3),
                      blurRadius: 10,
                    ),
                  ],
                ),
                child: Row(
                  children: <Widget>[
                    V2Icon.named('ic-pin', size: 13, color: V2Color.accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: V2Type.label12
                            .copyWith(size: 11.5, weight: FontWeight.w600)
                            .style(color: const Color(0xFF16221D)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    V2Icon.named('ic-chevron', size: 11, color: V2Color.text3),
                  ],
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
  const _MapRoadPainter({required this.accent});

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 358, size.height / 104);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 358, 104),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFFF2F7F4), Color(0xFFE6F0EA)],
        ).createShader(const Rect.fromLTWH(0, 0, 358, 104)),
    );
    // 街区绿地色块（柔和圆角，带淡淡主题绿意）。
    final Paint block = Paint()..color = accent.withValues(alpha: 0.075);
    for (final RRect r in <RRect>[
      RRect.fromLTRBR(8, 6, 66, 18, const Radius.circular(4)),
      RRect.fromLTRBR(84, 6, 198, 18, const Radius.circular(4)),
      RRect.fromLTRBR(218, 6, 296, 18, const Radius.circular(4)),
      RRect.fromLTRBR(314, 6, 352, 18, const Radius.circular(4)),
      RRect.fromLTRBR(8, 32, 66, 58, const Radius.circular(5)),
      RRect.fromLTRBR(86, 32, 196, 58, const Radius.circular(5)),
      RRect.fromLTRBR(218, 32, 296, 58, const Radius.circular(5)),
      RRect.fromLTRBR(314, 32, 352, 58, const Radius.circular(5)),
      RRect.fromLTRBR(8, 72, 66, 98, const Radius.circular(4)),
      RRect.fromLTRBR(86, 72, 196, 98, const Radius.circular(4)),
      RRect.fromLTRBR(218, 72, 296, 98, const Radius.circular(4)),
      RRect.fromLTRBR(314, 72, 352, 98, const Radius.circular(4)),
    ]) {
      canvas.drawRRect(r, block);
    }
    const List<(Offset, Offset)> segments = <(Offset, Offset)>[
      (Offset(-6, 24), Offset(364, 24)),
      (Offset(-6, 65), Offset(364, 65)),
      (Offset(76, -6), Offset(76, 110)),
      (Offset(207, -6), Offset(207, 110)),
      (Offset(305, -6), Offset(305, 110)),
    ];
    // 道路浅灰路缘衬底 + 白色路面，形成地图路网层次。
    final Paint casing = Paint()
      ..color = const Color(0xFFD5E2DA)
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.butt;
    final Paint road = Paint()
      ..color = Colors.white
      ..strokeWidth = 8.5
      ..strokeCap = StrokeCap.butt;
    for (final (Offset, Offset) seg in segments) {
      canvas.drawLine(seg.$1, seg.$2, casing);
    }
    for (final (Offset, Offset) seg in segments) {
      canvas.drawLine(seg.$1, seg.$2, road);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MapRoadPainter oldDelegate) =>
      oldDelegate.accent != accent;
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
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(child: V2SectionHeader(title: '快捷车控')),
              V2MetaTag(
                label: connected ? '已连接' : '演示数据',
                color: palette.accent,
                showDot: true,
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: '更多车控',
                child: GestureDetector(
                  key: const ValueKey<String>('quick-controls-more'),
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onOpenMore,
                  child: Container(
                    height: 24,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: V2Color.tintMuted.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          '更多',
                          style: V2Type.label11
                              .copyWith(size: 10.5, weight: FontWeight.w600)
                              .style(color: V2Color.text2),
                        ),
                        const SizedBox(width: 1),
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
            ],
          ),
          const SizedBox(height: 12),
          for (int r = 0; r < rows.length; r++) ...<Widget>[
            if (r > 0) const SizedBox(height: 10),
            Row(
              children: <Widget>[
                for (int c = 0; c < rows[r].length; c++) ...<Widget>[
                  if (c > 0) const SizedBox(width: 9),
                  Expanded(child: _buildButton(rows[r][c], palette)),
                ],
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
    final bool highlight =
        !action.disabled &&
        (action.solid || action.on || phase == V2ControlPhase.done);
    final bool fail = phase == V2ControlPhase.fail;

    final Gradient? tileGradient = highlight
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              palette.accent.withValues(alpha: 0.88),
              palette.accent,
            ],
          )
        : null;
    final Color tileColor = highlight
        ? palette.accent
        : action.disabled
        ? const Color(0xFFF1F4F2)
        : palette.tint.withValues(alpha: 0.62);
    final Color iconColor = fail
        ? V2Color.bad
        : highlight
        ? Colors.white
        : action.disabled
        ? V2Color.text3
        : palette.accent;
    final Color labelColor = highlight
        ? Colors.white
        : action.disabled
        ? V2Color.text3
        : const Color(0xFF2D3B34);

    Widget iconChild;
    switch (phase) {
      case V2ControlPhase.pending:
        iconChild = SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            valueColor: AlwaysStoppedAnimation<Color>(iconColor),
          ),
        );
      case V2ControlPhase.done:
        iconChild = V2Icon.named('ic-check', size: 21, color: iconColor);
      case V2ControlPhase.idle:
      case V2ControlPhase.fail:
        iconChild = V2Icon.named(action.icon, size: 21, color: iconColor);
    }

    return Semantics(
      button: true,
      enabled: !blocked,
      label: action.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: blocked ? null : action.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 74,
          padding: const EdgeInsets.only(top: 11, bottom: 8),
          decoration: BoxDecoration(
            gradient: tileGradient,
            color: tileColor,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(
              color: fail
                  ? V2Color.bad.withValues(alpha: 0.5)
                  : highlight
                  ? Colors.transparent
                  : palette.accent.withValues(
                      alpha: action.disabled ? 0 : 0.07,
                    ),
              width: 1,
            ),
            boxShadow: highlight
                ? <BoxShadow>[
                    BoxShadow(
                      color: palette.accent.withValues(alpha: 0.24),
                      offset: const Offset(0, 5),
                      blurRadius: 12,
                      spreadRadius: -3,
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: <Widget>[
              SizedBox(width: 26, height: 24, child: Center(child: iconChild)),
              const SizedBox(height: 5),
              Text(
                action.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: V2Type.label11
                    .copyWith(size: 10.5, weight: FontWeight.w600)
                    .style(color: labelColor),
              ),
            ],
          ),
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
        onTap: () => _execute(store, 'climate', () => store.toggleClimate()),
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

  /// 「闪灯鸣笛」使用官方单条指令 `horn-light-flash`（HornAndLight.HORN_LIGHT）。
  Future<void> _runFlashHonk(AppStore store) =>
      _run(store, 'flashHonk', 'flashHonk');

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
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 11),
      child: SizedBox(
        height: 168,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Expanded(child: V2SectionHeader(title: '座舱环境')),
                V2IconBadge(
                  icon: 'ic-thermo',
                  size: 24,
                  iconSize: 13,
                  radius: 8,
                ),
              ],
            ),
            const SizedBox(height: 10),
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
                        V2CountUpText(
                          value: interior,
                          decimals:
                              (interior == null ||
                                  interior == interior.roundToDouble())
                              ? 0
                              : 1,
                          style: V2Type.hero26
                              .copyWith(
                                size: 33,
                                lineHeight: 38,
                                weight: FontWeight.w700,
                              )
                              .style(color: V2Color.text1, tabular: true),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4, left: 3),
                          child: Text(
                            '°C',
                            style: V2Type.text13m.style(color: V2Color.accent),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (interior != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: V2MetaTag(
                      label: comfortLabel,
                      color: comfort ? V2Color.accent : V2Color.warn,
                      background: comfort
                          ? V2Color.tintAccent
                          : V2Color.tintWarn,
                      height: 20,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              '舱内温度',
              style: V2Type.legLabel
                  .copyWith(size: 9.5)
                  .style(color: V2Color.text3),
            ),
            const SizedBox(height: 7),
            SizedBox(
              height: 14,
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final double w = constraints.maxWidth;
                  final double dotLeft = (w * fillRatio - 7).clamp(0.0, w - 14);
                  return Stack(
                    alignment: Alignment.centerLeft,
                    children: <Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          height: 6,
                          width: w,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: <Color>[
                                const Color(0xFF9BC7DF).withValues(alpha: 0.65),
                                V2Color.accent.withValues(alpha: 0.78),
                                const Color(0xFFE8B16C).withValues(alpha: 0.7),
                              ],
                              stops: const <double>[0, 0.55, 1],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: dotLeft,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: V2Color.accent,
                              width: 2.5,
                            ),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: V2Color.accent.withValues(alpha: 0.3),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text('16°', style: tickStyle),
                Text('26°', style: tickStyle),
              ],
            ),
            const Spacer(),
            Divider(height: 1, thickness: 1, color: V2Color.separator),
            const SizedBox(height: 7),
            Row(
              children: <Widget>[
                V2Icon.named('ic-sun', size: 11, color: V2Color.text3),
                const SizedBox(width: 4),
                Text(
                  '车内空气',
                  style: V2Type.legLabel
                      .copyWith(size: 9.5)
                      .style(color: V2Color.text2),
                ),
                const Spacer(),
                Text(
                  'PM2.5 --',
                  style: V2Type.legLabel
                      .copyWith(size: 9.5)
                      .style(color: V2Color.text3),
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
    final TextStyle footerStyle = V2Type.legLabel.style(
      color: const Color(0xFF7A8882),
    );

    Widget tyreBadge(String label, double? v, {required bool left}) {
      final bool bad = v != null && (v < 240 || v > 320);
      final Color valueColor = bad ? V2Color.bad : V2Color.text1;
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Text(
            label,
            style: V2Type.label11
                .copyWith(size: 9.5)
                .style(color: V2Color.text3),
          ),
          const SizedBox(height: 1),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: V2CountUpText(
              value: v,
              decimals: 0,
              placeholder: '--',
              suffix: ' kPa',
              maxLines: 1,
              style: V2Type.title14
                  .copyWith(size: 13.5, weight: FontWeight.w700)
                  .style(color: valueColor, tabular: true),
            ),
          ),
        ],
      );
    }

    return V2GlassCard(
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 11),
      child: SizedBox(
        height: 168,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Expanded(child: V2SectionHeader(title: '车辆健康')),
                V2MetaTag(
                  label: badgeText,
                  color: badgeColor,
                  background: badgeBg,
                  height: 20,
                  fontSize: 9.5,
                  showDot: true,
                ),
              ],
            ),
            const Spacer(),
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    children: <Widget>[
                      tyreBadge('左前', tyres[0], left: true),
                      const SizedBox(height: 16),
                      tyreBadge('左后', tyres[2], left: true),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                CustomPaint(
                  size: const Size(28, 96),
                  painter: _CarTopPainter(accent: V2Color.accent),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    children: <Widget>[
                      tyreBadge('右前', tyres[1], left: false),
                      const SizedBox(height: 16),
                      tyreBadge('右后', tyres[3], left: false),
                    ],
                  ),
                ),
              ],
            ),
            const Spacer(),
            Divider(height: 1, thickness: 1, color: V2Color.separator),
            const SizedBox(height: 7),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  V2Icon.named('ic-battery', size: 11, color: V2Color.text3),
                  const SizedBox(width: 3),
                  Text('12V ', maxLines: 1, style: footerStyle),
                  V2CountUpText(
                    value: battery,
                    decimals: 1,
                    suffix: 'V',
                    maxLines: 1,
                    style: footerStyle,
                  ),
                  Text(' · 里程 ', maxLines: 1, style: footerStyle),
                  V2CountUpText(
                    value: odo,
                    groupThousands: true,
                    suffix: 'km',
                    maxLines: 1,
                    style: footerStyle,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CarTopPainter extends CustomPainter {
  const _CarTopPainter({required this.accent});

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final Paint fill = Paint()..color = accent.withValues(alpha: 0.08);
    final Paint stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..color = accent.withValues(alpha: 0.38);

    final RRect body = RRect.fromRectAndRadius(
      Rect.fromLTWH(2, 1, w - 4, h - 2),
      Radius.circular(w * 0.38),
    );
    canvas.drawRRect(body, fill);
    canvas.drawRRect(body, stroke);

    final Paint glass = Paint()..color = accent.withValues(alpha: 0.16);
    final Path wind = Path()
      ..moveTo(w * 0.21, h * 0.27)
      ..lineTo(w * 0.79, h * 0.27)
      ..lineTo(w * 0.72, h * 0.38)
      ..lineTo(w * 0.28, h * 0.38)
      ..close();
    canvas.drawPath(wind, glass);
    final Path rear = Path()
      ..moveTo(w * 0.28, h * 0.72)
      ..lineTo(w * 0.72, h * 0.72)
      ..lineTo(w * 0.77, h * 0.82)
      ..lineTo(w * 0.23, h * 0.82)
      ..close();
    canvas.drawPath(rear, glass);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.27, h * 0.41, w * 0.46, h * 0.28),
        const Radius.circular(3),
      ),
      Paint()..color = accent.withValues(alpha: 0.06),
    );
  }

  @override
  bool shouldRepaint(covariant _CarTopPainter oldDelegate) =>
      oldDelegate.accent != accent;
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

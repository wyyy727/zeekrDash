import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../../widgets/bar_chart.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/glass_tab_bar.dart';
import '../../widgets/soc_ring.dart';
import '../../widgets/v2_background.dart';

/// Static, synthetic mileage data used only by the P0.5 Spike appendix.
const List<V2BarPoint> v2SpikeMileagePoints = [
  V2BarPoint(label: '16', value: 68),
  V2BarPoint(label: '17', value: 42),
  V2BarPoint(label: '18', value: 0),
  V2BarPoint.missing(label: '19'),
  V2BarPoint(label: '20', value: 54),
  V2BarPoint(label: '21', value: 118),
  V2BarPoint(label: '22', value: 81),
];

/// P0.5 Spike: a static, pixel-oriented replica of the historical V2 HTML
/// dashboard (retired in P8), plus a self-drawn bar-chart appendix.
///
/// Everything on this screen is fixed demo data. It is deliberately not wired
/// to the vehicle backend: the Spike answers visual and performance questions
/// only. The reference screenshot is 390x844 CSS px; the phone frame is laid
/// out at that width and scaled only by the browser's device pixel ratio.
class DashboardSpikeScreen extends StatelessWidget {
  const DashboardSpikeScreen({super.key, this.now});

  /// Injectable clock so tests can pin the "更新于 HH:mm" label.
  final DateTime? now;

  static String _two(int value) => value.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final clock = now ?? DateTime.now();
    final updatedLabel = '更新于 ${_two(clock.hour)}:${_two(clock.minute)}';

    return Scaffold(
      backgroundColor: V2Color.bgBottom,
      body: LayoutBuilder(
        builder: (context, constraints) {
          // The HTML `.screen` is a fixed 390px-wide canvas with a 44px
          // radius at every viewport width; its corners reveal the page's
          // #E8EEF7 background. On wider desktop windows we center the same
          // 390×844 design canvas (adds a soft drop shadow only).
          final wide = constraints.maxWidth > V2Metrics.designWidth;
          final width = math.min(constraints.maxWidth, V2Metrics.designWidth);
          final height = wide
              ? math.min(constraints.maxHeight, 844.0)
              : constraints.maxHeight;

          return Center(
            child: Container(
              key: const ValueKey('v2-phone-frame'),
              width: width,
              height: height,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: V2Color.bgTop,
                borderRadius: BorderRadius.circular(44),
                boxShadow: wide
                    ? const [
                        BoxShadow(
                          color: Color(0x334A5778),
                          blurRadius: 56,
                          offset: Offset(0, 24),
                        ),
                      ]
                    : null,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const V2Background(),
                  SingleChildScrollView(
                    key: const ValueKey('v2-dashboard-scroll'),
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 105),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 32,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                key: const ValueKey('v2-source-pill'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: V2Color.tintWarn,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '模拟数据',
                                  style: V2Type.label11.style(
                                    color: V2Color.warn,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                updatedLabel,
                                key: const ValueKey('v2-updated-label'),
                                style: V2Type.label11
                                    .copyWith(lineHeight: 16)
                                    .style(color: V2Color.text3),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        const _SocCard(key: ValueKey('v2-soc-card')),
                        const SizedBox(height: 12),
                        const _MetricsCard(key: ValueKey('v2-metrics-card')),
                        const SizedBox(height: 12),
                        const _TyreCard(key: ValueKey('v2-tyre-card')),
                        const SizedBox(height: 12),
                        const _StatusCard(key: ValueKey('v2-status-card')),
                        const SizedBox(height: 12),
                        const _LocationCard(key: ValueKey('v2-location-card')),
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '数据来自非官方接口，仅供参考',
                              key: const ValueKey('v2-footnote'),
                              style: V2Type.foot11.style(color: V2Color.text3),
                            ),
                          ),
                        ),
                        // The Spike-only chart appendix sits below the V2
                        // dashboard replica so the above-the-fold frame can
                        // be compared against the HTML reference directly.
                        // Scroll down to inspect the CustomPainter chart.
                        const SizedBox(height: 16),
                        const SizedBox(height: 24),
                        const V2BarChart(
                          key: ValueKey('v2-spike-chart'),
                          title: '近 7 日里程 (km)',
                          points: v2SpikeMileagePoints,
                          tone: V2BarTone.mileage,
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: V2Metrics.tabBarSideInset,
                    right: V2Metrics.tabBarSideInset,
                    bottom: V2Metrics.tabBarBottomGap,
                    child: const V2TabBar(selectedIndex: 0, onSelected: null),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// SOC card
// ---------------------------------------------------------------------------

class _SocCard extends StatelessWidget {
  const _SocCard({super.key});

  static Color get _plateTint => V2Color.accent.withValues(alpha: 0.12);

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const V2SocRing(value: 68),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _plateTint,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    '沪A·D8821',
                    style: V2Type.chip11.style(color: V2Color.accent),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text('续航', style: V2Type.body15.style()),
                    const SizedBox(width: 6),
                    Text('510', style: V2Type.body15.style(tabular: true)),
                    const SizedBox(width: 6),
                    Text(
                      'km',
                      style: V2Type.label11.style(color: V2Color.text2),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      '总里程',
                      style: V2Type.body14.style(color: V2Color.text2),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '8,642',
                      style: V2Type.body14.style(
                        color: V2Color.text2,
                        tabular: true,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'km',
                      style: V2Type.label11.style(color: V2Color.text2),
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

// ---------------------------------------------------------------------------
// Metrics card
// ---------------------------------------------------------------------------

class _MetricsCard extends StatelessWidget {
  const _MetricsCard({super.key});

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: _MetricCell(label: '车内温度', value: '23.5', unit: '°C'),
              ),
              SizedBox(width: 12),
              const Expanded(
                child: _MetricCell(label: '当前气温', value: '22', unit: '°C'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Expanded(
                child: _MetricCell(
                  label: '平均能耗',
                  value: '15.8',
                  unit: 'kWh/100km',
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: _MetricCell(label: '12V 电瓶', value: '13.2', unit: 'V'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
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
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: V2Type.label11.style(color: V2Color.text3)),
        const SizedBox(height: 2),
        // `avgConsumption + unit` is the widest value line (156px cell in the
        // 390 canvas). FittedBox keeps the one-line HTML layout intact when a
        // platform fallback font is wider than Inter (and under large text).
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(value, style: V2Type.num16.style(tabular: true)),
              const SizedBox(width: 2),
              Text(unit, style: V2Type.label11.style(color: V2Color.text3)),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Tyre card
// ---------------------------------------------------------------------------

class _TyreCard extends StatelessWidget {
  const _TyreCard({super.key});

  static const List<(String, String)> _values = [
    ('左前', '250'),
    ('右前', '248'),
    ('左后', '252'),
    ('右后', '249'),
  ];

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < _values.length; i++) {
      if (i > 0) children.add(const SizedBox(width: 8));
      children.add(
        Expanded(
          child: _TyreCell(label: _values[i].$1, value: _values[i].$2),
        ),
      );
    }
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text('胎压', style: V2Type.title14.style()),
              const SizedBox(width: 4),
              Text('kPa', style: V2Type.label11.style(color: V2Color.text3)),
            ],
          ),
          const SizedBox(height: 8),
          Row(children: children),
        ],
      ),
    );
  }
}

class _TyreCell extends StatelessWidget {
  const _TyreCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: V2Type.label11.style(color: V2Color.text3)),
        const SizedBox(height: 2),
        Text(value, style: V2Type.num16.style(tabular: true)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Body status card
// ---------------------------------------------------------------------------

class _StatusCard extends StatelessWidget {
  const _StatusCard({super.key});

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('车身状态', style: V2Type.title14.style()),
          const SizedBox(height: 8),
          const Row(
            children: [
              Expanded(
                child: _StatusItem(
                  label: '锁车 · ',
                  value: '已锁',
                  tone: V2Color.good,
                ),
              ),
              Expanded(
                child: _StatusItem(
                  label: '车门 · ',
                  value: '全部关闭',
                  tone: V2Color.good,
                ),
              ),
              Expanded(
                child: _StatusItem(
                  label: '空调 · ',
                  value: '关闭',
                  tone: V2Color.text2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          const Row(
            children: [
              Expanded(
                child: _StatusItem(
                  label: '车窗 · ',
                  value: '全部关闭',
                  tone: V2Color.good,
                ),
              ),
              Expanded(
                child: _StatusItem(
                  label: '后备箱 · ',
                  value: '已关',
                  tone: V2Color.good,
                ),
              ),
              Expanded(
                child: _StatusItem(
                  label: '前备箱 · ',
                  value: '已关',
                  tone: V2Color.good,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusItem extends StatelessWidget {
  const _StatusItem({
    required this.label,
    required this.value,
    required this.tone,
  });

  final String label;
  final String value;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: V2Type.item12.style(color: V2Color.text2),
        ),
        Text(
          value,
          maxLines: 1,
          softWrap: false,
          style: V2Type.item12.style(color: tone),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Location card
// ---------------------------------------------------------------------------

class _LocationCard extends StatelessWidget {
  const _LocationCard({super.key});

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text('车辆位置', style: V2Type.title14.style()),
              const Spacer(),
              Text(
                '最后上报 10月19日 10:48',
                style: V2Type.label11.style(color: V2Color.text3),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '演示园区 · 地下车库 B2',
            style: V2Type.text13.style(color: V2Color.text2),
          ),
          const SizedBox(height: 8),
          Text(
            '演示市演示区演示路 88 号',
            style: V2Type.foot11.style(color: V2Color.text3),
          ),
          const SizedBox(height: 8),
          Text(
            '位置取自车辆最后一次上报，车辆移动后可能不会立即更新。',
            style: V2Type.foot11.style(color: V2Color.text3),
          ),
        ],
      ),
    );
  }
}

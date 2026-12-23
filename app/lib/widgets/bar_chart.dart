// V2 bar chart — a CustomPainter port of index-v2.html v2Chart / v2BarBody.
//
// Scope for the Spike: static painting of the 7-day (or 30-day) geometry with
// no entrance animation, tooltips or selection yet (motion tokens are defined
// in tokens.dart for P3). The painter covers: rounded gradient bars, stacked
// dynamic/static split, missing-day placeholders, min-2px bars, value labels,
// Y axis ticks from the nice-max scale, and per-bar X labels.
//
// Geometry truth:
//   7d: bar 26, gap 30, pitch 56, row height 132, avail 112
//       content width = n*pitch - gap (362 for 7 bars) → horizontal scroll,
//       showing ~5 bars in the 288px plot viewport at 390 screen width.
//   30d: bar 20, gap 12, pitch 32, row 120, avail 120, no value labels.
// Missing is a dashed 8px slot; a real 0 is a 2px minimum gradient bar.

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'glass_card.dart';

/// Shared state for the two linked charts (TripsView passes the same `selection`
/// and `offset` to the mileage and energy charts in Swift). One chart's scroll
/// or tap is reflected by the other, pixel-for-pixel.
class V2ChartLink extends ChangeNotifier {
  int selection = -1;
  double offset = 0;

  void select(int index) {
    if (selection == index) return;
    selection = index;
    notifyListeners();
  }

  void setOffset(double value) {
    if ((offset - value).abs() <= 0.5) return;
    offset = value;
    notifyListeners();
  }

  void reset() {
    selection = -1;
    offset = 0;
    notifyListeners();
  }
}

enum V2BarTone {
  /// Cyan → violet, one bar per day (trips mileage).
  mileage,

  /// Peach → pink, one bar per day (energy).
  energy,
}

@immutable
class V2BarPoint {
  const V2BarPoint({required this.label, required this.value, this.stacked = 0})
    : missing = false;

  /// No reading for that day: paints the 8px dashed placeholder.
  const V2BarPoint.missing({required this.label})
    : value = 0,
      stacked = 0,
      missing = true;

  final String label;

  /// Dynamic or single-series value. For a split bar this is the bottom part.
  final double value;

  /// Static part drawn on top of [value]. Zero for a single-series bar.
  final double stacked;
  final bool missing;

  double? get total => missing ? null : value + stacked;
}

/// v2NiceMax: round up to the next {1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10}×10^n.
double v2NiceMax(double v) {
  if (!v.isFinite || v <= 0) return 1;
  final double mag = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  for (final double m in const <double>[1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10]) {
    if (m * mag >= v) return (m * mag * 100).round() / 100;
  }
  return 10 * mag;
}

/// Y-axis ticks as raw values before display formatting: [max, 2/3max, 1/3max, 0].
List<double> v2Ticks(double max) {
  return <double>[
    max,
    max * 2 / 3,
    max / 3,
    0,
  ].map((double t) => (t * 10).round() / 10).toList(growable: false);
}

/// Display formatting of a Y tick (JS: integer or max >= 10 → rounds, else 1dp).
String v2FormatTick(double tick, double max) {
  if (tick == tick.roundToDouble() || max >= 10) return tick.round().toString();
  return tick.toStringAsFixed(1);
}

class V2BarChart extends StatelessWidget {
  const V2BarChart({
    super.key,
    required this.title,
    required this.points,
    this.tone = V2BarTone.mileage,
    this.decimals = 0,
    this.compact = false,
  });

  final String title;
  final List<V2BarPoint> points;
  final V2BarTone tone;

  /// Decimal places for top value labels (0 = rounded integer).
  final int decimals;

  /// 30-day compact geometry (20px bars, 12px gap, 120px plot, no labels).
  final bool compact;

  double get _maxValue {
    double m = 0;
    for (final V2BarPoint p in points) {
      final double? t = p.total;
      if (t != null && t > m) m = t;
    }
    return v2NiceMax(m);
  }

  bool get _hasSplit =>
      points.any((V2BarPoint p) => p.total != null && p.stacked > 0);

  @override
  Widget build(BuildContext context) {
    final double barWidth = compact
        ? V2Metrics.chartBarWidthCompact
        : V2Metrics.chartBarWidth;
    final double gap = compact
        ? V2Metrics.chartBarGapCompact
        : V2Metrics.chartBarGap;
    final double rowHeight = compact
        ? V2Metrics.chartBarHeightCompact
        : V2Metrics.chartBarHeight;
    final double plotHeight = compact
        ? V2Metrics.chartPlotHeightCompact
        : V2Metrics.chartPlotHeight;
    final double pitch = barWidth + gap;
    final double contentWidth = math.max(barWidth, points.length * pitch - gap);
    final double max = _maxValue;
    final List<double> ticks = v2Ticks(max);

    return Semantics(
      container: true,
      label: '柱状图：$title',
      child: V2GlassCard(
        padding: const EdgeInsets.all(V2Metrics.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(child: Text(title, style: V2Type.title14.style())),
                if (_hasSplit) const _SplitLegend(),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: V2Metrics.chartYAxisWidth,
                  height: rowHeight,
                  child: CustomPaint(
                    painter: _YAxisPainter(
                      ticks: ticks,
                      max: max,
                      height: rowHeight,
                    ),
                  ),
                ),
                const SizedBox(width: V2Metrics.chartAxisGap),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const ClampingScrollPhysics(),
                    child: SizedBox(
                      width: contentWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          SizedBox(
                            width: contentWidth,
                            height: rowHeight,
                            child: CustomPaint(
                              painter: _BarsPainter(
                                points: points,
                                max: max,
                                rowHeight: rowHeight,
                                plotHeight: plotHeight,
                                barWidth: barWidth,
                                gap: gap,
                                tone: tone,
                                decimals: decimals,
                                compact: compact,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            width: contentWidth,
                            height: V2Metrics.chartXAxisHeight,
                            child: CustomPaint(
                              painter: _XAxisPainter(
                                points: points,
                                barWidth: barWidth,
                                gap: gap,
                                compact: compact,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SplitLegend extends StatelessWidget {
  const _SplitLegend();

  @override
  Widget build(BuildContext context) {
    const BorderRadius radius = BorderRadius.all(Radius.circular(2));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[V2Color.barDynTop, V2Color.barDynBottom],
            ),
          ),
        ),
        const SizedBox(width: 5),
        Text('动态', style: V2Type.legLabel.style(color: V2Color.text3)),
        const SizedBox(width: 11),
        Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[V2Color.barStatTop, V2Color.barStatBottom],
            ),
          ),
        ),
        const SizedBox(width: 5),
        Text('静态', style: V2Type.legLabel.style(color: V2Color.text3)),
      ],
    );
  }
}

class _YAxisPainter extends CustomPainter {
  const _YAxisPainter({
    required this.ticks,
    required this.max,
    required this.height,
  });

  final List<double> ticks;
  final double max;
  final double height;

  @override
  void paint(Canvas canvas, Size size) {
    if (ticks.isEmpty) return;
    final double line = V2Type.axis10.lineHeight;
    final double step = ticks.length == 1
        ? 0
        : (height - line) / (ticks.length - 1);
    for (int i = 0; i < ticks.length; i++) {
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: v2FormatTick(ticks[i], max),
          style: V2Type.axis10.style(color: V2Color.text3),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        textAlign: TextAlign.right,
        textWidthBasis: TextWidthBasis.parent,
      )..layout(minWidth: size.width, maxWidth: size.width);
      tp.paint(canvas, Offset(0, i * step));
    }
  }

  @override
  bool shouldRepaint(covariant _YAxisPainter oldDelegate) =>
      oldDelegate.max != max ||
      oldDelegate.height != height ||
      oldDelegate.ticks.join(',') != ticks.join(',');
}

class _XAxisPainter extends CustomPainter {
  const _XAxisPainter({
    required this.points,
    required this.barWidth,
    required this.gap,
    required this.compact,
  });

  final List<V2BarPoint> points;
  final double barWidth;
  final double gap;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final TextStyle style = compact
        ? V2Type.label11
              .style(color: V2Color.text3)
              .copyWith(fontSize: 10, height: 16 / 10)
        : V2Type.xAxis11.style(color: V2Color.text3);
    for (int i = 0; i < points.length; i++) {
      // Compact (30-day) x labels only on every Nth position, centered on the
      // bar; the full 30 labels would collide in 20px slots. Keep it simple for
      // the Spike: show every 3rd label when compact, all labels for 7-day.
      if (compact && i % 3 != 0) continue;
      final TextPainter tp = TextPainter(
        text: TextSpan(text: points[i].label, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        textAlign: TextAlign.center,
      )..layout(minWidth: barWidth, maxWidth: barWidth);
      tp.paint(canvas, Offset(i * (barWidth + gap), 0));
    }
  }

  @override
  bool shouldRepaint(covariant _XAxisPainter oldDelegate) =>
      !listEquals(oldDelegate.points, points) ||
      oldDelegate.barWidth != barWidth ||
      oldDelegate.gap != gap ||
      oldDelegate.compact != compact;
}

class _BarsPainter extends CustomPainter {
  const _BarsPainter({
    required this.points,
    required this.max,
    required this.rowHeight,
    required this.plotHeight,
    required this.barWidth,
    required this.gap,
    required this.tone,
    required this.decimals,
    required this.compact,
  });

  final List<V2BarPoint> points;
  final double max;
  final double rowHeight;
  final double plotHeight;
  final double barWidth;
  final double gap;
  final V2BarTone tone;
  final int decimals;
  final bool compact;

  static const double _radius = V2Metrics.barRadius;
  static const double _valueGap = V2Metrics.chartValueGap;
  static const double _valueHeight = V2Metrics.chartValueHeight;
  static const double _placeholderHeight = 8;

  @override
  void paint(Canvas canvas, Size size) {
    final double pitch = barWidth + gap;
    for (int i = 0; i < points.length; i++) {
      final V2BarPoint p = points[i];
      final double x = i * pitch;
      final double? total = p.total;

      if (total == null) {
        // Missing day: 8px dashed empty slot at the baseline.
        final RRect slot = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            x,
            rowHeight - _placeholderHeight,
            barWidth,
            _placeholderHeight,
          ),
          const Radius.circular(_radius),
        );
        final Paint fill = Paint()
          ..color = V2Color.placeholderFill
          ..style = PaintingStyle.fill;
        canvas.drawRRect(slot, fill);
        final Paint dash = Paint()
          ..color = V2Color.placeholderStroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1;
        _drawDashedRRect(canvas, slot, dash, dashLength: 3.0, gapLength: 2.5);
        if (!compact) {
          _paintValue(
            canvas,
            x,
            rowHeight - _placeholderHeight - _valueGap - _valueHeight,
            '--',
            0,
            decimals,
          );
        }
        continue;
      }

      final double h = math.max(
        V2Metrics.chartMinBarHeight,
        ((total / max) * plotHeight).roundToDouble(),
      );
      final Rect barRect = Rect.fromLTWH(x, rowHeight - h, barWidth, h);
      final RRect barRRect = RRect.fromRectAndRadius(
        barRect,
        const Radius.circular(_radius),
      );

      canvas.save();
      canvas.clipRRect(barRRect);
      final bool split = p.stacked > 0;

      if (split) {
        // Dynamic (orange→pink) sits at the bottom, static (purple) on top.
        // Static gets at least 2px and never swallows the whole bar.
        double hs = ((p.stacked / total) * h).roundToDouble();
        hs = hs.clamp(2.0, h - 1).toDouble();
        final double hd = h - hs;
        if (hd > 0) {
          final Rect dynRect = Rect.fromLTWH(x, rowHeight - hd, barWidth, hd);
          canvas.drawRect(
            dynRect,
            Paint()
              ..shader = const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[V2Color.barDynTop, V2Color.barDynBottom],
              ).createShader(dynRect),
          );
        }
        final Rect statRect = Rect.fromLTWH(x, rowHeight - h, barWidth, hs);
        canvas.drawRect(
          statRect,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[V2Color.barStatTop, V2Color.barStatBottom],
            ).createShader(statRect),
        );
      } else {
        final List<Color> colors = tone == V2BarTone.mileage
            ? const <Color>[V2Color.barMileageTop, V2Color.barMileageBottom]
            : const <Color>[V2Color.barDynTop, V2Color.barDynBottom];
        canvas.drawRRect(
          barRRect,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: colors,
            ).createShader(barRect),
        );
      }
      canvas.restore();

      if (!compact) {
        final String label = decimals > 0
            ? total.toStringAsFixed(decimals)
            : total.round().toString();
        _paintValue(
          canvas,
          x,
          rowHeight - h - _valueGap - _valueHeight,
          label,
          total,
          decimals,
        );
      }
    }
  }

  void _paintValue(
    Canvas canvas,
    double x,
    double y,
    String label,
    double value,
    int decimals,
  ) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: label,
        style: V2Type.axis10.style(color: V2Color.text3, tabular: true),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      textAlign: TextAlign.center,
    )..layout(minWidth: barWidth, maxWidth: barWidth);
    tp.paint(canvas, Offset(x, y));
  }

  void _drawDashedRRect(
    Canvas canvas,
    RRect rrect,
    Paint paint, {
    required double dashLength,
    required double gapLength,
  }) {
    final Path path = Path()..addRRect(rrect);
    for (final PathMetric metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final double next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter oldDelegate) =>
      !listEquals(oldDelegate.points, points) ||
      oldDelegate.max != max ||
      oldDelegate.rowHeight != rowHeight ||
      oldDelegate.plotHeight != plotHeight ||
      oldDelegate.barWidth != barWidth ||
      oldDelegate.gap != gap ||
      oldDelegate.tone != tone ||
      oldDelegate.decimals != decimals ||
      oldDelegate.compact != compact;
}

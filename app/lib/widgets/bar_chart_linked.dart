// Port of ZeekrDash/Core/Components/V2BarChart.swift + HScrollDriver.swift.
//
// The P0.5 `V2BarChart` is a static CustomPainter snapshot (kept intact for
// the spike screen and its golden assertions). This is the P3 production
// component: widget bars with staggered entrance growth, linked horizontal
// scrolling (two charts share one V2ChartLink), tap-to-select tooltips, and
// selection-follows-viewport-centre, all with reduce-motion fallbacks.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';
import 'bar_chart.dart'
    show V2BarPoint, V2BarTone, V2ChartLink, v2FormatTick, v2NiceMax, v2Ticks;
import 'glass_card.dart';

class V2LinkedBarChart extends StatefulWidget {
  const V2LinkedBarChart({
    super.key,
    required this.title,
    required this.points,
    this.days = 7,
    this.decimals = 0,
    this.unit = '',
    this.tone = V2BarTone.mileage,
    this.animate = true,
    this.baseDelay = 0,
    this.link,
  });

  final String title;
  final List<V2BarPoint> points;
  final int days;
  final int decimals;
  final String unit;
  final V2BarTone tone;
  final bool animate;

  /// HTML `--base: 120ms` for the second ("energy") card.
  final double baseDelay;
  final V2ChartLink? link;

  @override
  State<V2LinkedBarChart> createState() => _V2LinkedBarChartState();
}

class _V2LinkedBarChartState extends State<V2LinkedBarChart>
    with SingleTickerProviderStateMixin {
  // Swift: stagger(i) = min(i*0.044, 0.300) for 7-day, 0 for 30-day;
  // barAnimation = .timingCurve(0.22, 0.61, 0.36, 1, duration: 0.52).delay(delay).
  static const double _growSeconds = 0.52;
  static const double _maxStagger = 0.300;
  static const Cubic _growCurve = Cubic(0.22, 0.61, 0.36, 1);
  static const double _yAxisW = 30;
  static const double _rowGap = 8;
  static const double _tipHeight = 25;

  AnimationController? _growth;
  ScrollController? _scroll;
  V2ChartLink? _observedLink;
  bool _dragging = false;
  bool _didInitOffset = false;
  bool _hasStartedEntrance = false;
  double? _lastCardWidth;
  double _viewportW = 0;
  double _maxOffset = 0;
  double _contentWidth = 0;
  int _localSelection = -1;

  bool get _isD30 => widget.days != 7;
  double get _barW => _isD30 ? 20 : 26;
  double get _pitch => _isD30 ? 32 : 56;
  double get _barsH => _isD30 ? 120 : 132;
  double get _avail => _isD30 ? 120 : 112;
  double get _gap => _pitch - _barW;
  int get _selection => widget.link?.selection ?? _localSelection;

  double get _totalSeconds =>
      widget.baseDelay + (_isD30 ? 0 : _maxStagger) + _growSeconds;

  double get _maxValue {
    double m = 0;
    for (final V2BarPoint p in widget.points) {
      final double? t = p.total;
      if (t != null && t > m) m = t;
    }
    return v2NiceMax(m);
  }

  double _barHeight(double? total, double max) =>
      total == null ? 8 : math.max(2, (total / max * _avail).roundToDouble());

  @override
  void initState() {
    super.initState();
    _growth = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (_totalSeconds * 1000).round()),
    );
    _scroll = ScrollController();
    _scroll!.addListener(_onLocalScroll);
    _observeLink();
  }

  void _observeLink() {
    final V2ChartLink? link = widget.link;
    if (link == _observedLink) return;
    _observedLink?.removeListener(_onLink);
    _observedLink = link;
    link?.addListener(_onLink);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduce = V2MotionPolicy.of(context).animationsDisabled;
    if (!_hasStartedEntrance) {
      _startEntrance();
    } else if (reduce) {
      // Reduce motion switched on mid-flight (or after the entrance): snap to
      // the final state. Ordinary dependency changes (MediaQuery, theme)
      // must NOT replay the entrance animation.
      if (_growth!.value != 1) _growth!.value = 1;
      _scheduleInitOffset();
    }
  }

  @override
  void didUpdateWidget(covariant V2LinkedBarChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    _observeLink();
    if (oldWidget.days != widget.days ||
        !_samePoints(oldWidget.points, widget.points)) {
      _didInitOffset = false;
      _startEntrance();
    } else if (oldWidget.link != widget.link) {
      // New link on the same data: jump to the newest day once, no replay.
      _didInitOffset = false;
      _scheduleInitOffset();
    }
  }

  bool _samePoints(List<V2BarPoint> a, List<V2BarPoint> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].label != b[i].label ||
          a[i].value != b[i].value ||
          a[i].stacked != b[i].stacked ||
          a[i].missing != b[i].missing) {
        return false;
      }
    }
    return true;
  }

  void _scheduleInitOffset() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _initOffset();
    });
  }

  void _startEntrance() {
    _hasStartedEntrance = true;
    final bool reduce = V2MotionPolicy.of(context).animationsDisabled;
    if (!widget.animate || reduce) {
      _growth!.value = 1;
    } else {
      _growth!.duration = Duration(
        milliseconds: (_totalSeconds * 1000).round(),
      );
    }
    // Swift sleeps 40ms (~2.5 frames) so 0→target isn't coalesced into one
    // commit. A post-frame callback serves the same purpose in Flutter.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // The ScrollController only has clients after the first frame.
      // This runs in the reduce-motion / animate:false paths too: otherwise
      // the chart never leaves offset 0 (oldest day) when first laid out.
      _initOffset();
      final bool nowReduce = V2MotionPolicy.of(context).animationsDisabled;
      if (widget.animate && !nowReduce) {
        _growth!.forward(from: 0);
      } else {
        _growth!.value = 1;
      }
    });
  }

  @override
  void dispose() {
    _observedLink?.removeListener(_onLink);
    _scroll?.removeListener(_onLocalScroll);
    _scroll?.dispose();
    _growth?.dispose();
    super.dispose();
  }

  double _growthFor(int index) {
    final double t = _growth?.value ?? 1;
    final bool reduce = V2MotionPolicy.of(context).animationsDisabled;
    if (!widget.animate || reduce) return 1;
    final double stagger = _isD30 ? 0 : math.min(index * 0.044, _maxStagger);
    final double delay = widget.baseDelay + stagger;
    final double local = ((t * _totalSeconds - delay) / _growSeconds).clamp(
      0.0,
      1.0,
    );
    return _growCurve.transform(local);
  }

  void _onLocalScroll() {
    final V2ChartLink? link = widget.link;
    if (link == null || !_scroll!.hasClients) return;
    link.setOffset(_scroll!.offset);
  }

  void _onLink() {
    final V2ChartLink? link = widget.link;
    if (link == null || !_scroll!.hasClients) return;
    if (!_dragging && (_scroll!.offset - link.offset).abs() > 0.5) {
      _scroll!.jumpTo(link.offset.clamp(0.0, _maxOffset));
    }
    _followSelection();
    if (mounted) {
      setState(() {});
    }
  }

  /// Swift followSelection(): while scrolling, the selected bar follows the
  /// viewport centre; when there is no selection (-1) nothing moves.
  void _followSelection() {
    final V2ChartLink? link = widget.link;
    if (link == null ||
        link.selection < 0 ||
        _maxOffset <= 0 ||
        _viewportW <= 0 ||
        widget.points.isEmpty) {
      return;
    }
    final double center = link.offset + _viewportW / 2;
    final double raw = (center - _barW / 2) / _pitch;
    final int index = math.min(
      math.max(0, raw.round()),
      widget.points.length - 1,
    );
    if (index != link.selection) link.select(index);
  }

  void _select(int index) {
    final V2ChartLink? link = widget.link;
    if (link != null) {
      link.select(link.selection == index ? -1 : index);
    } else {
      setState(() => _localSelection = _localSelection == index ? -1 : index);
    }
  }

  /// Swift handleTap(contentX): hits outside the bar width are gaps.
  void _handleTap(Offset local) {
    final double contentX = local.dx + (_scroll?.offset ?? 0);
    final int index = (contentX / _pitch).floor();
    final double within = contentX - index * _pitch;
    if (index < 0 || index >= widget.points.length) return;
    if (within > _barW) return;
    if (widget.points[index].total == null) return;
    _select(index);
  }

  String _valueLabel(double v) => widget.decimals > 0
      ? v.toStringAsFixed(widget.decimals)
      : v.round().toString();

  String? get _tipText {
    final int i = _selection;
    if (i < 0 || i >= widget.points.length) return null;
    final V2BarPoint p = widget.points[i];
    final List<String> parts = <String>[p.label];
    final double? total = p.total;
    parts.add(
      total == null ? '无数据' : '${_valueLabel(total)} ${widget.unit}'.trim(),
    );
    if (p.stacked > 0) {
      parts.add(
        '动态 ${p.value.toStringAsFixed(1)} · '
        '静态 ${p.stacked.toStringAsFixed(1)}',
      );
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final double max = _maxValue;
    final List<double> ticks = v2Ticks(max);
    final double offset =
        widget.link?.offset ??
        (_scroll?.hasClients == true ? _scroll!.offset : 0);
    _contentWidth = math.max(_barW, widget.points.length * _pitch - _gap);

    return Semantics(
      container: true,
      label: '柱状图：${widget.title}',
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double cardWidth = constraints.maxWidth;
          _viewportW = math.max(
            0,
            // -2: V2GlassCard's 1px border on each side sits outside padding.
            cardWidth - V2Metrics.cardPadding * 2 - _yAxisW - _rowGap - 2,
          );
          _maxOffset = math.max(0, _contentWidth - _viewportW);
          if (_lastCardWidth != null && _lastCardWidth != cardWidth) {
            // Real size change: replay the entrance and re-anchor the scroll at
            // the newest day. Deferred so we never markNeedsBuild mid-build.
            _didInitOffset = false;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _startEntrance();
            });
          }
          _lastCardWidth = cardWidth;
          _initOffset();

          final String? tip = _tipText;
          return Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              V2GlassCard(
                padding: const EdgeInsets.all(V2Metrics.cardPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox(
                      height: 20,
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              widget.title,
                              style: V2Type.title14.style(),
                            ),
                          ),
                          if (widget.points.any(
                            (V2BarPoint p) => p.stacked > 0,
                          ))
                            const _Legend(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          width: _yAxisW,
                          height: _barsH,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: <Widget>[
                              for (final double t in ticks)
                                Text(
                                  v2FormatTick(t, max),
                                  style: V2Type.axis10.style(
                                    color: V2Color.text3,
                                    tabular: true,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: _rowGap),
                        Expanded(
                          child: NotificationListener<ScrollNotification>(
                            onNotification: (ScrollNotification n) {
                              if (n is ScrollStartNotification) {
                                _dragging = true;
                              }
                              if (n is ScrollEndNotification) {
                                _dragging = false;
                              }
                              return false;
                            },
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapUp: (TapUpDetails d) =>
                                  _handleTap(d.localPosition),
                              child: SingleChildScrollView(
                                controller: _scroll,
                                scrollDirection: Axis.horizontal,
                                physics: const ClampingScrollPhysics(),
                                child: AnimatedBuilder(
                                  animation: _growth!,
                                  builder: (BuildContext context, Widget? _) {
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        SizedBox(
                                          width: _contentWidth,
                                          height: _barsH,
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: <Widget>[
                                              for (
                                                int i = 0;
                                                i < widget.points.length;
                                                i++
                                              )
                                                _bar(i, max),
                                            ],
                                          ),
                                        ),
                                        SizedBox(
                                          width: _contentWidth,
                                          height: 16,
                                          child: Row(
                                            children: <Widget>[
                                              for (
                                                int i = 0;
                                                i < widget.points.length;
                                                i++
                                              )
                                                Container(
                                                  width: _barW,
                                                  margin: EdgeInsets.only(
                                                    right:
                                                        i ==
                                                            widget
                                                                    .points
                                                                    .length -
                                                                1
                                                        ? 0
                                                        : _gap,
                                                  ),
                                                  child: Text(
                                                    _axisLabel(i),
                                                    textAlign: TextAlign.center,
                                                    maxLines: 1,
                                                    style: V2Type.xAxis11.style(
                                                      color: V2Color.text3,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (tip != null)
                Positioned(
                  top: _tipTop(max),
                  left: _tipLeft(tip, cardWidth, offset),
                  child: _TipBubble(text: tip, clamped: _tipClamped(max)),
                ),
            ],
          );
        },
      ),
    );
  }

  void _initOffset() {
    if (_didInitOffset || widget.link == null || !_scroll!.hasClients) return;
    _didInitOffset = true;
    // Swift initOffsetIfNeeded(): start at the far right (newest days first).
    // Deferred to a post-frame callback: notifying the link during build would
    // call setState() on the sibling chart mid-build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll!.hasClients) {
        _scroll!.jumpTo(_maxOffset);
      }
    });
  }

  String _axisLabel(int i) {
    if (!_isD30) return widget.points[i].label;
    final int step = math.max(1, (widget.points.length / 10).round());
    if (i % step != 0 || i.toDouble() >= widget.points.length - step / 2) {
      return '';
    }
    return widget.points[i].label;
  }

  Widget _bar(int i, double max) {
    final V2BarPoint p = widget.points[i];
    final double? total = p.total;
    final double target = _barHeight(p.total, max);
    final double g = _growthFor(i);
    final double h = target * g;
    final bool selected = _selection == i && total != null;
    final List<Color> colors = widget.tone == V2BarTone.mileage
        ? const <Color>[V2Color.barMileageTop, V2Color.barMileageBottom]
        : const <Color>[V2Color.barDynTop, V2Color.barDynBottom];

    return Padding(
      padding: EdgeInsets.only(right: i == widget.points.length - 1 ? 0 : _gap),
      child: Semantics(
        label:
            '${p.label} ${total == null ? '无数据' : '${_valueLabel(total)} ${widget.unit}'}',
        child: SizedBox(
          width: _barW,
          height: _barsH,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: <Widget>[
              // 7-day value label above the bar (30-day uses the tooltip).
              if (!_isD30)
                Positioned(
                  bottom: h + 4,
                  child: Opacity(
                    opacity: g,
                    child: Text(
                      total == null ? '--' : _valueLabel(total),
                      style: V2Type.axis10.style(
                        color: V2Color.text3,
                        tabular: true,
                      ),
                    ),
                  ),
                ),
              Positioned(
                bottom: 0,
                child: ClipRRect(
                  key: ValueKey<String>('v2-linked-bar-body-$i'),
                  borderRadius: const BorderRadius.all(
                    Radius.circular(V2Metrics.barRadius),
                  ),
                  child: p.total == null
                      ? _placeholder(h)
                      : _barBody(p, h, colors),
                ),
              ),
              if (selected)
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 0),
                    child: IgnorePointer(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          width: _barW + 4,
                          height: target + 4,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              V2Metrics.barRadius + 2,
                            ),
                            border: Border.all(
                              color: V2Color.accent.withValues(alpha: 0.50),
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder(double h) => Container(
    width: _barW,
    height: math.max(1, h),
    decoration: BoxDecoration(
      color: V2Color.placeholderFill,
      borderRadius: const BorderRadius.all(
        Radius.circular(V2Metrics.barRadius),
      ),
      border: Border.all(color: V2Color.placeholderStroke),
    ),
  );

  /// Swift splitBody: static on top, dynamic below, clipped to the animated
  /// outer height (otherwise the split bar jumps to full height immediately).
  Widget _barBody(V2BarPoint p, double h, List<Color> colors) {
    if (p.stacked <= 0) {
      return Container(
        width: _barW,
        height: math.max(1, h),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ),
        ),
      );
    }
    final double total = p.total!;
    double hs = (p.stacked / total * h).roundToDouble();
    hs = hs.clamp(2.0, math.max(2, h - 1)).toDouble();
    final double hd = h - hs;
    return SizedBox(
      width: _barW,
      height: math.max(1, h),
      child: Column(
        children: <Widget>[
          Container(
            width: _barW,
            height: hs,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[V2Color.barStatTop, V2Color.barStatBottom],
              ),
            ),
          ),
          Container(
            width: _barW,
            height: math.max(0, hd),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[V2Color.barDynTop, V2Color.barDynBottom],
              ),
            ),
          ),
        ],
      ),
    );
  }

  double _rawTipTop(double max) {
    final int i = _selection;
    if (i < 0 || i >= widget.points.length) return 0;
    final double h = _barHeight(widget.points[i].total, max);
    const double rowTop = V2Metrics.cardPadding + 20 + 8;
    final double bodyTop = rowTop + (_barsH - h);
    return bodyTop - _tipHeight - 8;
  }

  bool _tipClamped(double max) =>
      _rawTipTop(max) < V2Metrics.cardPadding + 20 + 6;

  double _tipTop(double max) =>
      _tipClamped(max) ? V2Metrics.cardPadding + 20 + 6 : _rawTipTop(max);

  double _tipLeft(String tip, double cardWidth, double offset) {
    final TextPainter tp = TextPainter(
      text: TextSpan(text: tip, style: V2Type.tip11.style()),
      textDirection: TextDirection.ltr,
    )..layout();
    final double tw = tp.width.ceilToDouble() + 18;
    final double plotOriginX = V2Metrics.cardPadding + _yAxisW + _rowGap;
    final double barCenter =
        plotOriginX + _selection * _pitch + _barW / 2 - offset;
    return math.min(
      math.max(8, barCenter - tw / 2),
      math.max(8, cardWidth - tw - 8),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Text('动态', style: V2Type.legLabel.style(color: V2Color.text3)),
      const SizedBox(width: 5),
      _chip(<Color>[V2Color.barDynTop, V2Color.barDynBottom]),
      const SizedBox(width: 6),
      Text('静态', style: V2Type.legLabel.style(color: V2Color.text3)),
      const SizedBox(width: 5),
      _chip(<Color>[V2Color.barStatTop, V2Color.barStatBottom]),
    ],
  );

  Widget _chip(List<Color> colors) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(2),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      ),
    ),
  );
}

class _TipBubble extends StatelessWidget {
  const _TipBubble({required this.text, required this.clamped});

  final String text;
  final bool clamped;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: V2Color.tipBackground,
        borderRadius: BorderRadius.circular(9),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0x330F1729),
            blurRadius: 8,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (!clamped)
            Transform.rotate(
              angle: math.pi / 4,
              child: Container(
                width: 7,
                height: 7,
                color: V2Color.tipBackground,
              ),
            ),
          if (!clamped) const SizedBox(width: 2),
          Text(text, style: V2Type.tip11.style(color: Colors.white)),
        ],
      ),
    ),
  );
}

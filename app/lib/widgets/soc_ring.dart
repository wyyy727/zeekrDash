// SOC ring — CustomPainter port of index-v2.html v2Ring (lines 4346-4370)
// with the animation/state branches of ZeekrDash/Core/Components/SOCRing.swift.
//
// Geometry: P0.5 kept the 390×844 spike's 100pt ring with an 8pt stroke; Swift's
// production default is 160/12 and scales the centre type by size/100. Callers
// can pass size/lineWidth explicitly; the gradient is FIXED (v2 does not
// re-colour the ring by charge level) — #7CE8B5 → #7EDCEE → #B9A5FF,
// bottom-left → top-right, clockwise from 12 o'clock.
// Missing value renders "--", never a misleading 0%.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';
import 'count_up.dart';
import 'page_activation.dart';

class V2SocRing extends StatefulWidget {
  const V2SocRing({
    super.key,
    required this.value,
    this.size = 100,
    this.strokeWidth = 8,
    this.isCharging = false,
  });

  /// State of charge in percent, 0..100. `null` / NaN / infinite → "--".
  final double? value;
  final double size;
  final double strokeWidth;
  final bool isCharging;

  @override
  State<V2SocRing> createState() => _V2SocRingState();
}

class _V2SocRingState extends State<V2SocRing> with TickerProviderStateMixin {
  // Swift: charging breathe .easeInOut(1.4).repeatForever(autoreverses: true);
  // low pulse .easeInOut(1.6).repeatForever(autoreverses: true).
  static const Duration _breatheDuration = Duration(milliseconds: 1400);
  static const Duration _lowPulseDuration = Duration(milliseconds: 1600);
  static const Duration _progressDuration = Duration(milliseconds: 600);

  AnimationController? _breathe;
  AnimationController? _lowPulse;

  double? get _clamped {
    final double? raw = widget.value;
    if (raw == null || !raw.isFinite) return null;
    return raw.clamp(0, 100).toDouble();
  }

  bool get _isLow {
    final double? v = _clamped;
    return v != null && v < 30 && !widget.isCharging;
  }

  bool get _isMid {
    final double? v = _clamped;
    return v != null && v >= 30 && v < 50 && !widget.isCharging;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduce = V2MotionPolicy.of(context).animationsDisabled;
    _sync(reduce);
  }

  @override
  void didUpdateWidget(covariant V2SocRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool reduce = V2MotionPolicy.of(context).animationsDisabled;
    _sync(reduce);
  }

  void _sync(bool reduce) {
    final bool wantBreathe = widget.isCharging && !reduce;
    final bool wantPulse = _isLow && !reduce;
    if (wantBreathe) {
      _breathe ??= AnimationController(vsync: this, duration: _breatheDuration);
      if (!_breathe!.isAnimating) _breathe!.repeat(reverse: true);
    } else {
      _breathe?.stop();
    }
    if (wantPulse) {
      _lowPulse ??= AnimationController(
        vsync: this,
        duration: _lowPulseDuration,
      );
      if (!_lowPulse!.isAnimating) _lowPulse!.repeat(reverse: true);
    } else {
      _lowPulse?.stop();
    }
  }

  @override
  void dispose() {
    _breathe?.dispose();
    _lowPulse?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double? clamped = _clamped;
    final bool reduce = V2MotionPolicy.of(context).animationsDisabled;
    final double scale = widget.size / 100;
    final String semantics = clamped == null
        ? '电量未读到'
        : '电量 ${clamped.round()} 百分比'
              '${widget.isCharging ? '，正在充电' : (_isLow ? '，电量偏低' : '')}';

    return Semantics(
      label: semantics,
      excludeSemantics: true,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: Listenable.merge(
            <Listenable?>[_breathe, _lowPulse].whereType<Listenable>().toList(),
          ),
          builder: (BuildContext context, Widget? _) {
            final double breathe = _breathe?.value ?? 0;
            final double pulse = _lowPulse?.value ?? 0;
            final double ringOpacity = widget.isCharging
                ? 1 - 0.28 * breathe
                : (_isLow && !reduce ? 1 - 0.45 * pulse : 1);
            final double ringScale = _isLow && !reduce ? 1 + 0.035 * pulse : 1;
            final double textOpacity = _isLow && !reduce ? 1 - 0.32 * pulse : 1;

            return Stack(
              alignment: Alignment.center,
              children: <Widget>[
                Positioned.fill(
                  child: Opacity(
                    opacity: ringOpacity,
                    child: Transform.scale(
                      scale: ringScale,
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey<int>(
                          V2PageActivationScope.of(context),
                        ),
                        tween: Tween<double>(begin: 0, end: clamped ?? 0),
                        duration: reduce ? Duration.zero : _progressDuration,
                        curve: Curves.easeOut,
                        builder:
                            (BuildContext context, double animated, Widget? _) {
                              return CustomPaint(
                                painter: _SocRingPainter(
                                  value: animated,
                                  strokeWidth: widget.strokeWidth,
                                  glowRadius: _isLow ? 7 : (_isMid ? 5 : 0),
                                  glowColor: _isLow
                                      ? V2Color.bad.withValues(alpha: 0.55)
                                      : (_isMid
                                            ? V2Color.warn.withValues(
                                                alpha: 0.42,
                                              )
                                            : Colors.transparent),
                                ),
                              );
                            },
                      ),
                    ),
                  ),
                ),
                Opacity(
                  opacity: textOpacity,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      clamped == null
                          ? Text(
                              '--',
                              style: V2Type.hero26
                                  .scaled(scale)
                                  .style(color: V2Color.text1, tabular: true),
                            )
                          : V2CountUpText(
                              value: clamped.roundToDouble(),
                              decimals: 0,
                              suffix: '%',
                              spec: V2Type.hero26.scaled(scale),
                            ),
                      if (widget.isCharging)
                        Text(
                          '充电中',
                          style: V2Type.label11
                              .scaled(scale)
                              .style(color: V2Color.info),
                        ),
                    ],
                  ),
                ),
                // Swift: low-battery capsule, .spring(response: .35, damping: .6).
                // Under reduceMotion it appears statically (no pulse, no spring).
                if (_isLow)
                  Positioned(
                    bottom: -7,
                    child: _LowBatteryTag(animate: !reduce),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _LowBatteryTag extends StatelessWidget {
  const _LowBatteryTag({required this.animate});

  final bool animate;

  @override
  Widget build(BuildContext context) {
    final Widget tag = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
      decoration: BoxDecoration(
        color: V2Color.bad,
        borderRadius: BorderRadius.circular(10),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: V2Color.bad.withValues(alpha: 0.6),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text('电量偏低', style: V2Type.alert10.style(color: Colors.white)),
    );
    if (!animate) return tag;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.8, end: 1),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutBack,
      builder: (BuildContext context, double v, Widget? child) =>
          Transform.scale(
            scale: v,
            child: Opacity(opacity: v, child: child),
          ),
      child: tag,
    );
  }
}

class _SocRingPainter extends CustomPainter {
  const _SocRingPainter({
    required this.value,
    required this.strokeWidth,
    required this.glowRadius,
    required this.glowColor,
  });

  final double value;
  final double strokeWidth;
  final double glowRadius;
  final Color glowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final Paint track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = V2Color.ringTrack
      ..isAntiAlias = true;
    canvas.drawCircle(center, radius, track);

    if (value <= 0) return;

    final Rect arcBounds = Rect.fromCircle(center: center, radius: radius);
    final Paint progress = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true
      ..shader = const LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        colors: <Color>[
          V2Color.socRingGreen,
          V2Color.socRingCyan,
          V2Color.socRingViolet,
        ],
        stops: <double>[0.0, 0.5, 1.0],
      ).createShader(arcBounds);

    const double startAngle = -math.pi / 2; // 12 o'clock
    final double sweepAngle = 2 * math.pi * value / 100;

    // 光晕跟随已充电的那段弧（Swift: `.trim().stroke(...).shadow(...)`），
    // 不能整圈发光——否则未充到的那一圈轨道也会被染成告警色，看起来
    // 像圆环颜色变了（30–50% 时整圈发棕黄就是这个原因）。
    if (glowRadius > 0) {
      canvas.drawArc(
        arcBounds,
        startAngle,
        sweepAngle,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round
          ..color = glowColor
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowRadius * 0.55)
          ..isAntiAlias = true,
      );
    }

    canvas.drawArc(arcBounds, startAngle, sweepAngle, false, progress);
  }

  @override
  bool shouldRepaint(covariant _SocRingPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.glowRadius != glowRadius ||
      oldDelegate.glowColor != glowColor;
}

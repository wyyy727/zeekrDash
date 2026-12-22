// SOC ring — CustomPainter port of index-v2.html v2Ring (lines 4346-4370).
//
// Geometry: outer size 100, stroke 8, radius (100-8)/2 = 46, round caps.
// Track: #1B2233 @ .05. Progress gradient runs bottom-left → top-right through
// #7CE8B5 (0%) → #7EDCEE (50%) → #B9A5FF (100%), drawn clockwise from 12 o'clock.
// Missing value renders "--", never a misleading 0%.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

class V2SocRing extends StatelessWidget {
  const V2SocRing({
    super.key,
    required this.value,
    this.size = 100,
    this.strokeWidth = 8,
  });

  /// State of charge in percent, 0..100. `null` / NaN / infinite → "--".
  final double? value;
  final double size;
  final double strokeWidth;

  double? get _clampedValue {
    final double? raw = value;
    if (raw == null || !raw.isFinite) return null;
    return raw.clamp(0, 100).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final double? clamped = _clampedValue;
    final String label = clamped == null ? '--' : '${clamped.round()}%';
    return Semantics(
      label: clamped == null ? '电量未知' : '电量 ${clamped.round()}%',
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Positioned.fill(
              child: CustomPaint(
                painter: _SocRingPainter(
                  value: clamped,
                  strokeWidth: strokeWidth,
                ),
              ),
            ),
            Text(
              label,
              style: V2Type.hero26.style(color: V2Color.text1, tabular: true),
              maxLines: 1,
              softWrap: false,
            ),
          ],
        ),
      ),
    );
  }
}

class _SocRingPainter extends CustomPainter {
  const _SocRingPainter({required this.value, required this.strokeWidth});

  final double? value;
  final double strokeWidth;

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

    final double? pct = value;
    if (pct == null || pct <= 0) return;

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
    final double sweepAngle = 2 * math.pi * pct / 100;
    canvas.drawArc(arcBounds, startAngle, sweepAngle, false, progress);
  }

  @override
  bool shouldRepaint(covariant _SocRingPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.strokeWidth != strokeWidth;
}

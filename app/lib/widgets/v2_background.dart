// V2 screen background — 180deg three-stop gradient + two top-left-anchored
// radial auras. Port of GlassSurface.swift's V2Background and
// index-v2.html `.screen::before/::after`.
//
// Aura geometry is intentionally a circle whose RADIUS equals the blob's side
// length and whose CENTER is the blob's top-left corner. This is the HTML/SVG
// design semantics; do not "fix" it to center-in-box with radius half-side.

import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

class V2Background extends StatelessWidget {
  const V2Background({super.key});

  @override
  Widget build(BuildContext context) {
    return const Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(painter: _V2BackgroundPainter()),
        ),
      ),
    );
  }
}

class _V2BackgroundPainter extends CustomPainter {
  const _V2BackgroundPainter();

  static const double _violetSize = 300;
  static const double _violetLeft = 170;
  static const double _violetTop = -70;

  static const double _cyanSize = 260;
  static const double _cyanLeft = -90;
  static const double _cyanTop = 540;

  /// Below this width iOS falls back to absolute design offsets rather than
  /// scaling the violet blob's x position. See V2Background.swift comments.
  static const double _auraRatioMinWidth = 260;

  static double _scaleX(double width, double designX) {
    if (width < _auraRatioMinWidth) return designX;
    return width * (designX / V2Metrics.designWidth);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final Rect bounds = Offset.zero & size;

    // Base: #F7F8FC 0% → #EEF2FA 50% → #E8EEF7 100%.
    final Paint basePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[V2Color.bgTop, V2Color.bgMiddle, V2Color.bgBottom],
        stops: <double>[0.0, 0.5, 1.0],
      ).createShader(bounds);
    canvas.drawRect(bounds, basePaint);

    // Violet blob: element box 300×300 placed at (170 * width/390, -70),
    // border-radius 50% clips it to a circle, while the radial gradient itself
    // is centered at the box's top-left and has radius 300. Without the clip
    // the 300-radius gradient circle floods the whole screen with violet.
    final Rect violetBox = Rect.fromLTWH(
      _scaleX(size.width, _violetLeft),
      _violetTop,
      _violetSize,
      _violetSize,
    );
    final Paint violetPaint = Paint()
      ..shader = ui.Gradient.radial(
        violetBox.topLeft,
        _violetSize,
        const <Color>[
          Color(0x66C4B5FD),
          Color(0x2EC4B5FD),
          Color(0x0AC4B5FD),
          Color(0x00C4B5FD),
        ],
        const <double>[0.0, 0.55, 0.80, 1.0],
      );
    canvas.save();
    canvas.clipPath(Path()..addOval(violetBox));
    canvas.drawRect(violetBox, violetPaint);
    canvas.restore();

    // Cyan blob: 260×260 box at (-90 * width/390, 540), clipped to a circle.
    // Gradient center = box top-left, radius 260; stops .35 / .157 / .035 / 0.
    final Rect cyanBox = Rect.fromLTWH(
      _scaleX(size.width, _cyanLeft),
      _cyanTop,
      _cyanSize,
      _cyanSize,
    );
    final Paint cyanPaint = Paint()
      ..shader = ui.Gradient.radial(
        cyanBox.topLeft,
        _cyanSize,
        const <Color>[
          Color(0x59A5E8F5), // .35
          Color(0x28A5E8F5), // .157
          Color(0x09A5E8F5), // .035
          Color(0x00A5E8F5),
        ],
        const <double>[0.0, 0.55, 0.80, 1.0],
      );
    canvas.save();
    canvas.clipPath(Path()..addOval(cyanBox));
    canvas.drawRect(cyanBox, cyanPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _V2BackgroundPainter oldDelegate) => false;
}

// Faux-glass content card (no real-time backdrop blur).
//
// GlassSurface.swift explains the trade-off: content cards deliberately skip
// live blur because dozens of backdrop-filters tank scrolling; they use a
// static translucent fill, calibrated cold-blue stroke, shadow and an inner
// top highlight instead. Real blur is reserved for overlays (bottom bar).

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

class V2GlassCard extends StatelessWidget {
  const V2GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(V2Metrics.cardPadding),
    this.radius = V2Metrics.cardRadius,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final BorderRadius borderRadius = BorderRadius.circular(radius);
    // Flutter's BoxShadow paints its blurred shape *underneath the whole
    // container*, so a translucent fill gets darkened by its own shadow
    // (CSS clips outer box-shadow to outside the border-box). Paint the outer
    // shadow ourselves, clipped to the area outside the card, then put the
    // translucent fill + white border on top. This is what makes the faux
    // glass read as bright/near-white like `.v2-card` in the HTML reference.
    return CustomPaint(
      painter: _CardOuterShadowPainter(radius: radius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: V2Color.glassFill,
          borderRadius: borderRadius,
          border: Border.all(color: V2Color.cardStroke, width: 1),
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: <Widget>[
              // CSS border-box parity: the 1px border paints inside the
              // border-box; padding is the inset from the outer edge to the
              // content (16px). Flutter DecoratedBox draws the border over the
              // padding, so add 1px to keep the HTML content box width (324).
              Padding(
                padding: padding.add(const EdgeInsets.all(1)),
                child: child,
              ),
              // CSS `inset 0 1px 2px rgba(255,255,255,.60)` approximation:
              // a 2px white stroke shifted down 1px, clipped to the card so the
              // top edge keeps its soft shine and the bottom is cut away.
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _CardInnerHighlightPainter(radius: radius),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Calibrated outer shadow (`V2Color.cardShadow`, 0 8px 24px), painted only
/// outside the card's rounded rect so it never tints the translucent glass
/// fill.
class _CardOuterShadowPainter extends CustomPainter {
  const _CardOuterShadowPainter({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final RRect card = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    // Generous bounds so the blurred shadow can spread outside the widget.
    final Rect outer = Rect.fromLTWH(
      -120,
      -120,
      size.width + 240,
      size.height + 240,
    );
    final Path outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(outer)
      ..addRRect(card);
    final Paint shadowPaint = Paint()
      ..color = V2Color.cardShadow
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        // Same radius→sigma conversion Flutter uses for BoxShadow to keep
        // the CSS blur radius visually identical.
        V2Metrics.cardShadowBlur * 0.57735 + 0.5,
      );
    canvas.save();
    canvas.clipPath(outside);
    canvas.drawRRect(
      card.shift(const Offset(0, V2Metrics.cardShadowOffsetY)),
      shadowPaint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CardOuterShadowPainter oldDelegate) =>
      oldDelegate.radius != radius;
}

class _CardInnerHighlightPainter extends CustomPainter {
  const _CardInnerHighlightPainter({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final RRect card = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.save();
    canvas.clipRRect(card);
    final Paint highlight = Paint()
      ..color = V2Color.glassHighlight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(card.shift(const Offset(0, 1)), highlight);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CardInnerHighlightPainter oldDelegate) =>
      oldDelegate.radius != radius;
}

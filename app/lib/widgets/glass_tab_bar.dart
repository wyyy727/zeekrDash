// Bottom tab bar — the ONE genuinely blurred glass overlay of the Spike.
//
// index-v2.html `.tabbar-inner`: 348×62 pill (390 screen - 21 px side insets),
// radius 36, gradient white .55 → .26, backdrop-filter blur(28px) saturate(180%),
// 1.5px white .95 border, two outer shadows and layered inner highlights.
// Real BackdropFilter is used ONLY here; content cards stay faux glass.

import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'v2_icon.dart';

@immutable
class V2TabDestination {
  const V2TabDestination({
    required this.id,
    required this.label,
    required this.iconAsset,
  });

  final String id;
  final String label;
  final String iconAsset;
}

abstract final class V2Tabs {
  static const V2TabDestination dashboard = V2TabDestination(
    id: 'dash',
    label: '车况',
    iconAsset: V2Icons.tabDashboard,
  );
  static const V2TabDestination trips = V2TabDestination(
    id: 'trips',
    label: '行程',
    iconAsset: V2Icons.tabTrips,
  );
  static const V2TabDestination charging = V2TabDestination(
    id: 'charges',
    label: '充电',
    iconAsset: V2Icons.tabCharging,
  );
  static const V2TabDestination controls = V2TabDestination(
    id: 'ctrl',
    label: '车控',
    iconAsset: V2Icons.tabControls,
  );
  static const V2TabDestination settings = V2TabDestination(
    id: 'settings',
    label: '设置',
    iconAsset: V2Icons.tabSettings,
  );

  static const List<V2TabDestination> all = <V2TabDestination>[
    dashboard,
    trips,
    charging,
    controls,
    settings,
  ];
}

class V2TabBar extends StatelessWidget {
  const V2TabBar({
    super.key,
    this.selectedIndex = 0,
    this.onSelected,
    this.destinations = V2Tabs.all,
  });

  final int selectedIndex;

  /// Index tapped by the user. `null` = visual-only Spike bar (nothing is
  /// wired to pages yet, so tapping must not pretend to navigate).
  final ValueChanged<int>? onSelected;
  final List<V2TabDestination> destinations;

  /// Spike measurement switch only: build with
  /// `--dart-define=V2_DISABLE_BACKDROP=true` to measure the cost of the one
  /// real backdrop blur against the same UI rendered as static faux glass.
  /// The default release build keeps the real blur enabled.
  static const bool _disableBackdrop = bool.fromEnvironment(
    'V2_DISABLE_BACKDROP',
  );

  /// Saturation matrix for CSS saturate(180%).
  static const List<double> _saturate180 = <double>[
    1.6296,
    -0.5720,
    -0.0576,
    0,
    0,
    -0.1704,
    1.2280,
    -0.0576,
    0,
    0,
    -0.1704,
    -0.5720,
    1.7424,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];

  @override
  Widget build(BuildContext context) {
    final BorderRadius pillRadius = BorderRadius.circular(
      V2Metrics.tabBarRadius,
    );
    final ui.ImageFilter glassFilter = ui.ImageFilter.compose(
      outer: ui.ColorFilter.matrix(_saturate180),
      inner: ui.ImageFilter.blur(
        sigmaX: V2Metrics.tabBarBlurSigma,
        sigmaY: V2Metrics.tabBarBlurSigma,
      ),
    );
    final Widget glassContent = DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[V2Color.tabBarTop, V2Color.tabBarBottom],
        ),
      ),
      child: CustomPaint(
        painter: const _TabBarInnerGlossPainter(),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (int i = 0; i < destinations.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: V2Metrics.tabItemGap),
                _V2TabButton(
                  key: ValueKey<String>('v2-tab-${destinations[i].id}'),
                  destination: destinations[i],
                  active: i == selectedIndex,
                  onTap: onSelected == null ? null : () => onSelected!(i),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return SizedBox(
      height: V2Metrics.tabBarHeight,
      child: CustomPaint(
        // CSS box-shadow is outside the border-box and is NOT part of the
        // element's own backdrop. Flutter's BoxShadow would sit behind the
        // BackdropFilter and get blurred into the fill (making the pill muddy),
        // so paint the two outer shadows ourselves, clipped to outside the pill.
        painter: const _TabBarOuterShadowPainter(),
        child: Container(
          foregroundDecoration: BoxDecoration(
            borderRadius: pillRadius,
            border: Border.all(
              color: V2Color.tabBarBorder,
              width: V2Metrics.tabBarBorderWidth,
            ),
          ),
          child: ClipRRect(
            borderRadius: pillRadius,
            clipBehavior: Clip.antiAlias,
            child: _disableBackdrop
                ? glassContent
                : BackdropFilter(filter: glassFilter, child: glassContent),
          ),
        ),
      ),
    );
  }
}

/// `.tabbar-inner` outer shadows:
///   `0 2px 5px rgba(74,87,120,.09), 0 16px 38px rgba(74,87,120,.24)`
/// painted only outside the pill so they never feed the backdrop filter.
class _TabBarOuterShadowPainter extends CustomPainter {
  const _TabBarOuterShadowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final RRect pill = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(V2Metrics.tabBarRadius),
    );
    final Rect outer = Rect.fromLTWH(
      -120,
      -120,
      size.width + 240,
      size.height + 240,
    );
    final Path outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(outer)
      ..addRRect(pill);
    canvas.save();
    canvas.clipPath(outside);
    for (final BoxShadow shadow in const <BoxShadow>[
      BoxShadow(
        color: V2Color.tabBarShadowA,
        offset: Offset(0, 2),
        blurRadius: 5,
      ),
      BoxShadow(
        color: V2Color.tabBarShadowB,
        offset: Offset(0, 16),
        blurRadius: 38,
      ),
    ]) {
      final Paint paint = Paint()
        ..color = shadow.color
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          shadow.blurRadius * 0.57735 + 0.5,
        );
      canvas.drawRRect(pill.shift(shadow.offset), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TabBarOuterShadowPainter oldDelegate) => false;
}

class _V2TabButton extends StatefulWidget {
  const _V2TabButton({
    super.key,
    required this.destination,
    required this.active,
    required this.onTap,
  });

  final V2TabDestination destination;
  final bool active;
  final VoidCallback? onTap;

  @override
  State<_V2TabButton> createState() => _V2TabButtonState();
}

class _V2TabButtonState extends State<_V2TabButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || widget.onTap == null) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final Color color = widget.active ? V2Color.accent : V2Color.text2;
    return Semantics(
      button: true,
      selected: widget.active,
      label: widget.destination.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: widget.onTap == null ? null : (_) => _setPressed(true),
        onTapUp: widget.onTap == null ? null : (_) => _setPressed(false),
        onTapCancel: widget.onTap == null ? null : () => _setPressed(false),
        child: SizedBox(
          width: V2Metrics.tabItemWidth,
          height: V2Metrics.tabItemHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AnimatedScale(
                  scale: _pressed ? V2Motion.tabPressedScale : 1.0,
                  duration: V2Motion.tabPress,
                  curve: Curves.easeOut,
                  child: V2Icon(
                    widget.destination.iconAsset,
                    size: V2Metrics.tabIconSize,
                    color: color,
                  ),
                ),
                const SizedBox(height: 4),
                // `.tab.on` keeps weight 500; only the colour changes to accent.
                Text(
                  widget.destination.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: V2Type.label11.style(color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabBarInnerGlossPainter extends CustomPainter {
  const _TabBarInnerGlossPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    // Approximation of the three CSS inset shadows (Flutter BoxDecoration has
    // no inset shadows). Painted behind the tab items, clipped to the pill:
    //   inset 0 1px 2px 1px white .90  (A)
    //   inset 0 7px 16px 0 white .45   (B)
    //   inset 0 -2px 3px 0 #4A5778 .12 (dark bottom)
    // A & B make the upper half milkier; the bottom gets a faint cool shade.
    final Paint topGlow = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0x73FFFFFF), // white .45 top sheen
          Color(0x00FFFFFF), // fade out by ~42% height
          Color(0x00FFFFFF),
          Color(0x1F4A5778), // cool shade at the bottom edge
        ],
        stops: <double>[0.0, 0.42, 0.84, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, topGlow);

    // Crisp inner top rim: inset A's 1px/2px white .90 line.
    final Paint rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = V2Color.tabBarInsetA;
    final RRect rrect = RRect.fromRectAndRadius(
      rect.deflate(0.75),
      Radius.circular(V2Metrics.tabBarRadius),
    );
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(V2Metrics.tabBarRadius)),
    );
    canvas.drawRRect(rrect, rim);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TabBarInnerGlossPainter oldDelegate) => false;
}

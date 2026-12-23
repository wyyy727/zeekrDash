// P3 glass policy — one place to decide "real blur or faux glass".
//
// GlassSurface.swift / index-v2.html split the world in two:
//   * Content cards = static translucent fill + cold-blue stroke + highlight,
//     NO live blur (dozens of backdrop-filters tank scrolling).
//   * Floating overlays (bottom bar, sheets, month capsule, alert scrim) =
//     one BackdropFilter with CSS-equivalent `blur(28px) saturate(180%)`.
// The compile-time switch V2_DISABLE_BACKDROP (introduced by the P0.5 Spike
// for frame-time measurement) remains the global escape hatch; every new
// overlay goes through [V2GlassOverlay] so the switch applies uniformly.
// At runtime the same policy also honours MediaQuery.disableAnimations
// (reduce motion / accessibility), so blur is never the only path.

import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

abstract final class V2GlassPolicy {
  /// `--dart-define=V2_DISABLE_BACKDROP=true` disables every real blur and
  /// falls back to the static faux-glass gradient. Default: real blur on.
  static const bool disableBackdrop = bool.fromEnvironment(
    'V2_DISABLE_BACKDROP',
  );

  static bool get realBlurEnabled => !disableBackdrop;

  /// Whether real backdrop blur should be used for [context].
  ///
  /// One decision point for every overlay (bottom bar, sheets, V2GlassOverlay):
  /// either the compile-time escape hatch is on, or the platform asks for
  /// reduced motion/animations at runtime — then we fall back to faux glass.
  static bool realBlurEnabledFor(BuildContext context) =>
      realBlurEnabled &&
      !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  /// CSS saturate(180%) colour matrix, identical to the bottom bar's.
  static const List<double> saturate180 = <double>[
    1.6296, -0.5720, -0.0576, 0, 0, //
    -0.1704, 1.2280, -0.0576, 0, 0, //
    -0.1704, -0.5720, 1.7424, 0, 0, //
    0, 0, 0, 1, 0,
  ];

  /// CSS `backdrop-filter: blur(28px) saturate(180%)`.
  static ui.ImageFilter get backdropFilter => ui.ImageFilter.compose(
    outer: ui.ColorFilter.matrix(saturate180),
    inner: ui.ImageFilter.blur(
      sigmaX: V2Metrics.tabBarBlurSigma,
      sigmaY: V2Metrics.tabBarBlurSigma,
    ),
  );

  /// Static fallback gradient used by every overlay when blur is disabled.
  static const LinearGradient overlayFallback = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[V2Color.tabBarTop, V2Color.tabBarBottom],
  );
}

/// A floating glass overlay: real backdrop blur by default, static gradient
/// under `V2_DISABLE_BACKDROP`. [decoration] paints on top of the filtered
/// backdrop; [borderRadius] clips both.
class V2GlassOverlay extends StatelessWidget {
  const V2GlassOverlay({
    super.key,
    required this.child,
    this.decoration,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(V2Metrics.tabBarRadius),
    ),
  });

  final Widget child;
  final BoxDecoration? decoration;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final bool realBlur = V2GlassPolicy.realBlurEnabledFor(context);
    final Widget surface = DecoratedBox(
      decoration:
          decoration ??
          const BoxDecoration(gradient: V2GlassPolicy.overlayFallback),
      child: child,
    );
    return ClipRRect(
      borderRadius: borderRadius,
      clipBehavior: Clip.antiAlias,
      child: realBlur
          ? BackdropFilter(filter: V2GlassPolicy.backdropFilter, child: surface)
          : surface,
    );
  }
}

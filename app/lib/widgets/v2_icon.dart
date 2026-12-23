// V2 icon system — the raw preview SVGs copied verbatim into assets/icons.
// The SVGs carry `fill="currentColor"` / `fill="none"`; Flutter cannot read CSS
// currentColor from the ambient theme, so V2Icon applies a srcIn colour filter
// to tint every opaque pixel while preserving the vector alpha mask.

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// Asset paths for the V2 icon catalogue.
///
/// P3 ships the full 63-icon `Icons.xcassets` set into `assets/icons/`, plus
/// `switch-track.svg` (a preview-only decorative asset). Icons that also exist
/// in `preview/icons/` keep the HTML `currentColor` variant (the visual truth
/// of `index-v2.html`); the remaining `ic-*` family comes straight from the
/// xcassets (`#000000` fills). [V2Icon] tints either form with `BlendMode.srcIn`.
abstract final class V2Icons {
  static const String tabDashboard = 'assets/icons/tab-dashboard.svg';
  static const String tabTrips = 'assets/icons/tab-trips.svg';
  static const String tabCharging = 'assets/icons/tab-charging.svg';
  static const String tabControls = 'assets/icons/tab-controls.svg';
  static const String tabSettings = 'assets/icons/tab-settings.svg';

  static const String ctrlChargeStart = 'assets/icons/ctrl-charge-start.svg';
  static const String ctrlLock = 'assets/icons/ctrl-lock.svg';
  static const String ctrlClimate = 'assets/icons/ctrl-climate.svg';
  static const String actionOcrScan = 'assets/icons/action-ocr-scan.svg';

  /// P0.5 representative specimens (kept for the Spike's contract tests).
  static const List<String> specimens = <String>[
    tabDashboard,
    tabTrips,
    tabCharging,
    tabControls,
    tabSettings,
    ctrlLock,
    ctrlClimate,
    actionOcrScan,
  ];

  /// Backwards-compatible alias: the Spike asserts this is the 8-specimen set.
  static const List<String> all = specimens;

  /// Full P3 catalogue: 63 xcassets icons + the preview-only switch track.
  /// `sprite.svg` is deliberately excluded — it is an HTML `<symbol>` sheet,
  /// not a standalone drawable icon.
  static const List<String> catalog = <String>[
    // Actions, avatar & chrome.
    'assets/icons/action-ocr-scan.svg',
    'assets/icons/avatar-mark.svg',
    'assets/icons/sheet-handle.svg',
    'assets/icons/status-signal-battery.svg',
    'assets/icons/switch-track.svg',
    // Bottom bar.
    'assets/icons/tab-charging.svg',
    'assets/icons/tab-controls.svg',
    'assets/icons/tab-dashboard.svg',
    'assets/icons/tab-settings.svg',
    'assets/icons/tab-trips.svg',
    // 28px control grid.
    'assets/icons/ctrl-charge-start.svg',
    'assets/icons/ctrl-climate.svg',
    'assets/icons/ctrl-defrost-front.svg',
    'assets/icons/ctrl-drive-mode.svg',
    'assets/icons/ctrl-find-car.svg',
    'assets/icons/ctrl-flash.svg',
    'assets/icons/ctrl-frunk.svg',
    'assets/icons/ctrl-home.svg',
    'assets/icons/ctrl-horn.svg',
    'assets/icons/ctrl-lock.svg',
    'assets/icons/ctrl-refresh.svg',
    'assets/icons/ctrl-seat-heat.svg',
    'assets/icons/ctrl-seat-vent.svg',
    'assets/icons/ctrl-sentry.svg',
    'assets/icons/ctrl-steering-heat.svg',
    'assets/icons/ctrl-sunroof.svg',
    'assets/icons/ctrl-trip-plan.svg',
    'assets/icons/ctrl-trunk.svg',
    'assets/icons/ctrl-window-close.svg',
    // 24px `ic-*` semantic family (xcassets only).
    'assets/icons/ic-battery.svg',
    'assets/icons/ic-bolt.svg',
    'assets/icons/ic-car.svg',
    'assets/icons/ic-car-lock.svg',
    'assets/icons/ic-car-unlock.svg',
    'assets/icons/ic-charge-port.svg',
    'assets/icons/ic-chart.svg',
    'assets/icons/ic-chart-bar.svg',
    'assets/icons/ic-check.svg',
    'assets/icons/ic-chevron.svg',
    'assets/icons/ic-clock.svg',
    'assets/icons/ic-defrost.svg',
    'assets/icons/ic-heat.svg',
    'assets/icons/ic-horn.svg',
    'assets/icons/ic-light.svg',
    'assets/icons/ic-lock.svg',
    'assets/icons/ic-money.svg',
    'assets/icons/ic-phone.svg',
    'assets/icons/ic-pin.svg',
    'assets/icons/ic-plug.svg',
    'assets/icons/ic-refresh.svg',
    'assets/icons/ic-route.svg',
    'assets/icons/ic-ruler.svg',
    'assets/icons/ic-scan.svg',
    'assets/icons/ic-seats.svg',
    'assets/icons/ic-shield.svg',
    'assets/icons/ic-snow.svg',
    'assets/icons/ic-sun.svg',
    'assets/icons/ic-sunshade.svg',
    'assets/icons/ic-thermo.svg',
    'assets/icons/ic-trunk.svg',
    'assets/icons/ic-unlock.svg',
    'assets/icons/ic-vent.svg',
    'assets/icons/ic-wheel-heat.svg',
    'assets/icons/ic-window.svg',
  ];

  /// AppIcon name → asset path. Accepts either a bare name (`ctrl-lock`) or a
  /// full asset path. Unknown names fail loudly instead of rendering nothing.
  static String byName(String name) {
    final String asset = name.startsWith('assets/icons/')
        ? name
        : 'assets/icons/$name.svg';
    if (!catalog.contains(asset)) {
      throw ArgumentError.value(name, 'name', 'Unknown V2 icon');
    }
    return asset;
  }

  /// Asset path → AppIcon name (without directory / extension).
  static String nameOf(String asset) =>
      asset.replaceFirst('assets/icons/', '').replaceFirst('.svg', '');
}

/// Renders one V2 SVG icon in the requested colour.
///
/// Bottom-bar icons are 24×24; control icons are authored on a 28×28 viewBox
/// and should be requested at 28 logical pixels to match their optical weight.
/// Non-square assets (`status-signal-battery` 44×11, `sheet-handle` 358×4,
/// `switch-track` 48×28) keep their aspect ratio via [BoxFit.contain] instead
/// of being stretched into a square.
class V2Icon extends StatelessWidget {
  const V2Icon(
    this.asset, {
    super.key,
    this.size = V2Metrics.tabIconSize,
    this.color = V2Color.text2,
    this.semanticsLabel,
    this.tint = true,
    this.fit = BoxFit.contain,
    this.width,
  });

  final String asset;
  final double size;
  final Color color;
  final String? semanticsLabel;
  final bool tint;
  final BoxFit fit;
  final double? width;

  /// Render in the asset's own colours (no `BlendMode.srcIn` tint).
  /// Needed by `avatar-mark`, whose `#FFFFFF` detail would otherwise be
  /// flattened to a single colour (iOS marks that imageset `original`).
  factory V2Icon.original(
    String asset, {
    Key? key,
    double size = V2Metrics.tabIconSize,
    String? semanticsLabel,
    BoxFit fit = BoxFit.contain,
    double? width,
  }) => V2Icon(
    asset,
    key: key,
    size: size,
    semanticsLabel: semanticsLabel,
    tint: false,
    fit: fit,
    width: width,
  );

  /// Construct from an AppIcon name using [V2Icons.byName].
  factory V2Icon.named(
    String name, {
    Key? key,
    double size = V2Metrics.tabIconSize,
    Color color = V2Color.text2,
    String? semanticsLabel,
    bool tint = true,
    BoxFit fit = BoxFit.contain,
    double? width,
  }) => V2Icon(
    V2Icons.byName(name),
    key: key,
    size: size,
    color: color,
    semanticsLabel: semanticsLabel,
    tint: tint,
    fit: fit,
    width: width,
  );

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      asset,
      width: width ?? size,
      height: size,
      fit: fit,
      colorFilter: tint ? ColorFilter.mode(color, BlendMode.srcIn) : null,
      semanticsLabel: semanticsLabel,
      excludeFromSemantics: semanticsLabel == null,
    );
  }
}

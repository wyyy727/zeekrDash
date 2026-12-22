// V2 icon system — the raw preview SVGs copied verbatim into assets/icons.
// The SVGs carry `fill="currentColor"` / `fill="none"`; Flutter cannot read CSS
// currentColor from the ambient theme, so V2Icon applies a srcIn colour filter
// to tint every opaque pixel while preserving the vector alpha mask.

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// Asset paths for the representative icon set shipped with the P0.5 Spike.
///
/// The five `tab*` icons are required by the bottom bar. The three extra
/// specimens (`ctrlLock`, `ctrlClimate`, `actionOcrScan`) validate the other
/// SVG geometries (28px control icons and the 24px OCR/action family) without
/// altering the dashboard layout.
abstract final class V2Icons {
  static const String tabDashboard = 'assets/icons/tab-dashboard.svg';
  static const String tabTrips = 'assets/icons/tab-trips.svg';
  static const String tabCharging = 'assets/icons/tab-charging.svg';
  static const String tabControls = 'assets/icons/tab-controls.svg';
  static const String tabSettings = 'assets/icons/tab-settings.svg';

  static const String ctrlLock = 'assets/icons/ctrl-lock.svg';
  static const String ctrlClimate = 'assets/icons/ctrl-climate.svg';
  static const String actionOcrScan = 'assets/icons/action-ocr-scan.svg';

  /// Every shipped specimen — used by tests to assert all assets resolve.
  static const List<String> all = <String>[
    tabDashboard,
    tabTrips,
    tabCharging,
    tabControls,
    tabSettings,
    ctrlLock,
    ctrlClimate,
    actionOcrScan,
  ];
}

/// Renders one V2 SVG icon in the requested colour.
///
/// Bottom-bar icons are 24×24; control icons are authored on a 28×28 viewBox
/// and should be requested at 28 logical pixels to match their optical weight.
class V2Icon extends StatelessWidget {
  const V2Icon(
    this.asset, {
    super.key,
    this.size = V2Metrics.tabIconSize,
    this.color = V2Color.text2,
    this.semanticsLabel,
  });

  final String asset;
  final double size;
  final Color color;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      semanticsLabel: semanticsLabel,
      excludeFromSemantics: semanticsLabel == null,
    );
  }
}

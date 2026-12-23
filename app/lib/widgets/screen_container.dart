// V2 screen container — Flutter port of SwiftUI's `ScreenContainer` and the
// index-v2.html `.wrap` / `.screen` screen skeleton.
//
// Layer order (bottom → top): V2Background (three-stop gradient + two auras,
// `.screen::before/::after` ↔ GlassSurface.swift `V2Background`), the SafeArea
// content column (network progress → top bar → 16px-padded content), and the
// floating bottom bar overlay (`.tabbar`).
//
// HTML truth: `.wrap { padding: 56px 16px 105px; }` gives 16px screen padding
// and 105px bottom clearance (V2Metrics.screenBottomClearance) so content
// never sits under the glass tab pill. `.v2-head` is absolutely positioned at
// top: -36px → V2Metrics.topBarHeight = 36. Swift's auras use
// `.allowsHitTesting(false)`, already ported as IgnorePointer in v2_background.

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'keyboard.dart';
import 'network_progress_bar.dart';
import 'v2_background.dart';

/// One V2 screen: gradient + auras, keyboard dismissal, safe area, chrome
/// (optional progress bar / top bar / floating bottom bar) and 16px content.
class V2ScreenContainer extends StatelessWidget {
  const V2ScreenContainer({
    super.key,
    required this.child,
    this.showProgress = false,
    this.topBar,
    this.bottomBar,
    this.progress,
  });

  final Widget child;

  /// Shows the 2px `V2NetworkProgressBar` above the top bar (NetworkProgressBar.swift).
  final bool showProgress;

  /// Top chrome, normally a [V2TopBar]-shaped 36px row (`.v2-head`).
  final Widget? topBar;

  /// Floating bottom overlay, e.g. `V2TabBar` (`.tabbar` / index-v2.html).
  final Widget? bottomBar;

  /// 0..1 for a determinate network bar; `null` = indeterminate sweep.
  /// Only used when [showProgress] is true.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    // KeyboardDismiss.swift: tapping outside a text field drops focus. Wrap the
    // whole screen Stack, not only the content, to keep the HTML gesture area.
    return V2KeyboardDismiss(
      child: Stack(
        children: <Widget>[
          // Non-positioned base child: guarantees the Stack fills its
          // constraints even though every layer below is positioned.
          const SizedBox.expand(),
          // V2Background is Positioned.fill + IgnorePointer, so the gradient
          // and both auras only paint and never intercept taps.
          const V2Background(),
          Positioned.fill(
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (showProgress) V2NetworkProgressBar(progress: progress),
                  // Dart null-aware element: `topBar` is only inserted when
                  // non-null (same for `bottomBar` in the overlay layer below).
                  ?topBar,
                  Expanded(
                    child: Padding(
                      // `.wrap` 16px horizontal + 105px bottom clearance when
                      // a floating bottom bar is present.
                      padding: const EdgeInsets.all(V2Metrics.screenPadding)
                          .add(
                            EdgeInsets.only(
                              bottom: bottomBar == null
                                  ? 0.0
                                  : V2Metrics.screenBottomClearance -
                                        V2Metrics.screenPadding,
                            ),
                          ),
                      child: child,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // `.tabbar`: floating glass pill with 21px side insets and 14px
          // bottom gap. The HTML deliberately does not add
          // env(safe-area-inset-bottom) here — the bar already overlaps the
          // home-indicator area.
          if (bottomBar != null)
            Positioned(
              left: V2Metrics.tabBarSideInset,
              right: V2Metrics.tabBarSideInset,
              bottom: V2Metrics.tabBarBottomGap,
              child: bottomBar!,
            ),
        ],
      ),
    );
  }
}

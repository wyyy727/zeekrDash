// P3 motion policy — the Flutter equivalent of iOS `accessibilityReduceMotion`.
//
// Every animated component asks [V2MotionPolicy] for its duration/curve before
// building an implicit or explicit animation. When the OS asks to reduce motion
// (`MediaQuery.disableAnimations`), durations collapse to zero and curves to
// linear, so state changes still happen but nothing tweens. Duration/curve
// constants live here (or in tokens.dart for the chart-derived ones) so no
// component invents its own magic numbers.

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

abstract final class V2MotionDuration {
  static const Duration sheetIn = Duration(milliseconds: 320);
  static const Duration sheetOut = Duration(milliseconds: 220);
  static const Duration toastIn = Duration(milliseconds: 220);
  static const Duration toastOut = Duration(milliseconds: 180);
  static const Duration fade = Duration(milliseconds: 200);
  static const Duration pageSwitch = Duration(milliseconds: 280);
  static const Duration countUp = Duration(milliseconds: 620);
  static const Duration ring = Duration(milliseconds: 720);
  // SkeletonBar.swift: `.easeInOut(duration: 0.8).repeatForever(autoreverses:)`.
  static const Duration skeletonShimmer = Duration(milliseconds: 800);
  static const Duration networkBar = Duration(milliseconds: 240);
  static const Duration alertIn = Duration(milliseconds: 240);
  static const Duration zero = Duration.zero;
}

abstract final class V2MotionCurve {
  /// CSS ease-out used by SwiftUI `.easeOut` on presentation transitions.
  static const Cubic easeOut = Cubic(0.0, 0.0, 0.58, 1.0);
  static const Cubic easeInOut = Cubic(0.42, 0.0, 0.58, 1.0);
  static const Cubic springLike = Cubic(0.22, 0.61, 0.36, 1.0);
  static const Cubic linear = Cubic(0.0, 0.0, 1.0, 1.0);
}

/// Resolves a motion token against the ambient accessibility setting.
@immutable
class V2MotionPolicy {
  const V2MotionPolicy({required this.reduceMotion});

  final bool reduceMotion;

  /// `MediaQuery.disableAnimations` is the Flutter counterpart of
  /// `@Environment(\.accessibilityReduceMotion)` in the Swift components.
  factory V2MotionPolicy.of(BuildContext context) => V2MotionPolicy(
    reduceMotion: MediaQuery.maybeDisableAnimationsOf(context) ?? false,
  );

  Duration duration(Duration value) =>
      reduceMotion ? V2MotionDuration.zero : value;

  Curve curve(Cubic value) => reduceMotion ? V2MotionCurve.linear : value;

  /// True when an implicit animation should be replaced by a static value.
  bool get animationsDisabled => reduceMotion;

  /// Chart helper: bar grow / label-in tokens already live in [V2Motion].
  Duration get barGrow => duration(V2Motion.barGrow);
  Duration get barStagger => duration(V2Motion.barStagger);
}

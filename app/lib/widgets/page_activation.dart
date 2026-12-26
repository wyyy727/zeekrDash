// Tab/page activation signal for replaying entrance animations on tab switch.
//
// `AppShell` keeps pages alive in an IndexedStack, so returning to a previously
// visited tab does not remount its State. Wrapping each tab in
// [V2PageActivationScope] with an activation counter that increments whenever
// the tab becomes selected lets descendant animations replay without losing
// page state (scroll position, selected tab inside a page, 3D scene, etc.).

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';

/// Inherited activation generation of the nearest enclosing tab page.
///
/// Outside `AppShell` (e.g. standalone widget tests) [of] returns `0`, so
/// components behave exactly as before.
class V2PageActivationScope extends InheritedWidget {
  const V2PageActivationScope({
    super.key,
    required this.activation,
    required super.child,
  });

  /// Monotonic counter incremented each time this tab is switched to.
  final int activation;

  static int of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<V2PageActivationScope>()
            ?.activation ??
        0;
  }

  @override
  bool updateShouldNotify(covariant V2PageActivationScope oldWidget) {
    return oldWidget.activation != activation;
  }
}

/// Subtle page entrance transition (fade + slight upward slide) replayed every
/// time [V2PageActivationScope.activation] changes. Collapses to the final
/// frame under reduce-motion (`V2MotionPolicy`).
///
/// Uses an explicit controller rather than keying an implicit animation on
/// [activation]: changing an ancestor's key would remount [child] and destroy
/// cached page State.
class V2PageSwitchTransition extends StatefulWidget {
  const V2PageSwitchTransition({super.key, required this.child});

  final Widget child;

  @override
  State<V2PageSwitchTransition> createState() => _V2PageSwitchTransitionState();
}

class _V2PageSwitchTransitionState extends State<V2PageSwitchTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: V2MotionDuration.pageSwitch,
  );
  int? _lastActivation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final V2MotionPolicy motion = V2MotionPolicy.of(context);
    _ctrl.duration = motion.duration(V2MotionDuration.pageSwitch);
    final int activation = V2PageActivationScope.of(context);
    if (_lastActivation != activation) {
      _lastActivation = activation;
      if (motion.animationsDisabled) {
        _ctrl.value = 1;
      } else {
        _ctrl.forward(from: 0);
      }
    } else if (motion.animationsDisabled && _ctrl.value != 1) {
      _ctrl.value = 1;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final V2MotionPolicy motion = V2MotionPolicy.of(context);
    final Curve curve = motion.curve(V2MotionCurve.easeOut);
    return AnimatedBuilder(
      animation: _ctrl,
      child: widget.child,
      builder: (BuildContext context, Widget? child) {
        final double t = curve.transform(_ctrl.value).clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 10),
            child: child,
          ),
        );
      },
    );
  }
}

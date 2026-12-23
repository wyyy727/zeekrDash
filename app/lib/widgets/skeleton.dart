// SkeletonBar.swift → Flutter: shimmering rounded bars inside a faux-glass card.
// Motion collapses to a static fill when the OS asks to reduce motion.

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';
import 'glass_card.dart';

class V2SkeletonBar extends StatefulWidget {
  const V2SkeletonBar({
    super.key,
    this.width = double.infinity,
    this.height = 14,
  });

  final double width;
  final double height;

  @override
  State<V2SkeletonBar> createState() => _V2SkeletonBarState();
}

class _V2SkeletonBarState extends State<V2SkeletonBar>
    with SingleTickerProviderStateMixin {
  // Created lazily in didChangeDependencies: under reduce motion no ticker is
  // ever started. 0.8s easeInOut, autoreverse — SkeletonBar.swift parity.
  AnimationController? _controller;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = V2MotionPolicy.of(context).animationsDisabled;
    if (_reduceMotion) {
      _controller?.stop();
    } else {
      _controller ??= AnimationController(
        vsync: this,
        duration: V2MotionDuration.skeletonShimmer,
      );
      if (!_controller!.isAnimating) {
        _controller!.repeat(reverse: true);
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Widget _bar(double opacity) {
    return Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        // Swift: `.fill(V2Color.skeletonFill).opacity(opacity)`.
        color: V2Color.skeletonFill.withValues(
          alpha: V2Color.skeletonFill.a * opacity,
        ),
        borderRadius: BorderRadius.circular(7),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AnimationController? controller = _controller;
    return Semantics(
      label: '加载中',
      container: true,
      child: controller == null || _reduceMotion
          // Reduce motion: static opacity 0.7, no animation.
          ? _bar(0.7)
          : AnimatedBuilder(
              animation: controller,
              builder: (BuildContext context, Widget? child) {
                final double t = V2MotionCurve.easeInOut.transform(
                  controller.value,
                );
                return _bar(0.55 + 0.35 * t);
              },
            ),
    );
  }
}

class V2SkeletonCard extends StatelessWidget {
  const V2SkeletonCard({super.key, this.lines = 3});

  final int lines;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int i = 0; i < lines; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 10),
            V2SkeletonBar(width: i == lines - 1 ? 120 : double.infinity),
          ],
        ],
      ),
    );
  }
}

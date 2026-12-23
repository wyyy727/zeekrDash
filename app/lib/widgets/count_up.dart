// CountUpText.swift → Flutter: numeric display tweens to its value with
// tabular figures; reduce-motion shows the final value immediately.

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';

class V2CountUpText extends StatelessWidget {
  const V2CountUpText({
    super.key,
    required this.value,
    this.decimals = 0,
    this.suffix = '',
    this.spec = V2Type.num16,
    this.color = V2Color.text1,
    this.groupThousands = false,
  });

  final double value;
  final int decimals;
  final String suffix;
  final V2TextSpec spec;
  final Color color;
  final bool groupThousands;

  String format(double v) {
    String s = v.toStringAsFixed(decimals);
    if (groupThousands && decimals == 0) {
      final bool negative = s.startsWith('-');
      if (negative) s = s.substring(1);
      final StringBuffer buf = StringBuffer();
      for (int i = 0; i < s.length; i++) {
        if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
        buf.write(s[i]);
      }
      s = '${negative ? '-' : ''}$buf';
    }
    return '$s$suffix';
  }

  @override
  Widget build(BuildContext context) {
    final V2MotionPolicy motion = V2MotionPolicy.of(context);
    return TweenAnimationBuilder<double>(
      // First appearance counts up from 0; later target changes continue from
      // the currently displayed value (TweenAnimationBuilder semantics).
      // Under reduce motion duration() is zero, so the final value shows on
      // the very first frame.
      tween: Tween<double>(begin: 0, end: value),
      duration: motion.duration(V2MotionDuration.countUp),
      curve: motion.curve(V2MotionCurve.easeOut),
      builder: (BuildContext context, double v, Widget? child) => Text(
        format(v),
        style: spec.style(color: color, tabular: true),
        maxLines: 1,
      ),
    );
  }
}

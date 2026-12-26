// CountUpText.swift → Flutter: numeric display tweens to its value with
// tabular figures; reduce-motion shows the final value immediately.

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';
import 'page_activation.dart';

class V2CountUpText extends StatelessWidget {
  const V2CountUpText({
    super.key,
    required this.value,
    this.decimals = 0,
    this.prefix = '',
    this.suffix = '',
    this.spec = V2Type.num16,
    this.color = V2Color.text1,
    this.groupThousands = false,
    this.style,
    this.placeholder = '--',
    this.formatter,
    this.textAlign,
    this.overflow,
    this.maxLines = 1,
  });

  /// 目标数值；为 null 时静态展示 [placeholder]。
  final double? value;
  final int decimals;
  final String prefix;
  final String suffix;
  final V2TextSpec spec;
  final Color color;
  final bool groupThousands;

  /// 自定义文本样式（传入后覆盖 `spec.style(color: color, tabular: true)`）。
  final TextStyle? style;

  /// [value] 为 null 时展示的占位文本（默认 `'--'`）。
  final String placeholder;

  /// 自定义数值格式化（用于时长等复合文案），优先于 prefix/suffix。
  final String Function(double value)? formatter;
  final TextAlign? textAlign;
  final TextOverflow? overflow;
  final int maxLines;

  String format(double v) {
    String s = v.toStringAsFixed(decimals);
    if (groupThousands) {
      final bool negative = s.startsWith('-');
      if (negative) s = s.substring(1);
      final List<String> parts = s.split('.');
      final String intPart = parts.first;
      final StringBuffer buf = StringBuffer();
      for (int i = 0; i < intPart.length; i++) {
        if (i > 0 && (intPart.length - i) % 3 == 0) buf.write(',');
        buf.write(intPart[i]);
      }
      s = '${negative ? '-' : ''}$buf${parts.length > 1 ? '.${parts[1]}' : ''}';
    }
    return '$prefix$s$suffix';
  }

  @override
  Widget build(BuildContext context) {
    final TextStyle effectiveStyle =
        style ?? spec.style(color: color, tabular: true);
    final double? target = value;
    if (target == null) {
      return Text(
        placeholder,
        style: effectiveStyle,
        textAlign: textAlign,
        overflow: overflow,
        maxLines: maxLines,
      );
    }
    final V2MotionPolicy motion = V2MotionPolicy.of(context);
    return TweenAnimationBuilder<double>(
      // Keyed by tab activation so switching back to a cached tab replays the
      // count-up from 0, while target changes within the same visit continue
      // from the currently displayed value (TweenAnimationBuilder semantics).
      // Under reduce motion duration() is zero, so the final value shows on
      // the very first frame.
      key: ValueKey<int>(V2PageActivationScope.of(context)),
      tween: Tween<double>(begin: 0, end: target),
      duration: motion.duration(V2MotionDuration.countUp),
      curve: motion.curve(V2MotionCurve.easeOut),
      builder: (BuildContext context, double v, Widget? child) => Text(
        formatter != null ? formatter!(v) : format(v),
        style: effectiveStyle,
        textAlign: textAlign,
        overflow: overflow,
        maxLines: maxLines,
      ),
    );
  }
}

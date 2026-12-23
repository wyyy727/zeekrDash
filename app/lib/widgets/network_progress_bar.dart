// NetworkProgressBar.swift → a 2px indeterminate/determinate top progress bar.

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';

class V2NetworkProgressBar extends StatelessWidget {
  const V2NetworkProgressBar({super.key, this.progress});

  /// 0..1 for a determinate bar; `null` = indeterminate (animated sweep).
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final V2MotionPolicy motion = V2MotionPolicy.of(context);
    final double? p = progress?.clamp(0.0, 1.0).toDouble();
    return Semantics(
      label: '网络请求进度',
      container: true,
      child: SizedBox(
        height: 2,
        child: p == null
            ? (motion.animationsDisabled
                  ? const LinearProgressIndicator(
                      value: 0.35,
                      backgroundColor: V2Color.hairline,
                      valueColor: AlwaysStoppedAnimation<Color>(V2Color.accent),
                      minHeight: 2,
                    )
                  : const LinearProgressIndicator(
                      backgroundColor: V2Color.hairline,
                      valueColor: AlwaysStoppedAnimation<Color>(V2Color.accent),
                      minHeight: 2,
                    ))
            : LinearProgressIndicator(
                value: p,
                backgroundColor: V2Color.hairline,
                valueColor: const AlwaysStoppedAnimation<Color>(V2Color.accent),
                minHeight: 2,
              ),
      ),
    );
  }
}

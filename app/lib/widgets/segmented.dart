// V2 segmented control — V2Metrics.seg* geometry (108×30, 3px inset, r15).

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';

class V2Segmented extends StatelessWidget {
  const V2Segmented({
    super.key,
    required this.labels,
    required this.selectedIndex,
    this.onChanged,
    this.width = V2Metrics.segWidth,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int>? onChanged;
  final double width;

  @override
  Widget build(BuildContext context) {
    final V2MotionPolicy motion = V2MotionPolicy.of(context);
    // Keep the 30px visual capsule, but give every segment a ≥44×44 hit box:
    // widen the control only when width/labels would otherwise be narrower
    // than the 44px minimum (e.g. three labels in the default 108px width).
    final int count = labels.length;
    final double effectiveWidth = count == 0 || width / count >= 44
        ? width
        : count * 44.0;
    return Semantics(
      container: true,
      label: '分段控件',
      child: SizedBox(
        width: effectiveWidth,
        height: 44,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            // Painted capsule (30px, not hit-testable) behind the labels.
            IgnorePointer(
              child: Container(
                width: effectiveWidth,
                height: V2Metrics.segHeight,
                padding: const EdgeInsets.all(V2Metrics.segInset),
                decoration: BoxDecoration(
                  color: V2Color.inputFill,
                  borderRadius: BorderRadius.circular(V2Metrics.segRadius),
                ),
                child: Stack(
                  children: <Widget>[
                    AnimatedAlign(
                      alignment: Alignment(
                        count <= 1 ? 0 : -1 + 2 * selectedIndex / (count - 1),
                        0,
                      ),
                      duration: motion.duration(V2MotionDuration.fade),
                      curve: motion.curve(V2MotionCurve.easeOut),
                      child: FractionallySizedBox(
                        widthFactor: count == 0 ? 1 : 1 / count,
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFFFF),
                            borderRadius: BorderRadius.circular(
                              V2Metrics.segThumbRadius,
                            ),
                            boxShadow: const <BoxShadow>[
                              BoxShadow(
                                color: Color(0x1F4A5778),
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Transparent 44px-high gesture layer with the visible labels;
            // the visual capsule keeps its original 30px height. Each cell is
            // at least 44px wide.
            Row(
              children: <Widget>[
                for (int i = 0; i < count; i++)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: i == selectedIndex,
                      label: labels[i],
                      container: true,
                      excludeSemantics: true,
                      onTap: onChanged == null ? null : () => onChanged!(i),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onChanged == null ? null : () => onChanged!(i),
                        child: SizedBox(
                          height: 44,
                          child: Center(
                            child: Text(
                              labels[i],
                              maxLines: 1,
                              style:
                                  (i == selectedIndex
                                          ? V2Type.segLabelOn
                                          : V2Type.segLabel)
                                      .style(
                                        color: i == selectedIndex
                                            ? V2Color.text1
                                            : V2Color.text3,
                                      ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

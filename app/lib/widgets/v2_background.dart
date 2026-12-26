// 新版屏幕背景：跟随外观主题的浅色绢本渐变 + 极淡主题色径向晕染。
// 每次 build 读取 V2Color.bg* 当前值，主题切换后随根子树重建生效。

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

class V2Background extends StatelessWidget {
  const V2Background({super.key});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                V2Color.bgTop,
                V2Color.bgMiddle,
                V2Color.bgBottom,
              ],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Align(
                alignment: const Alignment(1.25, -0.95),
                child: SizedBox(
                  width: 380,
                  height: 380,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: <Color>[
                          V2Color.accent.withValues(alpha: 0.075),
                          V2Color.accent.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: const Alignment(-1.2, 0.85),
                child: SizedBox(
                  width: 420,
                  height: 420,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: <Color>[
                          V2Color.accent.withValues(alpha: 0.055),
                          V2Color.accent.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

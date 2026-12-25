// 新版屏幕背景：跟随外观主题的浅色纵向渐变（去掉旧版紫青极光）。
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
        ),
      ),
    );
  }
}

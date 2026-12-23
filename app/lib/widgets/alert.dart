// V2Alert.swift → 模态确认卡片。
//
// Swift 真源关键参数：
//   radius 20 / buttonHeight 40 / buttonRadius 12；
//   遮罩 #0F1729@.38 且**刻意不 blur**（fullScreenCover 下采样不到内容会变死灰）；
//   卡片 白.94、maxWidth 300、白.95 1px 描边、
//   shadow #4A5778@.30 blur20 y12；padding top20 / horizontal18 / bottom14；
//   标题 .v2Text(.alertTitle16) 居中，message .v2Text(.alertMsg, color: text2)
//   居中 + top8；两按钮 HStack(spacing:8) + top16，各高 40、r12；
//   取消 白.50 底 + 白.90 1px 内描边 + .v2Text(.alertBtn, color: text1)，
//   确认 accent 实底 + 白字 .v2Text(.alertBtn)；
//   accessibilityElement(children:.contain) + accessibilityAddTraits(.isModal)。
// 文案「取消」；调用方标题示例「用地图导航？」、确认「打开地图」。

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';

/// 纯样式的确认卡片；呈现方式交给 [showV2Alert]。
class V2AlertCard extends StatelessWidget {
  const V2AlertCard({
    super.key,
    required this.title,
    required this.message,
    this.cancelTitle = '取消',
    required this.confirmTitle,
    required this.onCancel,
    required this.onConfirm,
  });

  final String title;
  final String message;
  final String cancelTitle;
  final String confirmTitle;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    // 弹窗走独立的透明 route，不在 Scaffold 下；补一层透明 Material，
    // 否则 MaterialApp 的兜底文字样式（黄色下划线）会漏到弹窗文字上。
    return Material(
      type: MaterialType.transparency,
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        container: true,
        label: '$title，$message',
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  borderRadius: BorderRadius.all(Radius.circular(20)),
                  boxShadow: <BoxShadow>[
                    // .shadow(color: #4A5778@.30, radius: 20, y: 12)
                    BoxShadow(
                      color: Color(0x4D4A5778),
                      blurRadius: 20,
                      offset: Offset(0, 12),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: const BorderRadius.all(Radius.circular(20)),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      // Color.white.opacity(0.94)
                      color: Color(0xF0FFFFFF),
                      // .strokeBorder(Color.white.opacity(0.95), lineWidth: 1)
                      border: Border.fromBorderSide(
                        BorderSide(color: Color(0xF2FFFFFF)),
                      ),
                      borderRadius: BorderRadius.all(Radius.circular(20)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: V2Type.alertTitle16.style(),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              message,
                              textAlign: TextAlign.center,
                              style: V2Type.alertMsg.style(
                                color: V2Color.text2,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: _V2AlertButton(
                                    label: cancelTitle,
                                    // .v2-btn.ghost: 白.50 底 + 白.90 内描边
                                    color: const Color(0x80FFFFFF),
                                    borderColor: V2Color.glassEdge,
                                    textColor: V2Color.text1,
                                    onTap: onCancel,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _V2AlertButton(
                                    label: confirmTitle,
                                    // .v2-btn.primary: accent 实底 + 白字
                                    color: V2Color.accent,
                                    borderColor: V2Color.accent,
                                    textColor: const Color(0xFFFFFFFF),
                                    onTap: onConfirm,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 40 高、r12 的并排按钮；视觉 40 高，命中区/语义标签 44 高。
class _V2AlertButton extends StatelessWidget {
  const _V2AlertButton({
    required this.label,
    required this.color,
    required this.borderColor,
    required this.textColor,
    required this.onTap,
  });

  final String label;
  final Color color;
  final Color borderColor;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: 44,
          child: Center(
            child: Container(
              height: 40,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.all(Radius.circular(12)),
                border: Border.all(color: borderColor, width: 1),
              ),
              child: Text(
                label,
                style: V2Type.alertBtn.style(color: textColor),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 对应 `View.v2Alert<Item>(item:)`：全屏透明 route + 遮罩点空白取消。
///
/// 与 Swift 的 fullScreenCover + presentationBackground(.clear) 等价；
/// 泛型 [T] 对应 Swift 的 `Item`，确认回调先关闭再把 item 交给 [onConfirm]。
Future<T?> showV2Alert<T>({
  required BuildContext context,
  required T item,
  required String title,
  required String message,
  required String confirmTitle,
  required ValueChanged<T> onConfirm,
  String cancelTitle = '取消',
}) {
  final V2MotionPolicy motion = V2MotionPolicy.of(context);
  final NavigatorState navigator = Navigator.of(context, rootNavigator: true);
  return navigator.push<T>(
    PageRouteBuilder<T>(
      fullscreenDialog: true,
      opaque: false,
      barrierColor: const Color(0x610F1729), // #0F1729@.38，刻意不 blur
      barrierDismissible: true, // 点空白取消
      // reduce-motion 时 V2MotionPolicy 把时长归零。
      transitionDuration: motion.duration(V2MotionDuration.alertIn),
      reverseTransitionDuration: motion.duration(V2MotionDuration.fade),
      pageBuilder:
          (
            BuildContext pageContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            // 外部点击只由 barrierDismissible 处理；卡片本身不再包一层
            // 整屏 GestureDetector，否则点卡片文字也会把弹窗关掉。
            return V2AlertCard(
              title: title,
              message: message,
              cancelTitle: cancelTitle,
              confirmTitle: confirmTitle,
              onCancel: () => navigator.pop(),
              onConfirm: () {
                navigator.pop();
                onConfirm(item);
              },
            );
          },
      transitionsBuilder:
          (
            BuildContext transitionContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: V2MotionPolicy.of(transitionContext)
                    .curve(V2MotionCurve.easeOut),
              ),
              child: child,
            );
          },
    ),
  );
}

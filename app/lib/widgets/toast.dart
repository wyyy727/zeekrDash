// ToastBubble.swift → 底部提示条（毛玻璃半透明胶囊 + 深色文字）。
//
// Swift 真源关键参数：
//   `.v2Text(.toast12, color: V2Color.text1)`（12.5 / 400 / 18）、居中、
//   `.padding(.horizontal, 18)` / `.padding(.vertical, 10)`、
//   `.glassEffect(.regular, in: .capsule)`（→ V2GlassOverlay + borderRadius 999）、
//   `.shadow(color: V2Color.glassShadow, radius: 10, y: 3)`。
// 文案示例：「车辆已上锁」「连接服务端失败，已切换为模拟数据」。
// V2Toast.show 用 OverlayEntry 呈现 2 秒后移除（对应 RootView 统一呈现回执）。

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/glass.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';

/// 胶囊形真玻璃提示条。只做样式，不持有业务状态。
class V2Toast extends StatelessWidget {
  const V2Toast({super.key, required this.text});

  final String text;

  /// 显示 2 秒后自动移除；淡入 toastIn、淡出 toastOut，reduce-motion 时归零。
  static void show(BuildContext context, String text) {
    final OverlayState overlay = Overlay.of(context);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (BuildContext entryContext) => _V2ToastOverlay(
        text: text,
        onDismissed: () {
          if (entry.mounted) {
            entry.remove();
          }
        },
      ),
    );
    overlay.insert(entry);
  }

  @override
  Widget build(BuildContext context) {
    // OverlayEntry 挂在根 Navigator 的 Overlay 下、没有 Scaffold/Material 祖先，
    // 必须提供透明 Material（并显式声明 decoration:none），否则文字会继承
    // Flutter 兜底的黄色下划线样式。投影画在 V2GlassOverlay 之外避免被裁掉。
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.all(Radius.circular(999)),
          boxShadow: <BoxShadow>[
            // .shadow(color: V2Color.glassShadow, radius: 10, y: 3)
            BoxShadow(
              color: V2Color.glassShadow,
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: V2GlassOverlay(
          // .glassEffect(.regular, in: .capsule) → Capsule 形 borderRadius 999
          borderRadius: const BorderRadius.all(Radius.circular(999)),
          decoration: BoxDecoration(
            color: V2Color.glassFill,
            border: Border.fromBorderSide(BorderSide(color: V2Color.glassEdge)),
          ),
          child: Semantics(
            label: text,
            container: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: V2Type.toast12
                    .style(color: V2Color.text1)
                    .copyWith(decoration: TextDecoration.none),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// OverlayEntry 的内容：进场 → 停留 2 秒 → 出场 → 移除 entry。
class _V2ToastOverlay extends StatefulWidget {
  const _V2ToastOverlay({required this.text, required this.onDismissed});

  final String text;
  final VoidCallback onDismissed;

  @override
  State<_V2ToastOverlay> createState() => _V2ToastOverlayState();
}

class _V2ToastOverlayState extends State<_V2ToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  Timer? _timer;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    // vsync 绑定 State；时长在 didChangeDependencies 里按 reduce-motion 决定。
    _controller = AnimationController(vsync: this, duration: Duration.zero);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    _controller.duration = V2MotionPolicy.of(context)
        .duration(V2MotionDuration.toastIn);
    _controller.forward(from: 0);
    _timer = Timer(const Duration(seconds: 2), _dismiss);
  }

  void _dismiss() {
    if (!mounted) {
      return;
    }
    _controller.duration = V2MotionPolicy.of(context)
        .duration(V2MotionDuration.toastOut);
    _controller.reverse(from: 1).whenComplete(widget.onDismissed);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final V2MotionPolicy motion = V2MotionPolicy.of(context);
    // 底部提示条：抬到安全区之上；IgnorePointer 让点击穿透到下层页面。
    final double bottomInset = MediaQuery.paddingOf(context).bottom + 24;
    return Positioned.fill(
      child: IgnorePointer(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: FadeTransition(
              opacity: CurvedAnimation(
                parent: _controller,
                curve: motion.curve(V2MotionCurve.easeOut),
                reverseCurve: motion.curve(V2MotionCurve.easeOut),
              ),
              child: V2Toast(text: widget.text),
            ),
          ),
        ),
      ),
    );
  }
}

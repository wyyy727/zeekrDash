// V2BottomSheet.swift → 底部面板（全屏透明 route + 遮罩 + 键盘避让 + 下滑关闭）。
//
// Swift 真源关键参数：
//   maskColor #1B2233@.28 点空白关闭；grip 40×4 #1B2233@.12，top8 / bottom10；
//   headerInset 16、title14 / subtitle label11+text3、按钮 44 高触控区；
//   面板 bgTop + 顶部两圆角 cornerRadius=24、glassShadow blur16 y-4；
//   heightRatio=.78、bodyMaxHeightRatio=.58、bodyMaxHeight=430；
//   panelLift = min(keyboardInset, 屏高*0.34)（kKeyboardLiftRatio=0.34）；
//   maxPanelHeight = 键盘弹起 ? max(320, 屏高*0.64) : max(320, 屏高-12)；
//   chromeHeight = (showsGrip ? 22 : 0) + 44 + 10 + footer 的 (48+8+10+safeBottom)；
//   hug 正文 cap = min(屏高*.58, 430, max(200, maxPanelHeight-chromeHeight))，超出内滚；
//   DragGesture(minimumDistance: 8)：translation.height > 120 或
//   predictedEndTranslation.height > 240 关闭，否则 .spring(response:.28, damping:.86) 回弹；
//   .animation(.easeOut(duration: .24), value: keyboardInset) → V2MotionDuration.networkBar。
// 文案「关闭」「完成」。

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';
import 'keyboard.dart';

/// 面板内容本体。用 [showV2BottomSheet] 以全屏透明 route 呈现。
class V2BottomSheet extends StatefulWidget {
  const V2BottomSheet({
    super.key,
    required this.title,
    this.subtitle,
    this.trailingTitle,
    this.trailingEnabled = true,
    this.onTrailing,
    required this.onClose,
    this.closeTitle = '关闭',
    this.heightRatio = 0.78,
    this.hugContent = false,
    this.bodyMaxHeightRatio = 0.58,
    this.bodyMaxHeight = 430,
    this.showsGrip = true,
    this.cornerRadius = 28,
    required this.child,
    this.footer,
  });

  final String title;
  final String? subtitle;
  final String? trailingTitle;
  final bool trailingEnabled;
  final VoidCallback? onTrailing;
  final VoidCallback onClose;
  final String closeTitle;
  final double heightRatio;
  final bool hugContent;
  final double bodyMaxHeightRatio;
  final double bodyMaxHeight;
  final bool showsGrip;
  final double cornerRadius;
  final Widget child;
  final Widget? footer;

  @override
  State<V2BottomSheet> createState() => _V2BottomSheetState();
}

/// 对应 SwiftUI 的 `.fullScreenCover` + `.presentationBackground(.clear)`。
Future<T?> showV2BottomSheet<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  String? trailingTitle,
  bool trailingEnabled = true,
  VoidCallback? onTrailing,
  String closeTitle = '关闭',
  double heightRatio = 0.78,
  bool hugContent = false,
  double bodyMaxHeightRatio = 0.58,
  double bodyMaxHeight = 430,
  bool showsGrip = true,
  double cornerRadius = 28,
  required Widget child,
  Widget? footer,
}) {
  final V2MotionPolicy motion = V2MotionPolicy.of(context);
  final NavigatorState navigator = Navigator.of(context, rootNavigator: true);
  return navigator.push<T>(
    PageRouteBuilder<T>(
      fullscreenDialog: true,
      opaque: false,
      barrierDismissible: true,
      barrierColor: const Color(0x471B2233), // #1B2233@.28
      barrierLabel: '关闭',
      transitionDuration: motion.duration(V2MotionDuration.sheetIn),
      reverseTransitionDuration: motion.duration(V2MotionDuration.sheetOut),
      pageBuilder:
          (
            BuildContext pageContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            return V2BottomSheet(
              title: title,
              subtitle: subtitle,
              trailingTitle: trailingTitle,
              trailingEnabled: trailingEnabled,
              onTrailing: onTrailing,
              onClose: () => navigator.pop(),
              closeTitle: closeTitle,
              heightRatio: heightRatio,
              hugContent: hugContent,
              bodyMaxHeightRatio: bodyMaxHeightRatio,
              bodyMaxHeight: bodyMaxHeight,
              showsGrip: showsGrip,
              cornerRadius: cornerRadius,
              footer: footer,
              child: child,
            );
          },
      transitionsBuilder:
          (
            BuildContext transitionContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget page,
          ) {
            final V2MotionPolicy policy = V2MotionPolicy.of(transitionContext);
            return SlideTransition(
              position:
                  Tween<Offset>(
                    begin: const Offset(0, 1),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: policy.curve(V2MotionCurve.easeOut),
                      reverseCurve: policy.curve(V2MotionCurve.easeInOut),
                    ),
                  ),
              child: page,
            );
          },
    ),
  );
}

class _V2BottomSheetState extends State<V2BottomSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _dragController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280), // .spring(response: .28)
  );

  Animation<double>? _dragAnimation;
  double _dragOffset = 0;

  @override
  void initState() {
    super.initState();
    _dragController.addListener(() {
      final Animation<double>? current = _dragAnimation;
      if (current != null) {
        setState(() => _dragOffset = current.value);
      }
    });
  }

  @override
  void dispose() {
    _dragController.dispose();
    super.dispose();
  }

  void _dismiss() => widget.onClose();

  void _springBack(BuildContext context) {
    final V2MotionPolicy motion = V2MotionPolicy.of(context);
    if (motion.animationsDisabled) {
      setState(() => _dragOffset = 0); // 禁用动画时直接复位
      return;
    }
    _dragAnimation = Tween<double>(begin: _dragOffset, end: 0).animate(
      CurvedAnimation(
        parent: _dragController,
        curve: motion.curve(V2MotionCurve.springLike),
      ),
    );
    _dragController.forward(from: 0);
  }

  void _onDragStart(DragStartDetails details) {
    if (_dragController.isAnimating) {
      _dragController.stop();
    }
  }

  void _onDragUpdate(DragUpdateDetails details) {
    // dragOffset = max(0, value.translation.height)
    setState(() {
      _dragOffset = math.max(0.0, _dragOffset + details.delta.dy);
    });
  }

  void _onDragEnd(BuildContext context, DragEndDetails details) {
    final double translation = _dragOffset;
    // Swift 的 predictedEndTranslation 由系统减速模型给出，Flutter 无对应量；
    // 用 spring response 0.28s 近似：offset + velocity(px/s) * 0.28。
    final double predictedEnd =
        translation + (details.velocity.pixelsPerSecond.dy / 1000) * 0.28;
    if (translation > 120 || predictedEnd > 240) {
      _dismiss();
    } else {
      _springBack(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final double screenHeight = MediaQuery.sizeOf(context).height;
    final double safeBottom = MediaQuery.paddingOf(context).bottom;
    final double keyboardInset = V2KeyboardHeight.of(context);
    final V2MotionPolicy motion = V2MotionPolicy.of(context);

    // panelLift：不直接用 keyboardInset（含输入法不绘制的预留区）。
    final double panelLift = keyboardInset > 0
        ? math.min(keyboardInset, screenHeight * 0.34)
        : 0.0;
    // maxPanelHeight：键盘弹起时按屏高比例，不按 keyboardInset。
    final double maxPanelHeight = keyboardInset > 0
        ? math.max(320.0, screenHeight * 0.64)
        : math.max(320.0, screenHeight - 12);
    // chromeHeight：把手 + 标题行 + 下内距 + footer 固定占用。
    final double chromeHeight =
        (widget.showsGrip ? 22 : 0) +
        44 +
        10 +
        (widget.footer == null ? 0 : 48 + 8 + 10 + safeBottom);
    final double bodyCap = math.min(
      math.min(screenHeight * widget.bodyMaxHeightRatio, widget.bodyMaxHeight),
      math.max(200.0, maxPanelHeight - chromeHeight),
    );
    // 非 hug：min(max(320, 屏高*heightRatio), maxPanelHeight)
    final double panelHeight = math.min(
      math.max(320.0, screenHeight * widget.heightRatio),
      maxPanelHeight,
    );

    final BorderRadius topCorners = BorderRadius.only(
      topLeft: Radius.circular(widget.cornerRadius),
      topRight: Radius.circular(widget.cornerRadius),
    );

    final Widget chrome = GestureDetector(
      behavior: HitTestBehavior.opaque,
      // 下滑关闭只挂把手 + 标题区，不和内容区抢手势。
      onVerticalDragStart: _onDragStart,
      onVerticalDragUpdate: _onDragUpdate,
      onVerticalDragEnd: (DragEndDetails details) =>
          _onDragEnd(context, details),
      onVerticalDragCancel: () => _springBack(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (widget.showsGrip) _buildGrip(),
          _buildHeader(context, keyboardInset),
        ],
      ),
    );

    Widget panel = Column(
      mainAxisSize: widget.hugContent ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        chrome,
        if (widget.hugContent)
          _V2HugBody(cap: bodyCap, child: widget.child)
        else
          Expanded(child: widget.child),
        if (widget.footer != null)
          Padding(
            padding: EdgeInsets.only(top: 8, bottom: 10 + safeBottom),
            child: widget.footer!,
          ),
      ],
    );

    if (!widget.hugContent) {
      panel = SizedBox(height: panelHeight, child: panel);
    }

    final Widget decoratedPanel = Semantics(
      container: true,
      explicitChildNodes: true,
      label: '${widget.title} 面板',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: topCorners,
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x2E000000),
              blurRadius: 28,
              offset: Offset(0, -8),
            ),
          ],
        ),
        child: ClipRRect(borderRadius: topCorners, child: panel),
      ),
    );

    // 这个 route 是独立全屏页面，不在 Scaffold 子树里。缺 Material 时
    // MaterialApp 的兜底文字样式（黄色下划线）会漏到面板文字上，内部
    // InkWell 也会因为找不到 Material 而无法构建；这里给整层面板补上。
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: <Widget>[
          // `.v2-mask`：压暗背景，点一下收起。
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _dismiss,
              child: const ColoredBox(color: Color(0x471B2233)),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            // .animation(.easeOut(duration: .24), value: keyboardInset)
            child: AnimatedPadding(
              duration: motion.duration(V2MotionDuration.networkBar),
              curve: motion.curve(V2MotionCurve.easeOut),
              padding: EdgeInsets.only(bottom: panelLift),
              child: SizedBox(
                width: double.infinity,
                child: Transform.translate(
                  offset: Offset(0, _dragOffset),
                  child: decoratedPanel,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// `.v2-grip`：40×4 #1B2233@.12，距顶 8、距底 10。
  Widget _buildGrip() {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 10),
      child: Center(
        child: ExcludeSemantics(
          child: Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: V2Color.cardStroke,
              borderRadius: BorderRadius.all(Radius.circular(999)),
            ),
          ),
        ),
      ),
    );
  }

  /// `.v2-sh` / `.ocr-head`：标题在左，副标题与按钮靠右，各 44 高触控区。
  Widget _buildHeader(BuildContext context, double keyboardInset) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: widget.showsGrip ? 0 : 18,
        bottom: 8,
      ),
      child: SizedBox(
        height: 44,
        child: Row(
          children: <Widget>[
            Flexible(
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: V2Type.title14
                    .copyWith(size: 18, weight: FontWeight.w700)
                    .style(color: V2Color.text1),
              ),
            ),
            const SizedBox(
              width: 8,
            ), // HStack(spacing: 8) / Spacer(minLength: 8)
            if (widget.subtitle != null)
              Flexible(
                child: Text(
                  widget.subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V2Type.label11.style(color: V2Color.text3),
                ),
              ),
            const Spacer(),
            if (keyboardInset > 0)
              _buildHeaderButton(
                '完成',
                V2Type.label12.style(color: V2Color.text3),
                () => FocusScope.of(context).unfocus(), // dismissKeyboard()
              ),
            _buildHeaderButton(
              widget.closeTitle,
              V2Type.label12.style(color: V2Color.text3),
              _dismiss,
            ),
            if (widget.trailingTitle != null && widget.onTrailing != null)
              _buildHeaderButton(
                widget.trailingTitle!,
                V2Type.title14.style(
                  color: widget.trailingEnabled
                      ? V2Color.accent
                      : V2Color.text3,
                ),
                widget.trailingEnabled ? widget.onTrailing : null,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderButton(
    String label,
    TextStyle style,
    VoidCallback? onTap,
  ) {
    return Semantics(
      button: true,
      label: label,
      enabled: onTap != null,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          child: Text(label, style: style),
        ),
      ),
    );
  }
}

/// hug 模式正文：量内容高度（对应 Swift 的 SheetBodyHeightKey PreferenceKey），
/// 按 [cap] 封顶后内滚；量不到时先给 1pt 避免首帧跳动。
class _V2HugBody extends StatefulWidget {
  const _V2HugBody({required this.cap, required this.child});

  final double cap;
  final Widget child;

  @override
  State<_V2HugBody> createState() => _V2HugBodyState();
}

class _V2HugBodyState extends State<_V2HugBody> {
  final GlobalKey _bodyKey = GlobalKey(debugLabel: 'V2BottomSheet.body');
  double _measuredBody = 1;

  void _measure() {
    final RenderBox? box =
        _bodyKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !mounted) {
      return;
    }
    final double height = box.size.height;
    if ((height - _measuredBody).abs() > 0.5) {
      setState(() => _measuredBody = height);
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    return SizedBox(
      height: math.min(math.max(_measuredBody, 1), widget.cap),
      child: SingleChildScrollView(
        child: SizedBox(
          key: _bodyKey,
          width: double.infinity,
          child: widget.child,
        ),
      ),
    );
  }
}

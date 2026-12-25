// 新版白卡（Ardot 01/04 等屏统一卡片）：不透明白底、1px 主题淡描边、圆角 20、
// 柔和投影。类名沿用 V2GlassCard，所有既有页面无需改引用即可换肤。

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

class V2GlassCard extends StatelessWidget {
  const V2GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(V2Metrics.cardPadding),
    this.radius = V2Metrics.cardRadius,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final BorderRadius borderRadius = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: V2Color.glassFill,
        borderRadius: borderRadius,
        border: Border.all(color: V2Color.cardStroke, width: 1),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: V2Color.cardShadow,
            offset: const Offset(0, 6),
            blurRadius: 18,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(padding: padding, child: child),
                ),
              ),
      ),
    );
  }
}

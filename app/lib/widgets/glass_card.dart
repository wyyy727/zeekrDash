// 新版绢本卡片：近白顶 + 极淡主题色底的微渐变表面、细若发丝的主题描边、
// 环境柔影 + 贴边小投影双层叠加，不带实时模糊（滚动性能友好）。
// 类名沿用 V2GlassCard，所有既有页面无需改引用即可换肤。

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

class V2GlassCard extends StatelessWidget {
  const V2GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(V2Metrics.cardPadding),
    this.radius = V2Metrics.cardRadius,
    this.onTap,
    this.gradient,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final BorderRadius borderRadius = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient:
            gradient ??
            LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[V2Color.glassFill, V2Color.cardFillBottom],
            ),
        borderRadius: borderRadius,
        border: Border.all(color: V2Color.cardStroke, width: 1),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: V2Color.cardShadowAccent,
            offset: const Offset(0, 12),
            blurRadius: 28,
            spreadRadius: -6,
          ),
          BoxShadow(
            color: V2Color.cardShadow,
            offset: const Offset(0, 3),
            blurRadius: 10,
            spreadRadius: -2,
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

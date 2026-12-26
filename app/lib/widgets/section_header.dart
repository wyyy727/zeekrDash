// 统一的小节标题、圆角图标底衬、元信息胶囊与主题入口胶囊。
// 视觉母题：3.5px 圆角主色竖签（宋画题跋引首的意味）+ 15px 半粗标题。

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'v2_icon.dart';

class V2SectionHeader extends StatelessWidget {
  const V2SectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.titleColor,
  });

  final String title;
  final Widget? trailing;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Container(
          width: 3.5,
          height: 14,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                V2Color.accent,
                V2Color.accent.withValues(alpha: 0.55),
              ],
            ),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: V2Type.title14
                .copyWith(size: 15, weight: FontWeight.w700, tracking: -0.1)
                .style(color: titleColor ?? V2Color.text1),
          ),
        ),
        if (trailing != null) ...<Widget>[
          const SizedBox(width: 8),
          trailing!,
        ],
      ],
    );
  }
}

class V2IconBadge extends StatelessWidget {
  const V2IconBadge({
    super.key,
    required this.icon,
    this.size = 28,
    this.iconSize = 15,
    this.color,
    this.background,
    this.radius = 9,
  });

  final String icon;
  final double size;
  final double iconSize;
  final Color? color;
  final Color? background;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final Color fg = color ?? V2Color.accent;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? fg.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: V2Icon.named(icon, size: iconSize, color: fg),
    );
  }
}

class V2MetaTag extends StatelessWidget {
  const V2MetaTag({
    super.key,
    required this.label,
    this.color,
    this.background,
    this.showDot = false,
    this.height = 22,
    this.fontSize = 10,
  });

  final String label;
  final Color? color;
  final Color? background;
  final bool showDot;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final Color fg = color ?? V2Color.accent;
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: background ?? fg.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (showDot) ...<Widget>[
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            maxLines: 1,
            style: V2Type.label11
                .copyWith(size: fontSize, weight: FontWeight.w600)
                .style(color: fg),
          ),
        ],
      ),
    );
  }
}

/// 行程 / 充电等页右上角统一的主题入口胶囊（文案固定为 `主题 · 短名`）。
class V2ThemeEntryPill extends StatelessWidget {
  const V2ThemeEntryPill({
    super.key,
    required this.label,
    required this.accent,
    required this.onTap,
    this.dark = false,
  });

  final String label;
  final Color accent;
  final VoidCallback onTap;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '切换外观主题',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: dark ? const Color(0xCCFFFFFF) : const Color(0xF5FFFFFF),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: dark ? Colors.white : V2Color.cardStroke,
              width: 0.8,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: accent.withValues(alpha: 0.12),
                offset: const Offset(0, 4),
                blurRadius: 12,
                spreadRadius: -3,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accent.withValues(alpha: 0.22),
                    width: 2,
                    strokeAlign: 1.0,
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: V2Type.label11
                    .copyWith(size: 11, weight: FontWeight.w600)
                    .style(color: const Color(0xFF1E2A25)),
              ),
              const SizedBox(width: 3),
              V2Icon.named('ic-chevron', size: 11, color: V2Color.text3),
            ],
          ),
        ),
      ),
    );
  }
}

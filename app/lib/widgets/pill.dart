// Pills & chips — V2Theme tints + V2Type.chip11 / label11.
// The data-source pill colours are fixed by the v3 plan (P4 §数据源三态);
// P3 defines the component so P4 only has to feed it a V2DataSource.

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'v2_icon.dart';

/// The four badge states described in AppStore.swift's `badgePill` comments.
enum V2DataSource { mock, live, offline, needsLogin }

class V2Pill extends StatelessWidget {
  const V2Pill({
    super.key,
    required this.label,
    this.background = V2Color.tintWarn,
    this.foreground = V2Color.warn,
    this.iconAsset,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  });

  final String label;
  final Color background;
  final Color foreground;
  final String? iconAsset;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      container: true,
      excludeSemantics: true,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (iconAsset != null) ...<Widget>[
              V2Icon(iconAsset!, size: 12, color: foreground),
              const SizedBox(width: 4),
            ],
            Text(label, style: V2Type.label11.style(color: foreground)),
          ],
        ),
      ),
    );
  }
}

/// Data-source badge. `live` renders nothing (per the v2 design).
class V2SourcePill extends StatelessWidget {
  const V2SourcePill({super.key, required this.source});

  final V2DataSource source;

  @override
  Widget build(BuildContext context) {
    final (String label, Color bg, Color fg) = switch (source) {
      V2DataSource.mock => ('模拟数据', V2Color.tintWarn, V2Color.warn),
      V2DataSource.offline => (
        '离线 · 模拟数据',
        V2Color.tintBad,
        const Color(0xFFB23350),
      ),
      V2DataSource.needsLogin => ('未登录', V2Color.tintMuted, V2Color.text2),
      V2DataSource.live => ('', V2Color.tintWarn, V2Color.warn),
    };
    if (source == V2DataSource.live) return const SizedBox.shrink();
    return V2Pill(
      key: const ValueKey<String>('v2-source-pill'),
      label: label,
      background: bg,
      foreground: fg,
    );
  }
}

/// Selectable chip (used by station pick rows, OCR candidates, month capsule).
class V2Chip extends StatelessWidget {
  const V2Chip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.height = V2Metrics.monthChipHeight,
    this.minWidth = V2Metrics.monthChipMinWidth,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final double height;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        // Visual pill stays [height] tall, but the tappable box is always at
        // least 44×44 (HIG minimum) — 32px-high month chips used to be too small.
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: 44, minWidth: minWidth),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              height: height,
              constraints: BoxConstraints(minWidth: minWidth),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: selected ? V2Color.accent : V2Color.chipFill,
                borderRadius: BorderRadius.circular(V2Metrics.monthChipRadius),
              ),
              alignment: Alignment.center,
              child: Text(
                label,
                style: V2Type.chip11.style(
                  color: selected ? const Color(0xFFFFFFFF) : V2Color.accent,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

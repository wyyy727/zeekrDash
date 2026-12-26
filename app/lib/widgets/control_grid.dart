// Flutter evolution of the historical V2ControlGrid.swift.
//
// Swift deliberately does NOT use LazyVGrid: `.gridCellColumns()` only works
// with Grid, where a `wide` item silently degrades to one column. It fills a
// 3-column CSS-style auto-placement grid by hand (span = wide ? 2 : 1). The
// same row-building algorithm is kept here so a 13-single + 1-wide list ends
// with the "寻车(2) + 刷新(1)" row.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';
import 'v2_icon.dart';

enum V2ControlKind { toggle, action, scene }

enum V2ControlPhase { idle, pending, done, fail }

@immutable
class V2ControlItem {
  const V2ControlItem({
    required this.id,
    required this.cmd,
    required this.label,
    required this.icon,
    required this.color,
    required this.kind,
    this.on = false,
    this.phase = V2ControlPhase.idle,
    this.wide = false,
    this.disabled = false,
  });

  /// Stable semantic key — never reuse `cmd` as the identity.
  final String id;
  final String cmd;
  final String label;

  /// Icons.xcassets name (without extension), resolved via V2Icons.byName.
  final String icon;
  final Color color;
  final V2ControlKind kind;
  final bool on;
  final V2ControlPhase phase;
  final bool wide;
  final bool disabled;

  int get span => wide ? 2 : 1;
}

class V2ControlGrid extends StatelessWidget {
  const V2ControlGrid({
    super.key,
    required this.items,
    this.enabled = true,
    required this.onTap,
  });

  final List<V2ControlItem> items;

  /// HTML's `!cmdsOn`: blocks every button while commands are switched off.
  final bool enabled;
  final ValueChanged<V2ControlItem> onTap;

  static const double gap = 11;
  static const double cellHeight = 90;

  /// 3-column auto placement with span-aware line breaks.
  static List<List<V2ControlItem>> rowsOf(List<V2ControlItem> items) {
    final List<List<V2ControlItem>> rows = <List<V2ControlItem>>[];
    List<V2ControlItem> row = <V2ControlItem>[];
    int used = 0;
    for (final V2ControlItem item in items) {
      if (used + item.span > 3) {
        rows.add(row);
        row = <V2ControlItem>[];
        used = 0;
      }
      row.add(item);
      used += item.span;
    }
    if (row.isNotEmpty) rows.add(row);
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final List<List<V2ControlItem>> rows = rowsOf(items);
    final double totalHeight =
        rows.length * cellHeight + (rows.length - 1) * gap;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double colWidth = math.max(
          0,
          (constraints.maxWidth - gap * 2) / 3,
        );
        return SizedBox(
          height: totalHeight,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (int r = 0; r < rows.length; r++) ...<Widget>[
                if (r > 0) const SizedBox(height: gap),
                SizedBox(
                  height: cellHeight,
                  child: Row(
                    children: <Widget>[
                      for (final V2ControlItem item in rows[r]) ...<Widget>[
                        SizedBox(
                          width: colWidth * item.span + gap * (item.span - 1),
                          child: V2ControlButton(
                            item: item,
                            enabled: enabled,
                            onTap: () => onTap(item),
                          ),
                        ),
                        SizedBox(width: item == rows[r].last ? 0 : gap),
                      ],
                      const Spacer(),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class V2ControlButton extends StatefulWidget {
  const V2ControlButton({
    super.key,
    required this.item,
    required this.enabled,
    required this.onTap,
  });

  final V2ControlItem item;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<V2ControlButton> createState() => _V2ControlButtonState();
}

class _V2ControlButtonState extends State<V2ControlButton> {
  bool _pressed = false;

  // Swift: ControlPressStyle scaleEffect(isPressed && !reduceMotion ? 0.97 : 1)
  // with .easeOut(duration: 0.12); ButtonStyle.isPressed resets on scroll.
  static const Duration _pressDuration = Duration(milliseconds: 120);

  bool get _blocked => !widget.enabled || widget.item.disabled;

  @override
  Widget build(BuildContext context) {
    final V2ControlItem item = widget.item;
    final V2MotionPolicy motion = V2MotionPolicy.of(context);
    final double scale = _pressed && !motion.animationsDisabled ? 0.97 : 1.0;

    final Color iconColor = item.phase == V2ControlPhase.fail
        ? V2Color.bad
        : (_blocked ? _disabledInk : item.color);
    final Color textColor = _blocked ? _disabledInk : V2Color.text1;
    final Color background = _blocked
        ? _disabledFill
        : (item.on ? V2Color.accent.withValues(alpha: 0.10) : _normalFill);
    final Color borderColor = switch (item.phase) {
      V2ControlPhase.done => V2Color.good,
      V2ControlPhase.fail => V2Color.bad,
      _ => _blocked ? _disabledEdge : V2Color.cardStroke,
    };
    final double borderWidth =
        (item.phase == V2ControlPhase.done || item.phase == V2ControlPhase.fail)
        ? 1.5
        : 1;

    return Semantics(
      label: item.label,
      button: true,
      selected: item.kind == V2ControlKind.toggle && item.on,
      enabled: !_blocked,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _blocked ? null : (_) => setState(() => _pressed = true),
        onTapUp: _blocked ? null : (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: _blocked ? null : widget.onTap,
        child: AnimatedScale(
          scale: scale,
          duration: motion.animationsDisabled ? Duration.zero : _pressDuration,
          curve: Curves.easeOut,
          child: SizedBox(
            height: V2ControlGrid.cellHeight,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: background,
                borderRadius: _radius,
                border: Border.all(color: borderColor, width: borderWidth),
              ),
              child: ClipRRect(
                borderRadius: _radius,
                child: Stack(
                  children: <Widget>[
                    // Inner highlight: 2px white.70 stroke, offset y=1, clipped.
                    Positioned(
                      left: -1,
                      right: -1,
                      top: 0,
                      bottom: -2,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: _radius,
                          border: Border.all(
                            color: V2Color.glassHighlight.withValues(
                              alpha: 0.78,
                            ),
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SizedBox(
                              width: 28,
                              height: 28,
                              child: Center(child: _icon(item, iconColor)),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: V2Type.label12.style(color: textColor),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _icon(V2ControlItem item, Color iconColor) {
    switch (item.phase) {
      case V2ControlPhase.pending:
        return SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(V2Color.accent),
          ),
        );
      case V2ControlPhase.done:
        return V2Icon.named('ic-check', size: 20, color: V2Color.good);
      case V2ControlPhase.idle:
      case V2ControlPhase.fail:
        return Opacity(
          opacity: _blocked ? 0.55 : 1,
          child: V2Icon.named(item.icon, size: 28, color: iconColor),
        );
    }
  }

  static const BorderRadius _radius = BorderRadius.all(Radius.circular(16));
  static const Color _disabledInk = Color(0xFFA8AFBE);
  static const Color _normalFill = Color(0xFFFFFFFF); // 新版白底车控格
  static const Color _disabledFill = Color(0x52FFFFFF); // white .32
  static const Color _disabledEdge = Color(0x80FFFFFF); // white .50
}

/// "画出来不藏掉": unsupported commands stay visible but inert.
class V2UnsupportedRow extends StatelessWidget {
  const V2UnsupportedRow({super.key, this.items = defaults});

  static const List<(String, String)> defaults = <(String, String)>[
    ('天窗', 'ctrl-sunroof'),
    ('后备箱', 'ctrl-trunk'),
    ('前备箱', 'ctrl-frunk'),
    ('驾驶模式', 'ctrl-drive-mode'),
    ('离家', 'ctrl-home'),
  ];

  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (int i = 0; i < items.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: _cell(items[i])),
        ],
      ],
    );
  }

  Widget _cell((String, String) entry) => Semantics(
    label: entry.$1,
    child: Container(
      height: V2ControlGrid.cellHeight,
      decoration: BoxDecoration(
        color: _V2ControlButtonState._disabledFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _V2ControlButtonState._disabledEdge),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Opacity(
            opacity: 0.55,
            child: V2Icon.named(
              entry.$2,
              size: 28,
              color: _V2ControlButtonState._disabledInk,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            entry.$1,
            maxLines: 1,
            style: V2Type.label12.style(
              color: _V2ControlButtonState._disabledInk,
            ),
          ),
        ],
      ),
    ),
  );
}

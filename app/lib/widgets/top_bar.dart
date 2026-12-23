// V2 top bar — Flutter port of the fixed `.v2-head` row in index-v2.html
// (`.v2-head--end`, `.v2-updated`) and AppStore.swift's source badge.
//
// HTML truth: `.v2-head { position: absolute; top: -36px; min-height: 32px;
// display: flex; align-items: center; justify-content: space-between;
// gap: 8px; }` → V2Metrics.topBarHeight = 36, V2Metrics.topBarGap = 8,
// V2Metrics.screenPadding = 16 horizontal insets.
// `.v2-updated { font-size: 11px; font-weight: 500; color: #666F7E;
// line-height: 16px; }` → V2Type.note11 (11 / w500 / 16) / V2Color.text3.
// The three-state source pill comes from `v2SourcePill()` in the HTML and
// AppStore.swift `badgePill`, already ported as V2SourcePill.

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'pill.dart';

/// 36px screen chrome: data-source pill on the left, 「更新于 HH:MM」 on the right.
class V2TopBar extends StatelessWidget {
  const V2TopBar({
    super.key,
    required this.source,
    this.updatedAt,
    this.trailing,
  });

  /// Data source driving the left pill (`.v2-pill-src` / `V2SourcePill`).
  final V2DataSource source;

  /// Last refresh time; `null` hides the caption. Hours/minutes are zero-padded
  /// to two digits, matching the HTML `更新于 HH:MM` string.
  final DateTime? updatedAt;

  /// Optional right-hand widget (e.g. the `.v2-month-chip` month selector),
  /// rendered before the caption so the caption stays last in `.v2-head-r`.
  final Widget? trailing;

  /// Exposed for the showcase/acceptance page and for tests that need the exact
  /// HTML caption text without rebuilding the widget.
  static String formatUpdatedAt(DateTime time) =>
      '更新于 ${_two(time.hour)}:${_two(time.minute)}';

  static String _two(int value) => value.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final DateTime? time = updatedAt;
    return Semantics(
      container: true,
      label: '顶部栏',
      child: SizedBox(
        height: V2Metrics.topBarHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: V2Metrics.screenPadding,
          ),
          child: Row(
            children: <Widget>[
              V2SourcePill(source: source),
              const SizedBox(width: V2Metrics.topBarGap),
              // `justify-content: space-between` / `.v2-head--end`: push the
              // right-hand group (optional trailing + caption) to the end.
              const Spacer(),
              if (trailing != null) ...<Widget>[
                trailing!,
                const SizedBox(width: V2Metrics.topBarGap),
              ],
              if (time != null)
                Text(
                  formatUpdatedAt(time),
                  key: const ValueKey<String>('v2-updated-label'),
                  style: V2Type.note11.style(color: V2Color.text3),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

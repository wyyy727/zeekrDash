// V2 top bar — Flutter port of the fixed `.v2-head` row in index-v2.html
// (`.v2-head--end`, `.v2-updated`) and AppStore.swift's source badge.
//
// Historical Swift reference: `RootView.swift` `ScreenContainer.topBar` was a
// right-aligned HStack: Spacer → trailingAccessory（月份胶囊）→ source pill →
// tailText（「更新于 HH:MM」）. `.v2-head--end` keeps the pill and caption
// together on the right, NOT pinned to opposite edges. Caption is
// `.note11` (11 / w500 / 16) / `V2Color.text3`; pill is `V2SourcePill`.

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'pill.dart';

/// 36px screen chrome: right-aligned `[trailingAccessory] [source pill] [更新于 HH:MM]`.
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
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              // Swift: `Spacer()` first → everything on the right.
              if (trailing != null) ...<Widget>[
                trailing!,
                const SizedBox(width: V2Metrics.topBarGap),
              ],
              V2SourcePill(source: source),
              if (time != null) ...<Widget>[
                const SizedBox(width: V2Metrics.topBarGap),
                Text(
                  formatUpdatedAt(time),
                  key: const ValueKey<String>('v2-updated-label'),
                  style: V2Type.note11.style(color: V2Color.text3),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

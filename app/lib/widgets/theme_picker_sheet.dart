// 外观主题弹层 —— 对应 Ardot「04 主题更换 · 外观主题」底部弹层。

import 'package:material_ui/material_ui.dart';

import '../state/app_scope.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'v2_icon.dart';

Future<void> showAppThemePickerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext sheetContext) => const _ThemePickerSheet(),
  );
}

class _ThemePickerSheet extends StatelessWidget {
  const _ThemePickerSheet();

  @override
  Widget build(BuildContext context) {
    // 订阅 SettingsStore，切换时选中态即时刷新。
    final String currentId = AppScope.settingsOf(context).themeId;
    final double bottomSafe = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 24, 20, 24 + bottomSafe),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '外观主题',
                      style: V2Type.title28
                          .copyWith(size: 18, lineHeight: 24)
                          .style(color: const Color(0xFF16221D)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '三张照片，三种天气，整个副驾一起变',
                      style: V2Type.label11.style(color: V2Color.text3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Semantics(
                button: true,
                label: '关闭主题选择',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF2F5F3),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      '✕',
                      style: TextStyle(fontSize: 12, color: Color(0xFF5E6775)),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          for (final AppPalette p in AppPalettes.all)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ThemeOptionTile(
                palette: p,
                selected: p.id == currentId,
                onTap: () async {
                  final NavigatorState nav = Navigator.of(context);
                  await AppScope.settingsOf(context).setThemeId(p.id);
                  nav.pop();
                },
              ),
            ),
          const SizedBox(height: 4),
          Text(
            '点选即刻切换 · 车控需开启远程车控',
            style: V2Type.legLabel.style(color: V2Color.text3),
          ),
        ],
      ),
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  const _ThemeOptionTile({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: palette.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? palette.tint : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? palette.accent : const Color(0xFFE4ECE8),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset(
                  palette.heroAsset,
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      palette.label,
                      style: V2Type.body15.style(
                        color: const Color(0xFF16221D),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      palette.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: V2Type.legLabel.style(color: V2Color.text3),
                    ),
                  ],
                ),
              ),
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: palette.accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              if (selected)
                V2Icon.named('ic-check', size: 18, color: palette.accent)
              else
                const SizedBox(width: 18, height: 18),
            ],
          ),
        ),
      ),
    );
  }
}

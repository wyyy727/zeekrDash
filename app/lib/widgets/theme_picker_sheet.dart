// 外观主题弹层 —— 绢本四时主题选择（顶部抓握手柄 + 大幅预览缩略图 + 单选圆章）。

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
    final String currentId = AppScope.settingsOf(context).themeId;
    final double bottomSafe = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Colors.white, V2Color.bgTop],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.86,
      ),
      padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottomSafe),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Center(
            child: Container(
              width: 36,
              height: 4.5,
              decoration: BoxDecoration(
                color: const Color(0xFFE0E6E3),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '外观主题',
                      style: V2Type.title28
                          .copyWith(size: 20, lineHeight: 26, tracking: -0.3)
                          .style(color: const Color(0xFF16221D)),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '车模四时山色与全局配色一起换',
                      style: V2Type.label11.style(color: V2Color.text2),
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
                    width: 30,
                    height: 30,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF1F4F2),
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
          const SizedBox(height: 18),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final AppPalette p in AppPalettes.all) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _ThemeOptionTile(
                        key: ValueKey<String>('theme-option-${p.id}'),
                        palette: p,
                        selected: p.id == currentId,
                        onTap: () async {
                          final NavigatorState nav = Navigator.of(context);
                          await AppScope.settingsOf(context).setThemeId(p.id);
                          nav.pop();
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              '点选即刻切换 · 车控需开启远程车控',
              style: V2Type.legLabel.style(color: V2Color.text3),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  const _ThemeOptionTile({
    super.key,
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: selected
                  ? <Color>[palette.tint, Colors.white]
                  : <Color>[Colors.white, const Color(0xFFFCFDFC)],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected
                  ? palette.accent.withValues(alpha: 0.7)
                  : const Color(0xFFE7ECE9),
              width: selected ? 1.5 : 1,
            ),
            boxShadow: selected
                ? <BoxShadow>[
                    BoxShadow(
                      color: palette.accent.withValues(alpha: 0.12),
                      offset: const Offset(0, 6),
                      blurRadius: 16,
                      spreadRadius: -4,
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: <Widget>[
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: selected
                        ? palette.accent.withValues(alpha: 0.35)
                        : Colors.black.withValues(alpha: 0.05),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    palette.heroAsset,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          palette.label,
                          style: V2Type.body15.copyWith(size: 15).style(
                            color: const Color(0xFF16221D),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: palette.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      palette.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: V2Type.legLabel.style(color: V2Color.text2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: selected ? palette.accent : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? palette.accent
                        : const Color(0xFFD5DED9),
                    width: 1.4,
                  ),
                ),
                alignment: Alignment.center,
                child: selected
                    ? V2Icon.named('ic-check', size: 13, color: Colors.white)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

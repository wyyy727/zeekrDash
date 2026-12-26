// 新版底部导航：柔和玉白胶囊 r36 + 细描边 + 双层柔影，激活项为主色微渐变药丸底。
// 4 项固定为：车况 / 行程 / 充电 / 设置（车控融入车况页，数据页已移除）。
// 保持契约：高 62、不使用 BackdropFilter、每项一个 V2Icon 与一个文字。

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';
import 'v2_icon.dart';

@immutable
class V2TabDestination {
  const V2TabDestination({
    required this.id,
    required this.label,
    required this.iconAsset,
  });

  final String id;
  final String label;
  final String iconAsset;
}

abstract final class V2Tabs {
  static const V2TabDestination dashboard = V2TabDestination(
    id: 'dash',
    label: '车况',
    iconAsset: V2Icons.tabDashboard,
  );
  static const V2TabDestination trips = V2TabDestination(
    id: 'trips',
    label: '行程',
    iconAsset: V2Icons.tabTrips,
  );
  static const V2TabDestination charging = V2TabDestination(
    id: 'charges',
    label: '充电',
    iconAsset: V2Icons.tabCharging,
  );

  /// 旧独立车控 tab 已从底栏移除（车控并入车况，更多车控由车况页进入）。
  static const V2TabDestination controls = V2TabDestination(
    id: 'ctrl',
    label: '车控',
    iconAsset: V2Icons.tabControls,
  );
  static const V2TabDestination settings = V2TabDestination(
    id: 'settings',
    label: '设置',
    iconAsset: V2Icons.tabSettings,
  );

  static const List<V2TabDestination> all = <V2TabDestination>[
    dashboard,
    trips,
    charging,
    settings,
  ];
}

class V2TabBar extends StatelessWidget {
  const V2TabBar({
    super.key,
    this.selectedIndex = 0,
    this.onSelected,
    this.destinations = V2Tabs.all,
  });

  final int selectedIndex;
  final ValueChanged<int>? onSelected;
  final List<V2TabDestination> destinations;

  static const double _itemHeight = 54;

  @override
  Widget build(BuildContext context) {
    final BorderRadius pillRadius = BorderRadius.circular(
      V2Metrics.tabBarRadius,
    );
    return SizedBox(
      height: V2Metrics.tabBarHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFCFFFFFF), Color(0xF6FFFFFF)],
          ),
          borderRadius: pillRadius,
          border: Border.all(color: V2Color.tabBarBorder, width: 1),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: V2Color.cardShadowAccent,
              offset: const Offset(0, 10),
              blurRadius: 24,
              spreadRadius: -4,
            ),
            const BoxShadow(
              color: Color(0x0D0F1F17),
              offset: Offset(0, 4),
              blurRadius: 12,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            children: <Widget>[
              for (int i = 0; i < destinations.length; i++)
                Expanded(
                  child: Center(
                    child: _V2TabButton(
                      key: ValueKey<String>(
                        'v2-tab-${destinations[i].id}',
                      ),
                      destination: destinations[i],
                      active: i == selectedIndex,
                      width: 74,
                      height: _itemHeight,
                      onTap: onSelected == null
                          ? null
                          : () => onSelected!(i),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _V2TabButton extends StatefulWidget {
  const _V2TabButton({
    super.key,
    required this.destination,
    required this.active,
    required this.width,
    required this.height,
    required this.onTap,
  });

  final V2TabDestination destination;
  final bool active;
  final double width;
  final double height;
  final VoidCallback? onTap;

  @override
  State<_V2TabButton> createState() => _V2TabButtonState();
}

class _V2TabButtonState extends State<_V2TabButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || widget.onTap == null) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final Color color = widget.active ? V2Color.accent : V2Color.text2;
    final V2MotionPolicy motion = V2MotionPolicy.of(context);
    final bool scalePressed = _pressed && !motion.animationsDisabled;
    return Semantics(
      button: true,
      selected: widget.active,
      label: widget.destination.label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: widget.onTap == null ? null : (_) => _setPressed(true),
        onTapUp: widget.onTap == null ? null : (_) => _setPressed(false),
        onTapCancel: widget.onTap == null ? null : () => _setPressed(false),
        child: AnimatedScale(
          scale: scalePressed ? V2Motion.tabPressedScale : 1.0,
          duration: motion.duration(V2Motion.tabPress),
          curve: motion.curve(V2MotionCurve.easeOut),
          child: Center(
            child: AnimatedContainer(
              duration: motion.duration(const Duration(milliseconds: 220)),
              curve: Curves.easeOutCubic,
              width: widget.active ? widget.width : widget.width - 10,
              height: 50,
              decoration: BoxDecoration(
                gradient: widget.active
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: <Color>[
                          V2Color.tintAccent,
                          Color.alphaBlend(
                            V2Color.accent.withValues(alpha: 0.05),
                            const Color(0xFFFFFFFF),
                          ),
                        ],
                      )
                    : null,
                borderRadius: BorderRadius.circular(25),
                border: widget.active
                    ? Border.all(
                        color: V2Color.accent.withValues(alpha: 0.14),
                        width: 1,
                      )
                    : Border.all(color: Colors.transparent, width: 1),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  AnimatedSlide(
                    offset: widget.active ? const Offset(0, -0.06) : Offset.zero,
                    duration: motion.duration(
                      const Duration(milliseconds: 220),
                    ),
                    curve: Curves.easeOutCubic,
                    child: V2Icon(
                      widget.destination.iconAsset,
                      size: widget.active ? 20.5 : 20,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    widget.destination.label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: V2Type.legLabel
                        .copyWith(
                          size: 10.5,
                          weight: widget.active
                              ? FontWeight.w700
                              : FontWeight.w500,
                        )
                        .style(color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

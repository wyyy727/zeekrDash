import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../shared/formatters.dart';
import '../../state/app_scope.dart';
import '../../state/app_store.dart';
import '../../state/settings_store.dart';
import '../../theme/app_palette.dart';
import '../../theme/tokens.dart';
import '../../widgets/bottom_sheet.dart';
import '../../widgets/count_up.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/theme_picker_sheet.dart';
import '../../widgets/pill.dart';
import '../../widgets/section_header.dart';
import '../../widgets/v2_icon.dart';

/// 设置页 —— 以 `ZeekrDash/Features/Settings/SettingsView.swift` 为准。
///
/// v3 没有服务端 baseURL / API 令牌可配（密钥只走构建期 dart-define），所以
/// Swift 的“服务端连接”区块按 v3 架构删除；账号、权限、关于、高级诊断保留。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.onGoHome});

  final VoidCallback onGoHome;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _showAllCaps = false;
  bool _advancedOpen = false;
  bool _permsExpanded = false;
  final TextEditingController _phone = TextEditingController();
  bool _sending = false;
  String? _loginError;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppStore store = AppScope.of(context);
    final SettingsStore settings = AppScope.settingsOf(context);
    final AppPalette palette = AppPalettes.byId(settings.themeId);
    final Map<String, dynamic>? status = store.vehicleStatus;
    final String plate = '${status?['plateNo'] ?? ''}';
    final double? odo = v2Num(status?['odometerKm']);
    final bool live = store.usesMockClient == false;
    final List<String> caps =
        store.capabilities.entries
            .where((MapEntry<String, dynamic> e) => e.key != 'half_load_260')
            .map((MapEntry<String, dynamic> e) => e.key)
            .toList();
    final List<String> grants = store.permissions
        .where((String p) => permissionLabels.containsKey(p))
        .toList();
    final bool unknownPerms = caps.isEmpty && grants.isEmpty;
    final bool canControl = !unknownPerms &&
        (grants.contains('remote-control') || caps.contains('doorLock'));
    final bool canCharge = !unknownPerms &&
        (grants.contains('charge-manage') || caps.contains('charge'));
    final bool canTrips = !unknownPerms &&
        (caps.contains('trips') ||
            grants.contains('journey-h5-owner') ||
            grants.contains('owner-vehicle-trail'));

    return Column(
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '设置',
                            style: V2Type.title14
                                .copyWith(size: 26, weight: FontWeight.w800, tracking: -0.5, lineHeight: 32)
                                .style(color: V2Color.text1),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'ZeekrDash v3 · 车主与隐私',
                            style: V2Type.label11
                                .copyWith(size: 11, weight: FontWeight.w400)
                                .style(color: V2Color.text2),
                          ),
                        ],
                      ),
                    ),
                    V2SourcePill(source: store.badgeSource),
                  ],
                ),
              ),
              _HeroCard(
                tenantName: '我的极氪',
                plate: plate,
                odometerKm: odo,
                verified: live && !store.needsLogin,
                paintName: store.vehiclePaint.displayName,
                swatchColor: Color(store.vehiclePaint.swatchArgb),
                badgeText: live
                    ? (store.needsLogin ? '未登录' : '已认证')
                    : '演示数据',
                onTap: () {
                  if (store.needsLogin) {
                    widget.onGoHome();
                  } else {
                    store.showToast(
                      plate.isEmpty ? '这台车还没有返回车辆信息' : '当前车辆：$plate',
                    );
                  }
                },
              ),
              const SizedBox(height: 12),
              V2GlassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 11,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const V2SectionHeader(title: '远程车控'),
                    _ToggleCard(
                      icon: 'ctrl-lock',
                      title: '允许 App 下发车辆指令',
                      subtitle: '默认关闭，需与构建开关同时开启才会下发指令',
                      value: settings.commandsEnabled,
                      onChanged: (bool v) =>
                          unawaited(settings.setCommandsEnabled(v)),
                    ),
                    Divider(
                      height: 1,
                      color: V2Color.separator,
                      indent: 44,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '服务端连接',
                            style: V2Type.title14.style(color: V2Color.text1),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: <Widget>[
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: store.needsLogin
                                      ? V2Color.muted
                                      : palette.accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                store.usesMockClient
                                    ? '已连接 · 本地模拟数据'
                                    : store.needsLogin
                                    ? '未连接 · 需要登录账号'
                                    : '已连接 · 真实服务端',
                                style: V2Type.label11
                                    .copyWith(weight: FontWeight.w500)
                                    .style(
                                      color: store.needsLogin
                                          ? V2Color.text3
                                          : palette.accent,
                                    ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _SectionTitle('数据与能力'),
              V2GlassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 4,
                ),
                child: Column(
                  children: <Widget>[
                    _ToggleCard(
                      icon: 'ic-pin',
                      title: '地图与附近充电站',
                      subtitle: store.config.tencentMapKey.isEmpty
                          ? '当前构建未配置腾讯地图 Key，开启也不会显示地图'
                          : '允许用车辆位置换取当前位置、天气与附近充电站',
                      value: settings.mapEnabled,
                      onChanged: (bool v) =>
                          unawaited(settings.setMapEnabled(v)),
                    ),
                    Divider(
                      height: 1,
                      color: V2Color.separator,
                      indent: 44,
                    ),
                    _ToggleCard(
                      icon: 'action-ocr-scan',
                      title: '截图识别账单',
                      subtitle: '允许用截图识别充电金额；关闭后仍可手写补录',
                      value: settings.ocrEnabled,
                      onChanged: (bool v) =>
                          unawaited(settings.setOcrEnabled(v)),
                    ),
                    Divider(
                      height: 1,
                      color: V2Color.separator,
                      indent: 44,
                    ),
                    _ToggleCard(
                      icon: 'ic-bolt',
                      title: '演示数据',
                      subtitle: store.config.isConfigured
                          ? '打开后用本地模拟数据，不访问极氪接口；关闭后切回真实数据源'
                          : '当前构建未填齐密钥，只能使用演示数据',
                      value: store.usesMockClient,
                      enabled: store.config.isConfigured,
                      onChanged: (bool v) async {
                        await settings.setPreferMock(v);
                        await store.handleSettingsChanged();
                        if (!v) await store.refresh(reason: 'settings-live');
                      },
                    ),
                  ],
                ),
              ),
              if (!live) ...<Widget>[
                const SizedBox(height: 12),
                _MockAccountCard(onGoHome: widget.onGoHome),
              ] else if (store.needsLogin) ...<Widget>[
                const SizedBox(height: 12),
                _SectionTitle('账号登录'),
                _LoginCard(
                  controller: _phone,
                  sending: _sending,
                  error: _loginError,
                  onSend: () =>
                      unawaited(_sendCode(store, _phone.text.trim())),
                ),
              ],
              const SizedBox(height: 12),
              V2GlassCard(
                padding: const EdgeInsets.fromLTRB(15, 13, 15, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    V2SectionHeader(
                      title: '车辆权限',
                      trailing: V2MetaTag(label: '${grants.length} 项'),
                    ),
                    const SizedBox(height: 8),
                    _PermRow(
                      label: '车控',
                      status: canControl ? '已授权' : unknownPerms ? '未返回' : '未授权',
                      ok: canControl,
                    ),
                    _PermRow(
                      label: '充电',
                      status: canCharge ? '已授权' : unknownPerms ? '未返回' : '未授权',
                      ok: canCharge,
                    ),
                    _PermRow(
                      label: '定位',
                      status: settings.mapEnabled ? '仅本次查询' : '已隐藏',
                      ok: settings.mapEnabled,
                    ),
                    _PermRow(
                      label: '行程',
                      status: canTrips ? '已授权' : unknownPerms ? '未返回' : '未授权',
                      ok: canTrips,
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          setState(() => _permsExpanded = !_permsExpanded),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: <Widget>[
                            Text(
                              _permsExpanded ? '收起权限明细' : '展开权限明细',
                              style: V2Type.label12.style(
                                color: palette.accent,
                              ),
                            ),
                            const Spacer(),
                            Transform.rotate(
                              angle: _permsExpanded ? -1.5708 : 0,
                              child: V2Icon.named(
                                'ic-chevron',
                                size: 14,
                                color: V2Color.text3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_permsExpanded) ...<Widget>[
                      const SizedBox(height: 4),
                      _CapabilityCard(
                        grants: grants,
                        capabilities: caps,
                        allCaps: _showAllCaps,
                        onToggle: () =>
                            setState(() => _showAllCaps = !_showAllCaps),
                        missingAccess: true,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              V2GlassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 12,
                ),
                onTap: () => unawaited(showAppThemePickerSheet(context)),
                child: Row(
                  children: <Widget>[
                    V2IconBadge(icon: 'ic-sun', size: 34, iconSize: 17, radius: 11),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '外观主题',
                            style: V2Type.body15
                                .copyWith(size: 14)
                                .style(color: V2Color.text1),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '车模山色与全局配色联动 · 当前 ${palette.shortLabel}',
                            style: V2Type.label11
                                .copyWith(size: 10, weight: FontWeight.w400)
                                .style(color: V2Color.text3),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (final AppPalette p in AppPalettes.all)
                          Padding(
                            padding: const EdgeInsets.only(right: 3),
                            child: Container(
                              width: p.id == palette.id ? 12 : 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: p.accent,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 6),
                    V2Icon.named('ic-chevron', size: 14, color: V2Color.text3),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              V2GlassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: palette.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '位置  ${settings.mapEnabled ? '仅本次查询' : '已隐藏'}',
                          style: V2Type.text13m.style(color: V2Color.text1),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Divider(height: 1, color: V2Color.separator),
                    const SizedBox(height: 6),
                    Text(
                      '车辆数据仅存本机，不上传云端',
                      style: V2Type.label11
                          .copyWith(size: 10, weight: FontWeight.w400)
                          .style(color: V2Color.text3),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _AboutCard(
                onLogout: live && !store.needsLogin
                    ? () async {
                        await store.logout();
                        await store.refresh(reason: 'logout');
                      }
                    : null,
              ),
              const SizedBox(height: 12),
              _AdvancedSection(
                open: _advancedOpen,
                onToggle: () =>
                    setState(() => _advancedOpen = !_advancedOpen),
                store: store,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _sendCode(AppStore store, String phone) async {
    if (_sending) return;
    if (phone.length < 6 || phone.length > 16) {
      setState(() => _loginError = '请输入手机号');
      return;
    }
    setState(() {
      _sending = true;
      _loginError = null;
    });
    Map<String, dynamic> result;
    try {
      result = await store.sendSmsCode(phone);
    } catch (_) {
      result = <String, dynamic>{'success': false, 'message': '发送失败，请稍后再试'};
    }
    if (!mounted) return;
    setState(() => _sending = false);
    if (result['success'] != true) {
      final String message = '${result['message'] ?? '验证码发送失败'}';
      setState(() => _loginError = message);
      return;
    }
    final bool? ok = await _showSmsSheet(phone);
    if (ok == true && mounted) {
      widget.onGoHome();
    }
  }

  Future<bool?> _showSmsSheet(String phone) async {
    final TextEditingController code = TextEditingController();
    final ValueNotifier<String?> error = ValueNotifier<String?>(null);
    final ValueNotifier<bool> verifying = ValueNotifier<bool>(false);
    final bool? result = await showV2BottomSheet<bool>(
      context: context,
      title: '输入验证码',
      closeTitle: '取消',
      trailingTitle: '确认登录',
      trailingEnabled: true,
      onTrailing: () {
        final String value = code.text.trim();
        if (value.length < 4 || value.length > 8) {
          error.value = '请输入 4–8 位数字验证码';
        }
      },
      heightRatio: 0.56,
      hugContent: true,
      child: StatefulBuilder(
        builder: (BuildContext context, StateSetter setSheetState) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ValueListenableBuilder<String?>(
                valueListenable: error,
                builder: (BuildContext context, String? err, _) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const SizedBox(height: 4),
                      Text(
                        '验证码已发送至 $phone',
                        style: V2Type.text13.style(color: V2Color.text2),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: code,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        maxLength: 8,
                        style: V2Type.hero26.style(color: V2Color.text1),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: '4 位验证码',
                          filled: true,
                          fillColor: const Color(0x99FFFFFF),
                          contentPadding: const EdgeInsets.symmetric(vertical: 14),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      if (err != null) ...<Widget>[
                        const SizedBox(height: 6),
                        Text(err, style: V2Type.foot11.style(color: V2Color.bad)),
                      ],
                      const SizedBox(height: 18),
                      Material(
                        color: V2Color.accent,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () async {
                            final String value = code.text.trim();
                            if (value.length < 4 || value.length > 8) {
                              error.value = '请输入 4–8 位数字验证码';
                              return;
                            }
                            verifying.value = true;
                            final AppStore store = AppScope.of(context);
                            Map<String, dynamic> res;
                            try {
                              res = await store.verifySmsCode(phone, value);
                            } catch (_) {
                              res = <String, dynamic>{
                                'success': false,
                                'message': '登录失败，请稍后再试',
                              };
                            }
                            if (!context.mounted) return;
                            verifying.value = false;
                            if (res['success'] == true) {
                              if (context.mounted) {
                                Navigator.of(context, rootNavigator: true).pop(true);
                              }
                            } else {
                              error.value = '${res['message'] ?? '验证码不正确或已过期'}';
                            }
                          },
                          child: SizedBox(
                            height: 48,
                            child: ValueListenableBuilder<bool>(
                              valueListenable: verifying,
                              builder: (BuildContext context, bool busy, _) {
                                return Center(
                                  child: busy
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : Text(
                                          '确认登录',
                                          style: V2Type.btn15.style(color: Colors.white),
                                        ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
    code.dispose();
    error.dispose();
    verifying.dispose();
    return result;
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.tenantName,
    required this.plate,
    required this.odometerKm,
    required this.verified,
    required this.badgeText,
    required this.paintName,
    required this.swatchColor,
    required this.onTap,
  });

  final String tenantName;
  final String plate;
  final double? odometerKm;
  final bool verified;
  final String badgeText;
  final String paintName;
  final Color swatchColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final String sub = plate.isEmpty
        ? tenantName
        : 'ZEEKR 001${odometerKm == null ? '' : ' · 已行驶 ${v2Fixed(odometerKm, digits: 0, thousands: true)} km'}';
    return V2GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[V2Color.tintAccent, Colors.white],
        stops: const <double>[0, 0.85],
      ),
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color.lerp(swatchColor, Colors.white, 0.28)!,
                  swatchColor,
                ],
              ),
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: swatchColor.withValues(alpha: 0.35),
                  offset: const Offset(0, 4),
                  blurRadius: 12,
                ),
              ],
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  plate.isEmpty ? tenantName : plate,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V2Type.title14
                      .copyWith(size: 20, weight: FontWeight.w800, tracking: 1.2)
                      .style(color: V2Color.text1),
                ),
                const SizedBox(height: 3),
                if (plate.isNotEmpty && odometerKm != null)
                  V2CountUpText(
                    value: odometerKm,
                    groupThousands: true,
                    formatter: (double v) =>
                        'ZEEKR 001 · 已行驶 ${v2Fixed(v, digits: 0, thousands: true)} km',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: V2Type.label11
                        .copyWith(size: 10.5, weight: FontWeight.w400)
                        .style(color: V2Color.text2),
                  )
                else
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: V2Type.label11
                        .copyWith(size: 10.5, weight: FontWeight.w400)
                        .style(color: V2Color.text2),
                  ),
                const SizedBox(height: 5),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    V2Icon.named('ic-car', size: 11, color: V2Color.accent),
                    const SizedBox(width: 4),
                    Text(
                      '车漆 · $paintName',
                      style: V2Type.label11
                          .copyWith(size: 10, weight: FontWeight.w600)
                          .style(color: V2Color.accent),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          V2MetaTag(
            label: badgeText,
            color: verified ? V2Color.accent : V2Color.text2,
            background: verified
                ? Colors.white
                : V2Color.tintMuted.withValues(alpha: 0.85),
            showDot: true,
          ),
        ],
      ),
    );
  }
}

class _PermRow extends StatelessWidget {
  const _PermRow({
    required this.label,
    required this.status,
    required this.ok,
  });

  final String label;
  final String status;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: ok ? V2Color.accent : V2Color.text3,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: V2Type.label11
                  .copyWith(size: 11.5, weight: FontWeight.w500)
                  .style(color: V2Color.text1),
            ),
          ),
          Text(
            status,
            style: V2Type.label11
                .copyWith(size: 10.5, weight: ok ? FontWeight.w600 : FontWeight.w400)
                .style(color: ok ? V2Color.accent : V2Color.text3),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: V2SectionHeader(title: title),
    );
  }
}

class _ToggleCard extends StatelessWidget {
  const _ToggleCard({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.icon,
  });

  final String title;
  final String subtitle;
  final bool value;
  final bool enabled;
  final void Function(bool) onChanged;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: <Widget>[
          if (icon != null) ...<Widget>[
            V2IconBadge(
              icon: icon!,
              size: 34,
              iconSize: 16,
              radius: 11,
              color: value ? V2Color.accent : V2Color.text2,
              background: value
                  ? V2Color.tintAccent
                  : V2Color.tintMuted.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: V2Type.body15
                      .copyWith(size: 14)
                      .style(color: V2Color.text1),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: V2Type.label11
                      .copyWith(size: 10, lineHeight: 15)
                      .style(color: V2Color.text3),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Opacity(
            opacity: enabled ? 1 : 0.5,
            child: Transform.scale(
              scale: 0.86,
              alignment: Alignment.centerRight,
              child: Switch(
                value: value,
                onChanged: enabled ? onChanged : null,
                activeThumbColor: Colors.white,
                activeTrackColor: V2Color.accent,
                inactiveThumbColor: Colors.white,
                inactiveTrackColor: const Color(0xFFE4EAE6),
                trackOutlineColor: WidgetStateProperty.resolveWith<Color?>((
                  Set<WidgetState> states,
                ) {
                  return states.contains(WidgetState.selected)
                      ? Colors.transparent
                      : const Color(0xFFC4D0C9);
                }),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MockAccountCard extends StatelessWidget {
  const _MockAccountCard({required this.onGoHome});

  final VoidCallback onGoHome;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('当前是演示数据', style: V2Type.body15.style(color: V2Color.text1)),
          const SizedBox(height: 6),
          Text(
            '演示数据无需登录极氪账号，也不会访问真实车辆。要看真实车况，请先在「数据与能力」关闭演示数据并完成账号登录。',
            style: V2Type.label12.copyWith(lineHeight: 18).style(color: V2Color.text3),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: Material(
              color: V2Color.tintAccent,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: onGoHome,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text('回到车况', style: V2Type.label12.style(color: V2Color.accent)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoginCard extends StatelessWidget {
  const _LoginCard({
    required this.controller,
    required this.sending,
    required this.error,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool sending;
  final String? error;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '登录后读取真实车况。建议使用独立的极氪子账号并共享车辆，不要把主账号密码交给第三方工具。',
            style: V2Type.label12.copyWith(lineHeight: 18).style(color: V2Color.text3),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            keyboardType: TextInputType.phone,
            style: V2Type.body15.style(color: V2Color.text1),
            decoration: InputDecoration(
              hintText: '手机号',
              prefixText: '+86  ',
              filled: true,
              fillColor: const Color(0x99FFFFFF),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          if (error != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(error!, style: V2Type.foot11.style(color: V2Color.bad)),
          ],
          const SizedBox(height: 12),
          Material(
            color: V2Color.accent,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: sending ? null : onSend,
              child: SizedBox(
                height: 44,
                child: Center(
                  child: sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text('获取验证码', style: V2Type.button14.style(color: Colors.white)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CapabilityCard extends StatelessWidget {
  const _CapabilityCard({
    required this.grants,
    required this.capabilities,
    required this.allCaps,
    required this.onToggle,
    required this.missingAccess,
  });

  final List<String> grants;
  final List<String> capabilities;
  final bool allCaps;
  final VoidCallback onToggle;
  final bool missingAccess;

  @override
  Widget build(BuildContext context) {
    final List<String> shownCaps = allCaps ? capabilities : capabilities.take(6).toList();
    final List<String> shownGrants = allCaps ? grants : grants.take(8).toList();
    final bool hasMore = capabilities.length > 6 || grants.length > 8;
    return V2GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            shownGrants.isEmpty
                ? '服务端确认这台车没有任何权限包。'
                : '权限包只用于显示和诊断，不代表 App 会绕过权限门控。',
            style: V2Type.label12.copyWith(lineHeight: 18).style(color: V2Color.text3),
          ),
          if (shownGrants.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final String grant in shownGrants)
                  _GrantChip(label: permissionLabels[grant] ?? grant),
              ],
            ),
          ],
          if (shownCaps.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Text('可用能力', style: V2Type.label12.style(color: V2Color.text2)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final String cap in shownCaps)
                  _GrantChip(
                    label: capabilityLabels[cap] ?? cap,
                    muted: missingAccess && false,
                  ),
              ],
            ),
          ],
          if (hasMore) ...<Widget>[
            const SizedBox(height: 10),
            Material(
              color: V2Color.tintAccent,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text(
                    allCaps ? '收起' : '还有 ${(capabilities.length - 6).clamp(0, 999) + (grants.length - 8).clamp(0, 999)} 项',
                    style: V2Type.label12.style(color: V2Color.accent),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GrantChip extends StatelessWidget {
  const _GrantChip({required this.label, this.muted = false});

  final String label;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: muted ? V2Color.tintMuted : V2Color.tintAccent,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xE6FFFFFF), width: 1),
      ),
      child: Text(
        label,
        style: V2Type.label12.style(color: muted ? V2Color.text3 : V2Color.accent),
      ),
    );
  }
}

class _AboutCard extends StatelessWidget {
  const _AboutCard({this.onLogout});

  final Future<void> Function()? onLogout;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '关于 ZeekrDash',
                  style: V2Type.text13m.style(color: V2Color.text1),
                ),
              ),
              if (onLogout != null)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => unawaited(onLogout!()),
                  child: const Text(
                    '退出登录',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: V2Color.bad,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '非官方客户端，仅供个人查询自己的车辆状态。数据来自极氪非官方接口，参考性质，不作为车辆控制或安全决策的唯一依据。',
            style: V2Type.label11
                .copyWith(size: 10.5, weight: FontWeight.w400, lineHeight: 18)
                .style(color: V2Color.text3),
          ),
        ],
      ),
    );
  }
}

class _AdvancedSection extends StatelessWidget {
  const _AdvancedSection({required this.open, required this.onToggle, required this.store});

  final bool open;
  final VoidCallback onToggle;
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return V2GlassCard(
      padding: const EdgeInsets.all(0),
      child: Column(
        children: <Widget>[
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: <Widget>[
                  V2Icon.named('ic-shield', size: 16, color: V2Color.text3),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('高级与调试', style: V2Type.body14m.style(color: V2Color.text2)),
                  ),
                  Icon(
                    open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: V2Color.text3,
                  ),
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Column(
                children: <Widget>[
                  _DiagRow(
                    label: '数据来源',
                    value: store.usesMockClient
                        ? '本地模拟数据'
                        : switch (store.dataMode) {
                            V2DataSource.live => '真实服务端',
                            V2DataSource.offline => '模拟数据（后端不可达）',
                            V2DataSource.needsLogin => '需要登录',
                            V2DataSource.mock => '本地模拟数据',
                          },
                  ),
                  _DiagRow(label: '构建配置完整', value: store.config.isConfigured ? '是' : '否'),
                  _DiagRow(
                    label: '上次刷新',
                    value: store.lastRefresh == null ? '--:--' : v2Time(store.lastRefresh),
                  ),
                  _DiagRow(label: '服务端放行车控', value: store.config.allowCommands ? '已开启' : '未开启'),
                  if (store.config.missingKeys().isNotEmpty)
                    _DiagRow(
                      label: '待配置项',
                      value: store.config.missingKeys().join('、'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DiagRow extends StatelessWidget {
  const _DiagRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 104,
            child: Text(label, style: V2Type.label12.style(color: V2Color.text3)),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: V2Type.label12.style(color: V2Color.text1),
            ),
          ),
        ],
      ),
    );
  }
}

const Map<String, String> permissionLabels = <String, String>{
  'vehicle-share': '车辆分享',
  'vehicle-defence': '车辆守卫',
  'digital-key': '数字钥匙',
  'owner-digital-key': '车主数字钥匙',
  'view-vehicle-location': '查看车辆位置',
  'view-vehicle-album': '查看车辆相册',
  'remote-control': '远程车控',
  'traffic-card-owner': '车主流量卡',
  'digital-key1.0': '数字钥匙 1.0',
  'digital-key2.0': '数字钥匙 2.0',
  'digital-key3.0': '数字钥匙 3.0',
  'charge-manage': '充电管理',
  'ETC-LU-function': 'ETC',
  'VIVO-watch': 'vivo 手表',
  'journey-h5-owner': '行程（H5）',
  'owner-vehicle-trail': '行程轨迹',
  'owner-ai-cloud': 'AI 云',
  'owner-ota-server': 'OTA 升级',
  'ZK_face_recognition': '人脸识别',
  'Rear_seat_ventilation': '后排座椅通风',
};

const Map<String, String> capabilityLabels = <String, String>{
  'doorLock': '车锁',
  'climate': '空调',
  'defrost': '前除霜',
  'wheelHeat': '方向盘加热',
  'seatHeat': '座椅加热',
  'seatVent': '座椅通风',
  'window': '车窗',
  'sentinel': '哨兵',
  'travelPlan': '出行规划',
  'tyrePressure': '胎压',
  'charge': '充电',
  'location': '位置',
  'trips': '行程',
};

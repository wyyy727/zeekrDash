import 'package:flutter/foundation.dart';

/// 设置项的持久化抽象。
///
/// App 侧用 `SecureSettingsStorage`（复用现有 flutter_secure_storage），
/// 测试用 [MemorySettingsStorage]。读/写都是 best-effort：设备钥匙串不可用
/// 时退化为进程内保存，不阻断启动，也不让 UI 收到未捕获异常。
abstract class SettingsStorage {
  Future<Map<String, String>> readAll();
  Future<void> write(String key, String value);
}

class MemorySettingsStorage implements SettingsStorage {
  MemorySettingsStorage([Map<String, String>? initial])
    : _values = <String, String>{...?initial};

  final Map<String, String> _values;

  @override
  Future<Map<String, String>> readAll() async =>
      Map<String, String>.unmodifiable(_values);

  @override
  Future<void> write(String key, String value) async => _values[key] = value;
}

/// v3 设置状态（照 `SettingsView.swift` 结构，删掉服务端连接区块）。
///
/// 明确**不提供** baseURL / apiToken / endpoint 徽章：v3 是 App 直连极氪网关，
/// 密钥只从 `--dart-define` 进 [AppConfig]，没有「服务端地址」这个用户可配项。
class SettingsStore extends ChangeNotifier {
  SettingsStore({SettingsStorage? storage})
    : _storage = storage ?? MemorySettingsStorage();

  static const String keyCommandsEnabled = 'zeekr_dash.v3.settings.commands';
  static const String keyMapEnabled = 'zeekr_dash.v3.settings.map';
  static const String keyOcrEnabled = 'zeekr_dash.v3.settings.ocr';
  static const String keyPreferMock = 'zeekr_dash.v3.settings.preferMock';
  static const String keyThemeId = 'zeekr_dash.v3.settings.theme';
  static const List<String> allKeys = <String>[
    keyCommandsEnabled,
    keyMapEnabled,
    keyOcrEnabled,
    keyPreferMock,
    keyThemeId,
  ];

  final SettingsStorage _storage;

  /// 车控总开关：**默认关**（与 `ALLOW_COMMANDS` 双闸，见 P5）。
  bool commandsEnabled = false;

  /// 地图能力开关（附近站 / 位置卡）。
  bool mapEnabled = true;

  /// OCR 能力开关（充电账单识别）。
  bool ocrEnabled = true;

  /// 用户偏好模拟数据：配置齐全也可强制走 mock。
  bool preferMock = false;

  /// 外观主题 id（默认影棚墨绿），取值见 `AppPalettes.all`。
  String themeId = 'studio';

  bool _loaded = false;
  bool get loaded => _loaded;

  Future<void> load() async {
    if (_loaded) return;
    Map<String, String> raw = <String, String>{};
    try {
      raw = await _storage.readAll();
    } catch (_) {
      // 钥匙串/存储不可用（如无安全上下文的预览环境）时用默认值起屏，
      // 四个开关仍可在本次会话内切换。
      raw = <String, String>{};
    }
    commandsEnabled = _bool(raw[keyCommandsEnabled], commandsEnabled);
    mapEnabled = _bool(raw[keyMapEnabled], mapEnabled);
    ocrEnabled = _bool(raw[keyOcrEnabled], ocrEnabled);
    preferMock = _bool(raw[keyPreferMock], preferMock);
    themeId = _theme(raw[keyThemeId], themeId);
    _loaded = true;
    notifyListeners();
  }

  static bool _bool(String? raw, bool fallback) {
    if (raw == null) return fallback;
    final String value = raw.trim().toLowerCase();
    if (value == 'true' || value == '1') return true;
    if (value == 'false' || value == '0') return false;
    // 损坏的旧值不当作 false，回落到该开关的默认值。
    return fallback;
  }

  Future<void> setCommandsEnabled(bool value) =>
      _set(keyCommandsEnabled, value, (bool v) => commandsEnabled = v);

  Future<void> setMapEnabled(bool value) =>
      _set(keyMapEnabled, value, (bool v) => mapEnabled = v);

  Future<void> setOcrEnabled(bool value) =>
      _set(keyOcrEnabled, value, (bool v) => ocrEnabled = v);

  /// 切换模拟数据偏好；由宿主在切换后调用 `AppStore.refresh()`。
  Future<void> setPreferMock(bool value) =>
      _set(keyPreferMock, value, (bool v) => preferMock = v);

  static const Set<String> _themeIds = <String>{'studio', 'river', 'snow'};

  static String _theme(String? raw, String fallback) {
    final String value = (raw ?? '').trim();
    return _themeIds.contains(value) ? value : fallback;
  }

  Future<void> setThemeId(String value) async {
    final String normalized = _theme(value, themeId);
    if (normalized == themeId) return;
    themeId = normalized;
    notifyListeners();
    await _storage.write(keyThemeId, normalized);
  }

  Future<void> _set(String key, bool value, void Function(bool) apply) async {
    apply(value);
    notifyListeners();
    await _storage.write(key, value ? 'true' : 'false');
  }
}

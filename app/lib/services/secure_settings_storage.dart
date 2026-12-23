import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../state/settings_store.dart';

/// 设置持久化：复用已有 flutter_secure_storage（iOS Keychain / Android Keystore）。
///
/// 读/写失败（安全存储不可用、Web 预览无安全上下文等）时自动退化为进程内
/// 内存值：UI 不崩溃、不弹错，本次会话内开关仍然生效，只是重启后不保留。
class SecureSettingsStorage implements SettingsStorage {
  SecureSettingsStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final Map<String, String> _memory = <String, String>{};

  @override
  Future<Map<String, String>> readAll() async {
    final Map<String, String> values = <String, String>{};
    try {
      for (final String key in SettingsStore.allKeys) {
        final String? raw = await _storage.read(key: key);
        if (raw != null) values[key] = raw;
      }
      // 持久化值优先；本次会话里写失败的项由内存值兜底。
      for (final String key in SettingsStore.allKeys) {
        if (!values.containsKey(key) && _memory.containsKey(key)) {
          values[key] = _memory[key]!;
        }
      }
    } catch (_) {
      // 读取失败：完全使用内存副本（含本次会话已切换的值）。
      values.addAll(_memory);
    }
    return Map<String, String>.unmodifiable(values);
  }

  @override
  Future<void> write(String key, String value) async {
    _memory[key] = value;
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {
      // 写失败不回滚内存值：开关本次会话生效，重启后回到默认值。
    }
  }
}

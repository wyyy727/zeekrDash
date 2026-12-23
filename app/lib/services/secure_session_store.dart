import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:zeekr_core/app_state.dart';

/// 会话持久化：iOS Keychain / Android Keystore（经 flutter_secure_storage）。
///
/// v3 不写明文 `session.json`；key 与 token 都只经过系统加密存储。
/// 本类不打印任何会话内容；损坏的旧值直接清除并当作未登录处理。
class SecureSessionStore implements SessionStore {
  SecureSessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String storageKey = 'zeekr_dash.v3.session';

  final FlutterSecureStorage _storage;

  @override
  Future<Map<String, dynamic>?> read() async {
    final raw = await _storage.read(key: storageKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // 落到下面统一清理，不把解析细节或原文写进日志。
    }
    await _storage.delete(key: storageKey);
    return null;
  }

  @override
  Future<void> write(Map<String, dynamic> session) async {
    await _storage.write(key: storageKey, value: jsonEncode(session));
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: storageKey);
  }
}

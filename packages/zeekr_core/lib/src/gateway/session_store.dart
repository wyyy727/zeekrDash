/// 会话持久化抽象。
///
/// v3 不写明文 `session.json`：App 层用 `flutter_secure_storage`
/// （iOS Keychain / Android Keystore）实现本接口；测试用 [MemorySessionStore]。
abstract class SessionStore {
  Future<Map<String, dynamic>?> read();
  Future<void> write(Map<String, dynamic> session);
  Future<void> clear();
}

/// 仅内存保存（不落盘），用于单测与临时真 key 冒烟。
class MemorySessionStore implements SessionStore {
  MemorySessionStore([Map<String, dynamic>? initial])
    : _session = initial == null ? null : Map<String, dynamic>.of(initial);

  Map<String, dynamic>? _session;

  @override
  Future<Map<String, dynamic>?> read() async =>
      _session == null ? null : Map<String, dynamic>.of(_session!);

  @override
  Future<void> write(Map<String, dynamic> session) async {
    _session = Map<String, dynamic>.of(session);
  }

  @override
  Future<void> clear() async {
    _session = null;
  }
}

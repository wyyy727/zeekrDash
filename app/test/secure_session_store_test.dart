import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zeekr_dash/services/secure_session_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('写入后能读回同一份会话，clear 后为未登录', () async {
    final store = SecureSessionStore();
    expect(await store.read(), isNull);

    final session = <String, dynamic>{
      'gw1_jwt': 'synthetic-gw1',
      'gw3_token': 'synthetic-gw3',
      'active_vin': 'L6TDEMOCK00000001',
      'expires_at': 1893456000,
    };
    await store.write(session);
    expect(await store.read(), session);

    await store.clear();
    expect(await store.read(), isNull);
  });

  test('底层损坏或非对象 JSON：当作未登录并清除，不抛异常', () async {
    FlutterSecureStorage.setMockInitialValues({
      SecureSessionStore.storageKey: '{not-json',
    });
    final store = SecureSessionStore();
    expect(await store.read(), isNull);

    FlutterSecureStorage.setMockInitialValues({
      SecureSessionStore.storageKey: '[1,2,3]',
    });
    expect(await store.read(), isNull);
    final raw = await const FlutterSecureStorage().read(
      key: SecureSessionStore.storageKey,
    );
    expect(raw, isNull);
  });
}

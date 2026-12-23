import 'package:test/test.dart';
import 'package:zeekr_core/zeekr_core.dart';

void main() {
  group('Python ↔ Dart 签名对拍（向量由 server/.venv 的 zeekr_signing.py 生成）', () {
    const headers = {
      'X-APP-ID': 'ZEEKRCNCH001M0001',
      'Content-Type': 'application/json; charset=utf-8',
      'X-API-SIGNATURE-NONCE': 'N1',
      'X-TIMESTAMP': '1700000000123',
      'X-API-SIGNATURE-VERSION': '2.0',
      'X-PROJECT-ID': 'ZEEKR',
      'Authorization': 'Bearer test',
      'Accept-Language': 'en-US',
      'X-VIN': 'ENCEXAMPLE',
      'X-DEVICE-ID': 'dev-1',
      'X-PLATFORM': 'APP',
      'User-Agent': 'ignored',
    };
    const query = {'b': 'x y', 'a': '2'};
    const body = '{"k":"v","n":1}';
    const canonical =
        'accept-language:en-US\nauthorization:Bearer test\n'
        'content-type:application/json; charset=utf-8\n'
        'x-api-signature-nonce:N1\nx-api-signature-version:2.0\n'
        'x-app-id:ZEEKRCNCH001M0001\nx-device-id:dev-1\nx-platform:APP\n'
        'x-project-id:ZEEKR\nx-timestamp:1700000000123\nx-vin:ENCEXAMPLE\n'
        'a=2&b=x y\nBP2dDmlTgSA789F+24i78A==\nPOST\n/sample/path';

    test('GW1 SHA1：排序后拼接', () {
      expect(
        signGw1('1700000000123', 12345678, ZeekrConfig.defaultCaSecret),
        '33c6e56b0328c3466a2e4588af53ee7833455408',
      );
    });

    test('GW3 canonical string 与签名逐字节一致', () {
      expect(
        buildGw3StringToSign(
          'POST',
          '/sample/path',
          headers,
          query: query,
          body: body,
        ),
        canonical,
      );
      expect(
        signGw3(
          'test-prod-secret',
          'POST',
          '/sample/path',
          headers,
          query: query,
          body: body,
        ),
        'IQG2UwVDXEh6SiiMX6M906w12gEx1XUqkJdZlN2b5D8=',
      );
    });

    test('GW2 HMAC-SHA1 hex（历史回退）', () {
      final h = signGw2(
        hmacAccessKey: 'test-hmac-key',
        hmacSecretKey: 'test-secret',
        method: 'GET',
        path: '/foo',
        query: const {'z': '1', 'a': '2'},
        body: '{"a":1}',
        timestampMs: 1700000000000,
        nonce: 'fixed-nonce',
      );
      expect(h['X-SIGNATURE'], '72d93c729a8f9b46f6ac5ad61dadc1b840a6a64b');
      expect(h['X-HMAC-ACCESS-KEY'], 'test-hmac-key');
    });

    test('AES-128-CBC VIN 加密与解密对拍', () {
      const encrypted = 'TOsLSxU8DbjuTLOwNUQR19eALmlG9Oqamy8ckTMLMAM=';
      expect(
        encryptVin(
          'L6TDEMOCK00000001',
          '0123456789abcdefEXTRA',
          'abcdef0123456789EXTRA',
        ),
        encrypted,
      );
      expect(
        decryptVin(encrypted, '0123456789abcdefEXTRA', 'abcdef0123456789EXTRA'),
        'L6TDEMOCK00000001',
      );
    });

    test('车控体结构：serviceParameters 嵌在 setting 内', () {
      expect(buildControlBody('RDL', 'LOCK', 'true'), {
        'command': 'start',
        'serviceId': 'RDL',
        'setting': {
          'serviceParameters': [
            {'key': 'LOCK', 'value': 'true'},
          ],
        },
      });
    });

    test('指令可信度分级：已验证 8 条，未验证 10 条全部拒绝上真车', () {
      expect(commandMap.length, 18);
      expect(unverifiedCommands.length, 10);
      expect(isVerifiedCommand('lock'), isTrue);
      expect(isVerifiedCommand('closeWindows'), isFalse);
      expect(isVerifiedCommand('defrost'), isFalse);
      expect(isSupportedCommand('lock'), isTrue);
      expect(isSupportedCommand('unknown'), isFalse);
    });
  });
}

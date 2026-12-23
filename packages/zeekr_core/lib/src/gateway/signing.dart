import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:pointycastle/export.dart';

import 'endpoints.dart';

// ───────────────────────── 客户端身份常量（与 Python 对齐） ─────────────────────────

const String gw1AppCode = 'toc_android_zeekrapp';
const String gw1AppType = 'android';
const String gw1Platform = 'ANDROID';
const String gw1UserAgent = 'okhttp/4.12.0';
const String gw1AcceptLanguage = 'zh-Hans-CN;q=1, en-CN;q=0.9';
const String gw1DeviceModel = 'Android SDK built for arm64';
const String gw1DeviceSdk = '26';
const String appVersion = '5.0.7';
const String appOsVersion = '18.5';
const String gw1CaKey = 'APP-SIGN-SECRET-KEY';
const String loginDeviceId = 'Apple-iPhone-18.5-iOS';

const String gw3AppId = 'ZEEKRCNCH001M0001';
const String gw3SignatureVersion = '2.0';
const String gw3AppidHeader = 'ONEX97FB91F061405';
const String gw3ProjectId = 'ZEEKR';
const String gw3AcceptLanguage = 'en-US';
const String gw3UserAgent = 'okhttp/4.12.0';
const String gw3SignedHeaders =
    'x-app-id,content-type,x-api-signature-nonce,x-timestamp,'
    'x-api-signature-version,x-project-id,authorization,accept-language,x-vin,x-device-id,x-platform';
const Set<String> gw3Whitelist = {
  'x-app-id',
  'content-type',
  'x-api-signature-nonce',
  'x-timestamp',
  'x-api-signature-version',
  'x-project-id',
  'authorization',
  'accept-language',
  'x-vin',
  'x-device-id',
  'x-platform',
};

final math.Random _secureRandom = math.Random.secure();

int _nowMs() => DateTime.now().millisecondsSinceEpoch;

/// 小写、带横线的 UUID v4，等价 Python `uuid.uuid4()`。
String generateUuidV4() {
  final bytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20)}';
}

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

String _md5Hex(List<int> bytes) => _hex(crypto.md5.convert(bytes).bytes);

/// 紧凑 JSON，等价 Python `json.dumps(..., ensure_ascii=False, separators=(",", ":"))`。
String compactJson(Object? value) => jsonEncode(value);

// ───────────────────────── GW1 客户端认证（登录/短信/附近站） ─────────────────────────

/// `sha1("".join(sorted([ts, str(nonce), caSecret])))` 的十六进制。
String signGw1(String timestamp, int nonce, String caSecret) {
  final parts = [timestamp, '$nonce', caSecret]..sort();
  return crypto.sha1.convert(utf8.encode(parts.join())).toString();
}

Map<String, String> buildGw1Headers({
  String caSecret = 'MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQCz09z6e9WOcNq+nUMX8Vq1Xe2EmJxuR3XbtureDCS90dfkok',
  String deviceId = '',
  String authorization = '',
  int? timestampMs,
  int? nonce,
}) {
  final ts = '${timestampMs ?? _nowMs()}';
  final nonceValue = nonce ?? _secureRandom.nextInt(100000000);
  return {
    'app_code': gw1AppCode,
    'app_type': gw1AppType,
    'app_version': appVersion,
    'platform': gw1Platform,
    'phone_model': gw1DeviceModel,
    'phone_version': gw1DeviceSdk,
    'workspaceId': 'prod',
    'x_gray_code': '',
    'User-Agent': gw1UserAgent,
    'request-original': 'zeekr-app',
    'Accept-Language': gw1AcceptLanguage,
    'Accept-Encoding': 'gzip',
    'Content-Type': 'application/json; charset=UTF-8',
    'x_ca_secret': caSecret,
    'x_ca_key': gw1CaKey,
    'x_ca_timestamp': ts,
    'x_ca_nonce': '$nonceValue',
    'x_ca_sign': signGw1(ts, nonceValue, caSecret),
    'device_id': deviceId.isNotEmpty
        ? deviceId
        : generateUuidV4().replaceAll('-', ''),
    'Authorization': authorization,
  };
}

// ───────────────────────── GW3 签名（HMAC-SHA256 / Base64） ─────────────────────────

String _escapeQueryValue(String value) =>
    value.replaceAll('*', '%2A').replaceAll('%2F', '/').replaceAll('%3F', '?');

/// 四段拼接：白名单头 + query + body(md5 base64) + METHOD + "\n" + path。
String buildGw3StringToSign(
  String method,
  String path,
  Map<String, String> headers, {
  Map<String, String>? query,
  String? body,
}) {
  final lines = StringBuffer();
  final keys = headers.keys.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  for (final key in keys) {
    final lower = key.toLowerCase();
    if (!gw3Whitelist.contains(lower)) continue;
    final value = headers[key] ?? '';
    if ((lower == 'x-vin' || lower == 'authorization') && value.isEmpty) {
      continue;
    }
    lines.write('$lower:$value\n');
  }

  if (query != null && query.isNotEmpty) {
    final escaped = query.map((k, v) => MapEntry(k, _escapeQueryValue(v)));
    final qKeys = escaped.keys.toList()..sort();
    lines.write('${qKeys.map((k) => '$k=${escaped[k]}').join('&')}\n');
  }

  final contentType = (headers['Content-Type'] ?? headers['content-type'] ?? '')
      .toLowerCase();
  if (body != null && contentType.contains('application/json')) {
    final digest = crypto.md5.convert(utf8.encode(body)).bytes;
    lines.write('${base64Encode(digest)}\n');
  }

  lines.write('${method.toUpperCase()}\n$path');
  return lines.toString();
}

String signGw3(
  String prodSecret,
  String method,
  String path,
  Map<String, String> headers, {
  Map<String, String>? query,
  String? body,
}) {
  final canonical = buildGw3StringToSign(
    method,
    path,
    headers,
    query: query,
    body: body,
  );
  final digest = crypto.Hmac(
    crypto.sha256,
    utf8.encode(prodSecret),
  ).convert(utf8.encode(canonical)).bytes;
  return base64Encode(digest);
}

Map<String, String> buildGw3Headers({
  required String prodSecret,
  required String method,
  required String path,
  Map<String, String>? query,
  String? body,
  String? authorization,
  String? encryptedVin,
  String deviceId = '',
  int? timestampMs,
  String? nonce,
}) {
  final headers = <String, String>{
    'X-APP-ID': gw3AppId,
    'X-API-SIGNATURE-VERSION': gw3SignatureVersion,
    'X-TIMESTAMP': '${timestampMs ?? _nowMs()}',
    'X-API-SIGNATURE-NONCE': nonce ?? generateUuidV4(),
    'X-PROJECT-ID': gw3ProjectId,
    'X-DEVICE-ID': deviceId.isNotEmpty
        ? deviceId
        : generateUuidV4().replaceAll('-', ''),
    'X-PLATFORM': 'APP',
    'Accept-Language': gw3AcceptLanguage,
    'Content-Type': 'application/json; charset=utf-8',
    'AppId': gw3AppidHeader,
    'X-P': 'Android',
    'X-APP-OS-VERSION': appOsVersion,
    'Accept-Encoding': 'gzip',
    'User-Agent': gw3UserAgent,
  };
  if (authorization != null && authorization.isNotEmpty) {
    headers['Authorization'] = authorization;
  }
  if (encryptedVin != null && encryptedVin.isNotEmpty) {
    headers['X-VIN'] = encryptedVin;
  }
  headers['X-SIGNATURE'] = signGw3(
    prodSecret,
    method,
    path,
    headers,
    query: query,
    body: body,
  );
  return headers;
}

// ───────────────────────── GW2 历史回退（HMAC-SHA1 / hex） ─────────────────────────

/// 返回需要附加到请求头的签名字段；timestamp/nonce 可注入以便单测。
Map<String, String> signGw2({
  required String hmacAccessKey,
  required String hmacSecretKey,
  required String method,
  required String path,
  Map<String, String>? query,
  String? body,
  int? timestampMs,
  String? nonce,
}) {
  final ts = '${timestampMs ?? _nowMs()}';
  final queryPart = query == null || query.isEmpty
      ? ''
      : (query.keys.toList()..sort()).map((k) => '$k=${query[k]}').join('&');
  final bodyMd5 = body != null && body.isNotEmpty
      ? _md5Hex(utf8.encode(body))
      : '';
  final stringToSign = [
    'x-hmac-access-key:$hmacAccessKey',
    queryPart,
    bodyMd5,
    method.toUpperCase(),
    path,
  ].join('\n');
  final signature = _hex(
    crypto.Hmac(
      crypto.sha1,
      utf8.encode(hmacSecretKey),
    ).convert(utf8.encode(stringToSign)).bytes,
  );
  return {
    'X-HMAC-ACCESS-KEY': hmacAccessKey,
    'X-TIMESTAMP': ts,
    'X-NONCE': nonce ?? generateUuidV4(),
    'X-SIGNATURE': signature,
    'Content-Type': 'application/json; charset=utf-8',
    'User-Agent': 'ZeekrApp/5.0.7 (iPhone; iOS 18.5)',
  };
}

// ───────────────────────── AES-128-CBC / PKCS7 / Base64 ─────────────────────────

/// 加密 VIN，用于 GW3 的 X-VIN 头。校验规则与 Python 一致。
String encryptVin(String vin, String vinKey, String vinIv) {
  final keyBytes = utf8.encode(vinKey);
  final ivBytes = utf8.encode(vinIv);
  if (keyBytes.length < 16) {
    throw ArgumentError('ZEEKR_VIN_KEY 至少需要 16 字节，当前 ${keyBytes.length} 字节');
  }
  if (ivBytes.length < 16) {
    throw ArgumentError('ZEEKR_VIN_IV 至少需要 16 字节，当前 ${ivBytes.length} 字节');
  }
  if (vin.isEmpty) throw ArgumentError('VIN 不能为空');
  if (vin.codeUnits.any((c) => c > 127)) {
    throw ArgumentError('VIN 必须是 ASCII 字符，否则网关无法解密');
  }

  final key = Uint8List.fromList(keyBytes.sublist(0, 16));
  final iv = Uint8List.fromList(ivBytes.sublist(0, 16));
  final cipher = PaddedBlockCipherImpl(
    PKCS7Padding(),
    CBCBlockCipher(AESEngine()),
  );
  cipher.init(
    true,
    PaddedBlockCipherParameters<CipherParameters?, CipherParameters?>(
      ParametersWithIV<KeyParameter>(KeyParameter(key), iv),
      null,
    ),
  );
  final out = cipher.process(Uint8List.fromList(utf8.encode(vin)));
  return base64Encode(out);
}

/// 解密（仅测试/诊断使用；PKCS7 去填充）。
String decryptVin(String ciphertextBase64, String vinKey, String vinIv) {
  final key = Uint8List.fromList(utf8.encode(vinKey).sublist(0, 16));
  final iv = Uint8List.fromList(utf8.encode(vinIv).sublist(0, 16));
  final cipher = PaddedBlockCipherImpl(
    PKCS7Padding(),
    CBCBlockCipher(AESEngine()),
  );
  cipher.init(
    false,
    PaddedBlockCipherParameters<CipherParameters?, CipherParameters?>(
      ParametersWithIV<KeyParameter>(KeyParameter(key), iv),
      null,
    ),
  );
  final out = cipher.process(
    Uint8List.fromList(base64Decode(ciphertextBase64)),
  );
  return utf8.decode(out);
}

// ───────────────────────── RSA / PKCS#1 v1.5 密码加密 ─────────────────────────

String encryptPassword(String password, String publicKeyB64) {
  final pem = publicKeyB64.trim();
  final pkcs1 = pem.contains('BEGIN RSA PUBLIC KEY');
  final body = pem
      .split('\n')
      .where(
        (line) => !line.trim().startsWith('-----') && line.trim().isNotEmpty,
      )
      .join();
  if (body.isEmpty) throw ArgumentError('公钥为空');
  final der = base64Decode(body);
  final (n, e) = _parseRsaPublicKey(der, pkcs1: pkcs1);

  final message = Uint8List.fromList(utf8.encode(password));
  final k = (n.bitLength + 7) >> 3;
  if (message.length > k - 11) throw ArgumentError('密码过长，超出 RSA 可加密长度');
  final psLength = k - message.length - 3;
  final em = Uint8List(k);
  em[0] = 0x00;
  em[1] = 0x02;
  for (var i = 0; i < psLength; i++) {
    var b = 0;
    while (b == 0) {
      b = _secureRandom.nextInt(256);
    }
    em[2 + i] = b;
  }
  em[2 + psLength] = 0x00;
  em.setRange(3 + psLength, k, message);

  final m = _bytesToBigInt(em);
  final c = m.modPow(e, n);
  final out = Uint8List(k);
  var value = c;
  for (var i = k - 1; i >= 0; i--) {
    out[i] = (value & BigInt.from(0xff)).toInt();
    value = value >> 8;
  }
  return base64Encode(out);
}

BigInt _bytesToBigInt(Uint8List bytes) {
  var result = BigInt.zero;
  for (final b in bytes) {
    result = (result << 8) | BigInt.from(b);
  }
  return result;
}

(BigInt, BigInt) _parseRsaPublicKey(Uint8List der, {required bool pkcs1}) {
  var top = _DerReader(der).readSequence();
  if (!pkcs1) {
    top.readSequence(); // AlgorithmIdentifier
    final bitString = top.readTlv();
    if (bitString.tag != 0x03) throw ArgumentError('公钥 BIT STRING 缺失');
    top = _DerReader(Uint8List.sublistView(bitString.value, 1)).readSequence();
  }
  final n = top.readInteger();
  final e = top.readInteger();
  return (n, e);
}

class _Tlv {
  _Tlv(this.tag, this.value);
  final int tag;
  final Uint8List value;
}

class _DerReader {
  _DerReader(this.bytes);
  final Uint8List bytes;
  int offset = 0;

  _Tlv readTlv() {
    if (offset >= bytes.length) throw ArgumentError('DER 数据不完整');
    final tag = bytes[offset++];
    var length = bytes[offset++];
    if (length & 0x80 != 0) {
      final count = length & 0x7f;
      if (count == 0 || count > 4 || offset + count > bytes.length) {
        throw ArgumentError('DER 长度非法');
      }
      length = 0;
      for (var i = 0; i < count; i++) {
        length = (length << 8) | bytes[offset++];
      }
    }
    if (offset + length > bytes.length) throw ArgumentError('DER 长度越界');
    final value = Uint8List.sublistView(bytes, offset, offset + length);
    offset += length;
    return _Tlv(tag, value);
  }

  _DerReader readSequence() {
    final tlv = readTlv();
    if (tlv.tag != 0x30) throw ArgumentError('DER SEQUENCE 缺失');
    return _DerReader(tlv.value);
  }

  BigInt readInteger() {
    final tlv = readTlv();
    if (tlv.tag != 0x02 || tlv.value.isEmpty) {
      throw ArgumentError('DER INTEGER 缺失');
    }
    return _bytesToBigInt(tlv.value);
  }
}

// ───────────────────────── 车控指令表（18 = 已验证 8 + 未验证 10） ─────────────────────────

class ServiceID {
  ServiceID._();

  static const String lock = 'RDL';
  static const String unlock = 'RDU';
  static const String climate = 'ZAF';
  static const String window = 'RWS';
  static const String hornLight = 'RHL';
  static const String charge = 'RCS';
}

class ServiceIDUnverified {
  ServiceIDUnverified._();

  static const String defrost = 'ZDF';
  static const String wheelHeat = 'ZWH';
  static const String seatHeat = 'ZSH';
  static const String seatVent = 'ZSV';
  static const String sunshade = 'ZSR';
  static const String sentinel = 'ZSM';
  static const String tripPlan = 'ZAF';
}

class CommandSpec {
  const CommandSpec(this.serviceId, this.key, this.value);
  final String serviceId;
  final String key;

  /// 与 Python `zeekr_signing.py` 一致：serviceParameters 的 value 是字符串
  /// （`"true"` / `"false"`），不是 JSON bool。
  final String value;
}

/// 顺序与 Python 字典一致。
final Map<String, CommandSpec> commandMap = Map.unmodifiable({
  'lock': const CommandSpec(ServiceID.lock, 'LOCK', 'true'),
  'unlock': const CommandSpec(ServiceID.unlock, 'UNLOCK', 'true'),
  'climateOn': const CommandSpec(ServiceID.climate, 'AC', 'true'),
  'climateOff': const CommandSpec(ServiceID.climate, 'AC', 'false'),
  'flash': const CommandSpec(ServiceID.hornLight, 'rhl', 'light-flash'),
  'honk': const CommandSpec(ServiceID.hornLight, 'rhl', 'light-horn'),
  'chargeStart': const CommandSpec(ServiceID.charge, 'RCS', 'start'),
  'chargeStop': const CommandSpec(ServiceID.charge, 'RCS', 'stop'),
  'closeWindows': const CommandSpec(ServiceID.window, 'RWS', 'close'),
  'defrost': const CommandSpec(ServiceIDUnverified.defrost, 'DF', 'true'),
  'wheelHeat': const CommandSpec(ServiceIDUnverified.wheelHeat, 'WH', 'true'),
  'seatHeat': const CommandSpec(ServiceIDUnverified.seatHeat, 'SH', 'true'),
  'ventSeat': const CommandSpec(ServiceIDUnverified.seatVent, 'SV', 'true'),
  'sunshade': const CommandSpec(ServiceIDUnverified.sunshade, 'SR', 'true'),
  'sentinel': const CommandSpec(ServiceIDUnverified.sentinel, 'SM', 'true'),
  'tripPlan': const CommandSpec(ServiceIDUnverified.tripPlan, 'TP', 'true'),
  'carFinder': const CommandSpec(ServiceID.hornLight, 'rhl', 'car-finder'),
  'refresh': const CommandSpec(ServiceID.hornLight, 'rhl', 'noop'),
});

/// 仅这 10 条在 live 模式被拒绝（其余 8 条验证过）。
const Set<String> unverifiedCommands = {
  'closeWindows',
  'defrost',
  'wheelHeat',
  'seatHeat',
  'ventSeat',
  'sunshade',
  'sentinel',
  'tripPlan',
  'carFinder',
  'refresh',
};

bool isSupportedCommand(String command) => commandMap.containsKey(command);

/// 口径：在 COMMAND_MAP 中 且 不在 UNVERIFIED_COMMANDS 中。
bool isVerifiedCommand(String command) =>
    commandMap.containsKey(command) && !unverifiedCommands.contains(command);

Map<String, dynamic> buildControlBody(
  String serviceId,
  String key,
  dynamic value,
) {
  return {
    'command': 'start',
    'serviceId': serviceId,
    'setting': {
      'serviceParameters': [
        {'key': key, 'value': value},
      ],
    },
  };
}

/// 注解用途：确认错误码常量随包公开，便于上层分支处理。
const String errorLoggedInElsewhere = GatewayErrorCodes.loggedInElsewhere;
const String errorUnauthorized = GatewayErrorCodes.unauthorized;
const String errorSignatureOrVin = GatewayErrorCodes.signatureOrVin;

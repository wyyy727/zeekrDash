import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:pointycastle/export.dart';

import '../json_types.dart';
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

// ───────── 车控指令表（对照官方 APK v5.1.3 字节码逐项核实，见 docs/zeekr-vehicle-control-apk-audit.md） ─────────

class ServiceID {
  ServiceID._();

  static const String lock = 'RDL';
  static const String unlock = 'RDU';
  static const String climate = 'ZAF';
  static const String environment = 'RCE';
  static const String window = 'RWS';
  static const String hornLight = 'RHL';
  static const String charge = 'RCS';
  static const String remoteSwitch = 'RSM';
}

/// 一条官方车控指令的默认规格。
///
/// - [command]：官方 `RemoteControlReq.command`，可为 `'start'` / `'stop'` / `''`（空串）。
/// - [parameters]：`setting.serviceParameters`，`value` 保留 Java 原始类型
///   （String → JSON 字符串、Boolean → JSON bool、Integer → JSON int）。
/// - [scheduledDurationMinutes]：非空时写入 `operationScheduling.duration = 分钟 * 6`
///   （官方以 10 秒为调度刻度，且 RCE 关闭类指令不带调度字段）。
class CommandSpec {
  const CommandSpec(
    this.serviceId,
    this.command,
    this.parameters, {
    this.endpoint = Endpoints.gw3RemoteControl,
    this.scheduledDurationMinutes,
  });

  final String serviceId;
  final String command;
  final List<Map<String, Object?>> parameters;
  final String endpoint;
  final int? scheduledDurationMinutes;
}

List<Map<String, Object?>> _p(List<List<Object?>> rows) => [
  for (final row in rows) {'key': row[0]!, 'value': row[1]},
];

final Map<String, CommandSpec> commandMap = Map.unmodifiable({
  'lock': CommandSpec(
    ServiceID.lock,
    'start',
    _p([
      ['door', 'all'],
    ]),
  ),
  'unlock': CommandSpec(
    ServiceID.unlock,
    'start',
    _p([
      ['door', 'all'],
    ]),
  ),
  // 默认走 ZAF 新空调；非 ZAF 车型可在 params 传 mode:'rce' 走 RCE 传统空调。
  'climateOn': CommandSpec(
    ServiceID.climate,
    '',
    _p([
      ['AC', true],
      ['AC.temp', '22.0'],
      ['AC.duration', 15],
    ]),
  ),
  'climateOff': CommandSpec(
    ServiceID.climate,
    '',
    _p([
      ['AC', false],
    ]),
  ),
  'flash': CommandSpec(
    ServiceID.hornLight,
    '',
    _p([
      ['rhl', 'light-flash'],
    ]),
  ),
  'honk': CommandSpec(
    ServiceID.hornLight,
    '',
    _p([
      ['rhl', 'horn'],
    ]),
  ),
  // 官方单条「闪灯鸣笛」（CmdFindCar.FLASH_HORN / HornAndLight.HORN_LIGHT）。
  'flashHonk': CommandSpec(
    ServiceID.hornLight,
    '',
    _p([
      ['rhl', 'horn-light-flash'],
    ]),
  ),
  'chargeStart': CommandSpec(
    ServiceID.charge,
    'start',
    _p([
      ['rcs.restart', '1'],
    ]),
    endpoint: Endpoints.gw3ChargeControl,
  ),
  'chargeStop': CommandSpec(
    ServiceID.charge,
    'stop',
    _p([
      ['rcs.terminate', '1'],
    ]),
    endpoint: Endpoints.gw3ChargeControl,
  ),
  'closeWindows': CommandSpec(
    ServiceID.window,
    'stop',
    _p([
      ['target', 'window'],
    ]),
  ),
  'defrost': CommandSpec(
    ServiceID.environment,
    'start',
    _p([
      ['rce.conditioner', '2'],
    ]),
  ),
  'wheelHeat': CommandSpec(
    ServiceID.environment,
    'start',
    _p([
      ['rce.conditioner', '5'],
      ['rce.heat', 'steering_wheel'],
    ]),
    scheduledDurationMinutes: 15,
  ),
  'seatHeat': CommandSpec(
    ServiceID.environment,
    'start',
    _p([
      ['rce.conditioner', '3'],
      ['rce.level', '3'],
      ['rce.heat', 'front-left'],
    ]),
    scheduledDurationMinutes: 15,
  ),
  'ventSeat': CommandSpec(
    ServiceID.environment,
    'start',
    _p([
      ['rce.conditioner', '4'],
      ['rce.level', '3'],
      ['rce.ventilation', 'front-left'],
    ]),
    scheduledDurationMinutes: 15,
  ),
  'sunshade': CommandSpec(
    ServiceID.window,
    'start',
    _p([
      ['target', 'sunshade'],
    ]),
  ),
  // RemoteSwitchType.SENTINEL_MODE.value == 6（String.valueOf(6)）。
  'sentinel': CommandSpec(
    ServiceID.remoteSwitch,
    'start',
    _p([
      ['rsm', '6'],
    ]),
  ),
  // 以下两条不是官方 remoteControl 指令：仅占位供 mock 兼容，live 永远拒绝。
  'tripPlan': CommandSpec(
    ServiceID.climate,
    'start',
    _p([
      ['TP', true],
    ]),
  ),
  'carFinder': CommandSpec(
    ServiceID.hornLight,
    '',
    _p([
      ['rhl', 'light-flash'],
    ]),
  ),
  'refresh': CommandSpec(
    ServiceID.hornLight,
    '',
    _p([
      ['rhl', 'noop'],
    ]),
  ),
});

/// 官方 APK 中不存在对应 `remoteControl` 指令的两条（tripPlan 是充电出行 REST 接口，
/// refresh 是本地重新拉取车况），live 模式一律拒绝下发；其余 17 条均已对照 APK 字节码核实。
const Set<String> unverifiedCommands = {'tripPlan', 'refresh'};

bool isSupportedCommand(String command) => commandMap.containsKey(command);

/// 口径：在 commandMap 中且属于官方 remoteControl / chargeControl 车控指令。
bool isVerifiedCommand(String command) =>
    commandMap.containsKey(command) && !unverifiedCommands.contains(command);

/// 官方 `VehicleStatusManagerExtKt.isSupportedZAF` 判定（子 DEX 5 字节码核实）：
/// 前提 `capabilityList.acControlTypeSupported == "2"`，再叠加车系与 OS 门槛：
/// - CS1E / DC1E-A2（DC1EA2）/ DC1E-FR（DC1EFR）：OS >= 6.2
/// - DC1E / EF1E / BX1E：OS >= 5.3
/// - EF1E4S / CM2E / EF1EA1 / CX1E / EX1H / CC1E / BX1EA2 / DX1H：不额外卡 OS
/// - 其余（含车系/OS 未知导致解析为 0.0 的 DC1E 系）：返回 false（官方回退 RCE）。
bool isSupportedZafMode({
  required Object? acControlTypeSupported,
  String? appinnerCode,
  String? modelCode,
  String? displayVersion,
}) {
  if (pyStr(acControlTypeSupported ?? '').trim() != '2') return false;

  final rawId = '${appinnerCode ?? ''}|${modelCode ?? ''}'.toUpperCase();
  final id = rawId.replaceAll('-', '').replaceAll('_', '');
  final os = parseDisplayOsVersion(displayVersion);

  bool group(String key) => id.contains(key);
  if (group('DC1EA2') || group('DC1EFR') || group('CS1E')) {
    return os >= 6.2;
  }
  if (group('EF1E4S') ||
      group('CM2E') ||
      group('EF1EA1') ||
      group('CX1E') ||
      group('EX1H') ||
      group('CC1E') ||
      group('BX1EA2') ||
      group('DX1H')) {
    return true;
  }
  if (group('DC1E') || group('EF1E') || group('BX1E')) {
    return os >= 5.3;
  }
  return false;
}

/// 与官方 `getOS` 一致：从 `displayVersion`（如 `5.3.2`）提取前两位数字版本（5.3），无则 0.0。
double parseDisplayOsVersion(String? displayVersion) {
  if (displayVersion == null) return 0.0;
  final parts = displayVersion.trim().split('.');
  String? firstDigits(String s) {
    final m = RegExp(r'\d+').firstMatch(s);
    return m?.group(0);
  }

  final a = parts.isNotEmpty ? firstDigits(parts[0]) : null;
  if (a == null) return 0.0;
  final b = parts.length > 1 ? firstDigits(parts[1]) : null;
  return double.tryParse(b != null ? '$a.$b' : '$a.0') ?? 0.0;
}

Map<String, dynamic> buildControlBody(
  String serviceId,
  List<Map<String, Object?>> parameters, {
  String command = 'start',
  int? durationSeconds,
}) {
  return {
    'serviceId': serviceId,
    'command': command,
    'setting': {
      'serviceParameters': [
        for (final p in parameters) Map<String, Object?>.from(p),
      ],
      if (durationSeconds != null)
        'operationScheduling': {'duration': durationSeconds},
    },
  };
}

/// 已解析、可直接发送的车控请求（body 与官方 Gson 序列化结构一致，不含 null 字段）。
class CommandRequest {
  const CommandRequest({
    required this.serviceId,
    required this.endpoint,
    required this.body,
  });

  final String serviceId;
  final String endpoint;
  final Map<String, dynamic> body;
}

int _intOption(Map<String, dynamic> params, String key, int fallback) {
  final raw = params[key];
  if (raw == null) return fallback;
  if (raw is int) return raw;
  return int.tryParse(raw.toString()) ?? -1;
}

bool _boolOption(Map<String, dynamic> params, String key, bool fallback) {
  final raw = params[key];
  if (raw == null) return fallback;
  if (raw is bool) return raw;
  if (raw.toString() == 'true') return true;
  if (raw.toString() == 'false') return false;
  throw ArgumentError('参数 $key 必须是布尔值');
}

/// 按官方 APK v5.1.3 参数构造器生成请求体。
///
/// 调用方可覆盖的白名单参数（其余一律抛 [ArgumentError]，绝不透传 key/value）：
/// - `climateOn` / `climateOff`：`mode`（`'zaf'` 默认 / `'rce'`）、`temp`（默认 `'22.0'`）、
///   `duration`（分钟，默认 15）。
/// - `defrost` / `wheelHeat` / `sunshade` / `sentinel`：`on`（默认 true）；
///   `wheelHeat` 另支持 `duration`（分钟，默认 15）。
/// - `seatHeat` / `ventSeat`：`level`（`'0'`~`'3'`，`'0'` 为关闭，默认 `'3'`）、
///   `duration`（分钟，默认 15）、`seat`（默认 `'front-left'`）。
CommandRequest buildCommandRequest(
  String command, {
  Map<String, dynamic>? params,
}) {
  final spec = commandMap[command];
  if (spec == null) throw ArgumentError('不支持的指令：$command');
  final options = params ?? const <String, dynamic>{};

  const forbidden = {
    'key',
    'value',
    'serviceId',
    'command',
    'serviceParameters',
    'setting',
    'operationScheduling',
    'endpoint',
  };
  for (final key in options.keys) {
    if (forbidden.contains(key)) {
      throw ArgumentError('该指令不接受 $key 参数覆盖');
    }
  }

  final allowed = switch (command) {
    'climateOn' || 'climateOff' => {'mode', 'temp', 'duration'},
    'wheelHeat' => {'on', 'duration'},
    'defrost' || 'sunshade' || 'sentinel' => {'on'},
    'seatHeat' || 'ventSeat' => {'level', 'duration', 'seat'},
    _ => const <String>{},
  };
  for (final key in options.keys) {
    if (!allowed.contains(key)) {
      throw ArgumentError('指令 $command 不支持参数 $key');
    }
  }

  if (command == 'climateOn' || command == 'climateOff') {
    final isOn = command == 'climateOn';
    final mode = (options['mode'] ?? 'zaf').toString().toLowerCase();
    final tempRaw = options['temp'];
    final temp = tempRaw == null
        ? '22.0'
        : (tempRaw is num && tempRaw % 1 == 0
              ? '${tempRaw.toInt()}.0'
              : tempRaw.toString());
    final duration = _intOption(options, 'duration', 15);
    if (duration < 1 || duration > 180 || temp.length > 6) {
      throw ArgumentError('空调温度或时长参数非法');
    }
    if (mode == 'rce') {
      return CommandRequest(
        serviceId: ServiceID.environment,
        endpoint: Endpoints.gw3RemoteControl,
        body: buildControlBody(
          ServiceID.environment,
          isOn
              ? _p([
                  ['rce.conditioner', '1'],
                  ['rce.temp', temp],
                ])
              : _p([
                  ['rce.conditioner', '1'],
                ]),
          command: isOn ? 'start' : 'stop',
          durationSeconds: isOn ? duration * 6 : null,
        ),
      );
    }
    if (mode != 'zaf') throw ArgumentError('mode 仅支持 zaf 或 rce');
    return CommandRequest(
      serviceId: spec.serviceId,
      endpoint: spec.endpoint,
      body: buildControlBody(
        spec.serviceId,
        isOn
            ? _p([
                ['AC', true],
                ['AC.temp', temp],
                ['AC.duration', duration],
              ])
            : _p([
                ['AC', false],
              ]),
        command: '',
      ),
    );
  }

  if (command == 'defrost' || command == 'sunshade' || command == 'sentinel') {
    final on = _boolOption(options, 'on', true);
    return CommandRequest(
      serviceId: spec.serviceId,
      endpoint: spec.endpoint,
      body: buildControlBody(
        spec.serviceId,
        spec.parameters,
        command: on ? 'start' : 'stop',
      ),
    );
  }

  if (command == 'wheelHeat') {
    final on = _boolOption(options, 'on', true);
    final duration = _intOption(options, 'duration', 15);
    if (duration < 1 || duration > 180) throw ArgumentError('duration 非法');
    return CommandRequest(
      serviceId: spec.serviceId,
      endpoint: spec.endpoint,
      body: buildControlBody(
        spec.serviceId,
        spec.parameters,
        command: on ? 'start' : 'stop',
        durationSeconds: on ? duration * 6 : null,
      ),
    );
  }

  if (command == 'seatHeat' || command == 'ventSeat') {
    final level = (options['level'] ?? '3').toString();
    final duration = _intOption(options, 'duration', 15);
    final seat = (options['seat'] ?? 'front-left').toString();
    if (!const {'0', '1', '2', '3'}.contains(level) ||
        duration < 1 ||
        duration > 180 ||
        !const {
          'front-left',
          'front-right',
          'rear-left',
          'rear-right',
        }.contains(seat)) {
      throw ArgumentError('座椅档位、位置或时长参数非法');
    }
    final tailKey = command == 'seatHeat' ? 'rce.heat' : 'rce.ventilation';
    final conditionValue = command == 'seatHeat' ? '3' : '4';
    return CommandRequest(
      serviceId: spec.serviceId,
      endpoint: spec.endpoint,
      body: buildControlBody(
        spec.serviceId,
        _p([
          ['rce.conditioner', conditionValue],
          ['rce.level', level],
          [tailKey, seat],
        ]),
        command: level == '0' ? 'stop' : 'start',
        durationSeconds: duration * 6,
      ),
    );
  }

  return CommandRequest(
    serviceId: spec.serviceId,
    endpoint: spec.endpoint,
    body: buildControlBody(
      spec.serviceId,
      spec.parameters,
      command: spec.command,
      durationSeconds: spec.scheduledDurationMinutes == null
          ? null
          : spec.scheduledDurationMinutes! * 6,
    ),
  );
}

/// 注解用途：确认错误码常量随包公开，便于上层分支处理。
const String errorLoggedInElsewhere = GatewayErrorCodes.loggedInElsewhere;
const String errorUnauthorized = GatewayErrorCodes.unauthorized;
const String errorSignatureOrVin = GatewayErrorCodes.signatureOrVin;

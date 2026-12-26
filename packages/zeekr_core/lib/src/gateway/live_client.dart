import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../config.dart';
import '../errors.dart';
import '../json_types.dart';
import 'client_base.dart';
import 'endpoints.dart';
import 'normalize.dart';
import 'session_store.dart';
import 'signing.dart';

/// 极氪国区真车数据源（GW1/GW2/GW3 直连）。
///
/// 逐方法对照 `server/app/adapters/live_client.py` 移植；差异只在语言与
/// 会话存储（[SessionStore]，App 用 Keychain/Keystore，不再落明文文件）。
/// 不在此记录任何密钥、VIN、令牌。
class LiveZeekrClient implements ZeekrClient {
  LiveZeekrClient(
    this.cfg, {
    SessionStore? store,
    http.Client? httpClient,
    Duration timeout = const Duration(seconds: 20),
  }) : _store = store ?? MemorySessionStore(),
       _http = httpClient ?? http.Client(),
       _ownsHttp = httpClient == null,
       // ignore: prefer_initializing_formals
       _timeout = timeout;

  /// 读取已持久化会话后再返回客户端（推荐入口）。
  static Future<LiveZeekrClient> create(
    ZeekrConfig cfg, {
    SessionStore? store,
    http.Client? httpClient,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final client = LiveZeekrClient(
      cfg,
      store: store,
      httpClient: httpClient,
      timeout: timeout,
    );
    await client._ensureLoaded();
    return client;
  }

  final ZeekrConfig cfg;
  final SessionStore _store;
  final http.Client _http;
  final bool _ownsHttp;
  final Duration _timeout;

  JsonMap _session = <String, dynamic>{};
  final Map<String, Map<String, dynamic>> _vehicleMetaByVin =
      <String, Map<String, dynamic>>{};
  Map<String, dynamic>? _firstVehicleMeta;
  bool _loaded = false;
  Future<void>? _loading;

  static const List<String> _commandIdKeys = [
    'sessionId',
    'processId',
    'commandId',
    'id',
    'requestId',
    'traceId',
  ];

  @override
  bool get isMock => false;

  // MARK: - 会话

  Future<void> _ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final stored = await _store.read();
      if (stored != null) _session = Map<String, dynamic>.of(stored);
    } catch (_) {
      // 读失败按「未登录」继续，不把客户端构造拖垮。
    }
    _loaded = true;
  }

  Future<void> _saveSession() async {
    try {
      await _store.write(Map<String, dynamic>.of(_session));
    } catch (_) {
      // 与 Python `_save_session` 一致：持久化失败不打断当前请求。
    }
  }

  String _deviceId() {
    final existing = _session['device_id'];
    if (existing is String && existing.isNotEmpty) return existing;
    final generated = generateUuidV4().replaceAll('-', '');
    _session['device_id'] = generated;
    return generated;
  }

  static bool _isGw1Success(Object? payload) {
    if (payload is! Map) return false;
    if (payload['success'] == true) return true;
    // 缺 code 不能当成功：网关错误页/限流页可能既没有 success 也没有 code。
    if (!payload.containsKey('code')) return false;
    final code = pyStr(payload['code']).trim();
    return code == '0' || code == '000000';
  }

  static String _bearer(Object? token) {
    final text = token == null ? '' : token.toString().trim();
    if (text.isEmpty) return '';
    return text.toLowerCase().startsWith('bearer ') ? text : 'Bearer $text';
  }

  static dynamic _fallback(dynamic a, dynamic b) => pyTruthy(a) ? a : b;

  JsonMap _unwrap(Object? payload) {
    if (payload is! Map) {
      throw const ZeekrAPIError('invalid', '网关返回了非预期格式');
    }
    final map = Map<String, dynamic>.from(payload);
    final code = pyStr(map.containsKey('code') ? map['code'] : '0');
    final success = map['success'];

    final bool ok;
    if (GatewayErrorCodes.known.contains(code)) {
      ok = false;
    } else if (success == null) {
      ok = true;
    } else {
      ok = pyTruthy(success);
    }

    if (!ok && code != '0' && code != '000000') {
      final message = _fallback(_fallback(map['msg'], map['message']), '请求失败');
      throw ZeekrAPIError(code, pyStr(message), map);
    }
    return map;
  }

  // MARK: - 网络

  Future<http.Response> _send(
    String method,
    Uri uri, {
    Map<String, String>? headers,
    List<int>? body,
  }) async {
    final request = http.Request(method, uri);
    if (headers != null) request.headers.addAll(headers);
    if (body != null) request.bodyBytes = body;
    final streamed = await _http.send(request).timeout(_timeout);
    return http.Response.fromStream(streamed).timeout(_timeout);
  }

  static Object? _decode(http.Response response) =>
      jsonDecode(utf8.decode(response.bodyBytes));

  static void _assertQuerySignable(Map<String, String>? query) {
    if (query == null || query.isEmpty) return;
    final allowed = RegExp(r'^[A-Za-z0-9._~-]*$');
    for (final entry in query.entries) {
      if (!allowed.hasMatch(entry.value)) {
        throw ZeekrAPIError('bad_query', 'query 参数 ${entry.key} 含参与签名不支持的字符');
      }
    }
  }

  String? _encryptedVin(String vin) {
    if (cfg.vehicleToken.isNotEmpty) return cfg.vehicleToken;
    if (vin.isEmpty) return null;
    return encryptVin(vin, cfg.vinKey, cfg.vinIv);
  }

  String? _encryptedActiveVin() {
    // Python `_encrypted_active_vin`：登录/切换车辆只 AES(active_vin)，
    // 不用 vehicleToken；后者只在普通请求的 `_encryptedVin` 里优先。
    final active = _session['active_vin'];
    if (active is! String || active.isEmpty) return null;
    try {
      return encryptVin(active, cfg.vinKey, cfg.vinIv);
    } catch (_) {
      return null;
    }
  }

  /// 当前会话记住的车辆 VIN（只读；未登录/未选车时为 null）。
  String? get activeVin {
    final active = _session['active_vin'];
    return active is String && active.isNotEmpty ? active : null;
  }

  double? _jwtExpiresAt(String token) {
    final parts = token.split('.');
    if (parts.length < 2) return null;
    try {
      var payload = parts[1].replaceAll('-', '+').replaceAll('_', '/');
      final pad = (4 - payload.length % 4) % 4;
      payload = payload.padRight(payload.length + pad, '=');
      final decoded = jsonDecode(utf8.decode(base64Decode(payload)));
      if (decoded is Map && decoded['exp'] != null) {
        return tryFloat(decoded['exp']);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  // MARK: - 登录

  Future<void> _loginGw1(String phone, String code) async {
    final deviceId = _deviceId();
    final now = DateTime.now().millisecondsSinceEpoch;
    final body = <String, dynamic>{
      'mobile': phone,
      'deviceId': deviceId,
      'smsCode': code,
      'channel': 2,
      'x_ca_time': '$now',
      'deviceName': gw1DeviceModel,
      'skipSmsCode': '0',
      'regionCode': '+86',
      'ip': '192.168.1.1',
    };
    final headers = buildGw1Headers(caSecret: cfg.caSecret, deviceId: deviceId);
    final response = await _send(
      'POST',
      Uri.parse('${cfg.gw1Base}${Endpoints.gw1LoginMobile}'),
      headers: headers,
      body: utf8.encode(compactJson(body)),
    );
    final payload = _unwrap(_decode(response));
    final data = payload['data'] is Map
        ? payload['data'] as Map
        : const <dynamic, dynamic>{};
    final token = _fallback(
      _fallback(
        _fallback(payload['jwtToken'], payload['token']),
        _fallback(data['jwtToken'], data['token']),
      ),
      _fallback(data['tokenValue'], data['accessToken']),
    );
    if (!pyTruthy(token)) {
      final message = _fallback(payload['msg'], '登录失败：未返回令牌');
      throw ZeekrAPIError(
        pyStr(_fallback(payload['code'], 'unknown')),
        pyStr(message),
        payload,
      );
    }
    _session['gw1_jwt'] = pyStr(token);
    await _saveSession();
  }

  Future<void> _loginGw3() async {
    const path = Endpoints.gw3Login;
    final jwt = _session['gw1_jwt'];
    if (!pyTruthy(jwt)) throw const ZeekrAuthError('缺少 GW1 令牌，无法换 GW3 令牌');

    final body = compactJson({
      'credential': '',
      'identifier': '',
      'identityType': 5,
      'loginDeviceId': loginDeviceId,
      'loginDeviceJgId': '',
      'loginDeviceType': 1,
      'loginPhoneBrand': 'Android',
      'loginPhoneModel': gw1DeviceModel,
      'loginSystem': 'Android',
      'token': _bearer(jwt),
    });
    final headers = buildGw3Headers(
      prodSecret: cfg.prodSecret,
      method: 'POST',
      path: path,
      body: body,
      encryptedVin: _encryptedActiveVin(),
      deviceId: _deviceId(),
    );

    final JsonMap payload;
    try {
      final response = await _send(
        'POST',
        Uri.parse('${cfg.gw3Base}$path'),
        headers: headers,
        body: utf8.encode(body),
      );
      payload = _unwrap(_decode(response));
    } on ZeekrAPIError {
      rethrow;
    } catch (e) {
      throw ZeekrAPIError('unknown', 'GW3 登录请求失败：$e');
    }

    final data = payload['data'] is Map
        ? payload['data'] as Map
        : const <dynamic, dynamic>{};
    final token = _fallback(
      _fallback(
        _fallback(data['accessToken'], payload['accessToken']),
        data['token'],
      ),
      data['tokenValue'],
    );
    if (!pyTruthy(token)) {
      throw ZeekrAPIError(
        pyStr(_fallback(payload['code'], 'unknown')),
        pyStr(_fallback(payload['msg'], 'GW3 登录失败：未返回令牌')),
        payload,
      );
    }
    _session['gw3_token'] = pyStr(token).replaceAll('Bearer ', '');
    final refresh = _fallback(data['refreshToken'], payload['refreshToken']);
    if (pyTruthy(refresh)) _session['gw3_refresh'] = refresh;
    await _saveSession();
  }

  @override
  Future<Map<String, dynamic>> sendSmsCode(String phone) async {
    await _ensureLoaded();
    final now = DateTime.now().millisecondsSinceEpoch;
    final params = <String, String>{
      'mobile': phone,
      'x_ca_time': '$now',
      'regionCode': '+86',
    };
    final headers = buildGw1Headers(
      caSecret: cfg.caSecret,
      deviceId: _deviceId(),
    );
    final uri = Uri.parse('${cfg.gw1Base}${Endpoints.gw1SmsAuthCode}')
        .replace(queryParameters: params);
    try {
      final response = await _send('GET', uri, headers: headers);
      final payload = _decode(response);
      if (_isGw1Success(payload)) {
        return {'success': true, 'message': '验证码已发送，请查收短信'};
      }
      final map = payload is Map ? payload : const <dynamic, dynamic>{};
      final message = _fallback(
        _fallback(map['msg'], map['message']),
        '验证码发送失败',
      );
      return {'success': false, 'message': pyStr(message)};
    } catch (e) {
      return {'success': false, 'message': '网络请求失败：$e'};
    }
  }

  @override
  Future<Map<String, dynamic>> verifySmsCode(String phone, String code) async {
    await _ensureLoaded();
    try {
      await _loginGw1(phone, code);
    } on ZeekrAPIError catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': '登录请求失败：$e'};
    }

    // 第二级 GW2 目前不尝试：GW1 → GW3 已足够读车数据。
    _session['gw2_token'] = '';

    try {
      await _loginGw3();
    } on ZeekrAPIError {
      _session['gw3_token'] = '';
    } catch (_) {
      _session['gw3_token'] = '';
    }

    _session['phone'] = phone;
    await _saveSession();
    final vehicles = await listVehicles();
    return {
      'success': true,
      'message': '登录成功',
      'vehicle_count': vehicles.length,
    };
  }

  @override
  Future<bool> isAuthenticated() async {
    await _ensureLoaded();
    final token = _session['gw1_jwt'];
    if (!pyTruthy(token)) return false;
    final expires = _jwtExpiresAt(pyStr(token));
    if (expires == null) return true;
    final nowSeconds = DateTime.now().millisecondsSinceEpoch / 1000;
    return expires > nowSeconds + 30;
  }

  @override
  Future<void> logout() async {
    await _ensureLoaded();
    _session = <String, dynamic>{};
    try {
      await _store.clear();
    } catch (_) {}
  }

  // MARK: - 网关请求

  Future<JsonMap> _requestGw3(
    String method,
    String path, {
    required String vin,
    JsonMap? body,
    Map<String, String>? query,
    bool retry = true,
    Map<String, String>? extraHeaders,
  }) async {
    _assertQuerySignable(query);
    final bodyString = body == null ? null : compactJson(body);
    final token = _session['gw3_token'];
    final headers = buildGw3Headers(
      prodSecret: cfg.prodSecret,
      method: method,
      path: path,
      query: query,
      body: bodyString,
      authorization: pyTruthy(token) ? 'Bearer ${pyStr(token)}' : null,
      encryptedVin: _encryptedVin(vin),
      deviceId: _deviceId(),
    );
    if (extraHeaders != null) headers.addAll(extraHeaders);

    var uri = Uri.parse('${cfg.gw3Base}$path');
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: query);
    }
    final response = await _send(
      method,
      uri,
      headers: headers,
      body: bodyString == null ? null : utf8.encode(bodyString),
    );
    final raw = _decode(response);
    if (raw is! Map) throw const ZeekrAPIError('invalid', '网关返回了非预期格式');
    final payload = Map<String, dynamic>.from(raw);
    final code = pyStr(payload.containsKey('code') ? payload['code'] : '0');
    if (code == GatewayErrorCodes.loggedInElsewhere && retry) {
      await _loginGw3();
      return _requestGw3(
        method,
        path,
        vin: vin,
        body: body,
        query: query,
        retry: false,
        extraHeaders: extraHeaders,
      );
    }
    if (code == GatewayErrorCodes.unauthorized) {
      throw ZeekrAPIError(code, 'GW3 接口未被授权', payload);
    }
    return _unwrap(payload);
  }

  /// 取当前车辆 VIN；没有就拉一次车辆列表并落 active_vin。
  Future<String?> _targetVin({String? vin, bool throwIfNone = false}) async {
    var target = '';
    if (vin != null && vin.isNotEmpty) {
      target = vin;
    } else {
      final active = _session['active_vin'];
      if (active is String) target = active;
    }
    if (target.isNotEmpty) return target;
    final vehicles = await listVehicles();
    if (vehicles.isEmpty) {
      if (throwIfNone) throw const ZeekrAPIError('no_vehicle', '账号下未找到车辆');
      return null;
    }
    target = pyStr(vehicles.first['vin'] ?? '');
    _session['active_vin'] = target;
    await _saveSession();
    return target;
  }

  // MARK: - 车辆数据

  @override
  Future<List<Map<String, dynamic>>> listVehicles() async {
    await _ensureLoaded();
    for (final path in const [
      Endpoints.gw3VehicleListV3,
      Endpoints.gw3VehicleListV4,
    ]) {
      try {
        final payload = await _requestGw3(
          'GET',
          path,
          vin: '',
          query: const {'needSharedCar': 'true'},
        );
        final vehicles = extractVehicleList(payload);
        if (vehicles.isNotEmpty) {
          _cacheVehicleMeta(payload, vehicles);
          _session['last_vehicle_list_source'] = 'gw3';
          _session['last_vehicle_list_path'] = path;
          final active = _session['active_vin'];
          final firstVin = pyStr(vehicles.first['vin'] ?? '');
          if (!pyTruthy(active) && firstVin.isNotEmpty) {
            _session['active_vin'] = firstVin;
            await _saveSession();
          }
          return vehicles;
        }
      } catch (_) {
        continue;
      }
    }
    return [];
  }

  @override
  Future<Map<String, dynamic>> getVehicleStatus([String? vin]) async {
    await _ensureLoaded();
    final target = (await _targetVin(vin: vin, throwIfNone: true))!;
    for (final path in const [
      Endpoints.gw3StatusLatestV1,
      Endpoints.gw3StatusLatestV2,
    ]) {
      try {
        final payload = await _requestGw3(
          'GET',
          path,
          vin: target,
          query: const {'latest': '', 'target': 'new'},
        );
        final status = normalizeStatus(payload, target);
        if (status['soc'] != null) {
          _session['last_status_source'] = 'gw3:$path';
          return status;
        }
      } catch (_) {
        continue;
      }
    }
    throw const ZeekrAPIError('status_unavailable', '未能获取到车辆状态，请检查登录态与账号权限');
  }

  @override
  Future<List<Map<String, dynamic>>> getTrips({
    String? vin,
    int days = 30,
  }) async {
    await _ensureLoaded();
    String target = '';
    if (vin != null && vin.isNotEmpty) {
      target = vin;
    } else {
      final active = _session['active_vin'];
      if (active is String) target = active;
    }
    if (target.isEmpty) return [];

    final end = DateTime.now();
    final start = end.subtract(Duration(days: days));
    final JsonMap payload;
    try {
      payload = await _requestGw3(
        'POST',
        Endpoints.gw3Trips,
        vin: target,
        body: {
          'startTime': start.millisecondsSinceEpoch,
          'endTime': end.millisecondsSinceEpoch,
          'pageNum': 1,
          'pageSize': 100,
        },
      );
    } catch (_) {
      return [];
    }

    final data = pyTruthy(payload['data']) ? payload['data'] : payload;
    Object? items;
    if (data is Map) {
      for (final key in const ['list', 'records', 'data', 'items']) {
        final candidate = data[key];
        if (candidate is List) {
          items = candidate;
          break;
        }
      }
    } else if (data is List) {
      items = data;
    }
    if (items is! List) return [];

    final trips = <JsonMap>[];
    for (final raw in items) {
      if (raw is! Map) continue;
      final startTime = raw['startTime'];
      final endTime = raw['endTime'];
      final distance = raw['distance'];
      trips.add({
        'tripId': buildTripId(
          _fallback(raw['id'], raw['journeyId']),
          startTime,
          endTime,
          distance,
        ),
        'startTime': startTime,
        'endTime': endTime,
        'distanceKm': distance,
        'energyKwh': _fallback(raw['energy'], raw['consumeEnergy']),
        'avgSpeedKmh': raw['avgSpeed'],
        'maxSpeedKmh': raw['maxSpeed'],
        'consumption': raw['avgEnergyConsumption'],
        'startPlace': _fallback(raw['startAddress'], raw['startName']),
        'endPlace': _fallback(raw['endAddress'], raw['endName']),
        'durationMinutes': raw['duration'],
      });
    }
    return trips;
  }

  static int _dayStartMs(int tsMs) {
    final local = DateTime.fromMillisecondsSinceEpoch(tsMs);
    return DateTime(local.year, local.month, local.day).millisecondsSinceEpoch;
  }

  @override
  Future<Map<String, dynamic>> getDailyEnergy({
    String? vin,
    int days = 30,
    String scope = 'window',
    String? yearMonth,
    int? startMs,
    int? endMs,
  }) async {
    await _ensureLoaded();
    final target = (await _targetVin(vin: vin, throwIfNone: true))!;

    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final currentMonth =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
    const maxDays = 31;
    int start;
    int end;

    if (startMs != null && endMs != null) {
      start = startMs;
      end = endMs;
      final span = ((end - start) / 86400000).floor() + 1;
      if (span < 1 || span > maxDays) {
        throw const ZeekrAPIError('bad_window', 'start/end 需落在 1–31 个自然日内');
      }
      days = span;
    } else if (yearMonth != null &&
        yearMonth.isNotEmpty &&
        yearMonth != 'currentMonth' &&
        yearMonth != 'current' &&
        yearMonth != currentMonth) {
      return getMonthEnergy(yearMonth, vin: target);
    } else if ((yearMonth != null && yearMonth.isNotEmpty) ||
        scope == 'month') {
      final monthStart = DateTime(now.year, now.month, 1);
      start = monthStart.millisecondsSinceEpoch;
      end = nowMs;
      final span = ((end - start) / 86400000).floor() + 1;
      days = math.max(1, math.min(span, maxDays));
    } else {
      days = math.max(1, math.min(days, maxDays));
      start = _dayStartMs(nowMs) - (days - 1) * 86400000;
      end = nowMs;
    }

    final payload = await _requestGw3(
      'POST',
      Endpoints.gw3DailyStatistics,
      vin: target,
      body: {'vin': target, 'start': start, 'end': end},
    );
    final data = payload['data'] is Map
        ? payload['data'] as Map
        : const <dynamic, dynamic>{};
    return normalizeDailyEnergy(data, days);
  }

  @override
  Future<Map<String, dynamic>> getMonthEnergy(
    String yearMonth, {
    String? vin,
  }) async {
    await _ensureLoaded();
    final target = (await _targetVin(vin: vin, throwIfNone: true))!;
    final payload = await _requestGw3(
      'POST',
      Endpoints.gw3MonthlyStatistics,
      vin: target,
      body: {'vin': target, 'yearMonth': yearMonth},
    );
    final data = payload['data'] is Map
        ? payload['data'] as Map
        : const <dynamic, dynamic>{};
    return normalizeMonthEnergy(data, yearMonth);
  }

  @override
  Future<Map<String, dynamic>> getEnergyMonths({String? vin}) async {
    await _ensureLoaded();
    final target = (await _targetVin(vin: vin, throwIfNone: true))!;
    final payload = await _requestGw3(
      'POST',
      Endpoints.gw3MileageBaseInfo,
      vin: target,
      body: {'vin': target},
    );
    return mapEnergyMonths(payload['data']);
  }

  @override
  Future<List<Map<String, dynamic>>> getEnergyTrend({
    String? vin,
    int days = 30,
  }) async {
    final stats = await getDailyEnergy(vin: vin, days: days);
    final series = stats['series'];
    if (series is! List) return [];
    return [
      for (final item in series)
        if (item is Map)
          {
            'date': item['date'],
            'distanceKm': item['distanceKm'],
            'energyKwh': item['energyKwh'],
            'consumption': item['consumption'],
            'tripCount': 0,
          },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> getChargeSessions({String? vin}) async {
    await _ensureLoaded();
    final target = (await _targetVin(vin: vin, throwIfNone: true))!;
    final payload = await _requestGw3(
      'POST',
      Endpoints.gw3ChargeLog,
      vin: target,
      body: const {'startTimeStart': null, 'chargeType': ''},
      extraHeaders: const {
        Endpoints.gw3ChargeLogTenantHeader: Endpoints.gw3ChargeLogTenant,
        Endpoints.gw3ChargeLogBrandHeader: Endpoints.gw3ChargeLogBrand,
      },
    );
    return normalizeChargeSessions(payload['data']);
  }

  // MARK: - 能力集

  @override
  Future<Map<String, dynamic>> getCapabilities({String? vin}) async {
    await _ensureLoaded();
    var target = (vin != null && vin.isNotEmpty) ? vin : '';
    if (target.isEmpty) {
      final active = _session['active_vin'];
      if (active is String) target = active;
    }
    if (target.isEmpty) {
      final vehicles = await listVehicles();
      if (vehicles.isNotEmpty) {
        final active = _session['active_vin'];
        target = (active is String && active.isNotEmpty)
            ? active
            : pyStr(vehicles.first['vin'] ?? '');
      }
    }

    List<String>? permissions;
    try {
      final raw = await _requestGw3(
        'GET',
        Endpoints.gw3Permissions,
        vin: target,
        query: {'tspPlatform': cfg.tspPlatform},
      );
      permissions = extractPermissions(raw);
    } catch (_) {}

    final capabilities = mapPermissions(permissions);

    JsonMap? chargePlan;
    try {
      final planRaw = await _requestGw3(
        'GET',
        Endpoints.gw3ChargingPlan,
        vin: target,
      );
      chargePlan = mapChargePlan(planRaw);
    } catch (_) {}

    // 官方 GLCapabilityBean.acControlTypeSupported 与 GLVehicleDetailBean.displayVersion
    // 决定空调走 ZAF 还是 RCE（isSupportedZAF）；均为只读接口，失败不影响原能力集返回。
    final extra = await _fetchClimateCapabilityHints(target);

    return {
      'capabilities': capabilities,
      'permissions': permissions,
      'chargePlan': chargePlan,
      'verified': permissions != null,
      ...extra,
    };
  }

  void _cacheVehicleMeta(
    Object? payload,
    List<Map<String, dynamic>> normalized,
  ) {
    if (payload is! Map) return;
    final Object? data = pyTruthy(payload['data']) ? payload['data'] : payload;
    Object? source;
    if (data is Map) {
      for (final key in const [
        'list',
        'records',
        'vehicleList',
        'vehicles',
        'items',
      ]) {
        if (data[key] is List) {
          source = data[key];
          break;
        }
      }
    } else if (data is List) {
      source = data;
    }
    if (source is! List) return;
    var idx = 0;
    for (final item in source) {
      if (item is! Map) continue;
      if (idx >= normalized.length) break;
      final entry = item['entry'] is Map ? item['entry'] as Map : item;
      final meta = <String, dynamic>{
        'modelCode': entry['modelCode'],
        'appinnerCode': entry['appinnerCode'] ?? entry['appInnerCode'],
        'tspFramework': entry['tspFramework'],
      };
      _firstVehicleMeta ??= meta;
      final vin = pyStr(normalized[idx]['vin'] ?? '');
      if (vin.isNotEmpty) _vehicleMetaByVin[vin] = meta;
      idx++;
    }
  }

  Future<Map<String, dynamic>> _fetchClimateCapabilityHints(
    String target,
  ) async {
    Map<String, dynamic> meta =
        _vehicleMetaByVin[target] ?? _firstVehicleMeta ?? const {};
    if (meta.isEmpty) {
      try {
        await listVehicles();
        meta = _vehicleMetaByVin[target] ?? _firstVehicleMeta ?? const {};
      } catch (_) {}
    }
    final modelCode = meta['modelCode']?.toString();
    final tspFramework = meta['tspFramework'];
    // 官方 VehicleInfoImpl.getVehicleCapability：tspFramework == 5 时
    // X-VEHICLE-MODEL 传 modelCode，否则传字面量 'modelCode'。
    final isTsp5 = tspFramework == 5 || tspFramework?.toString() == '5';
    final headerModel = isTsp5 && modelCode != null && modelCode.isNotEmpty
        ? modelCode
        : 'modelCode';

    final result = <String, dynamic>{
      'appinnerCode': meta['appinnerCode'],
      'modelCode': modelCode,
    };
    try {
      final capRaw = await _requestGw3(
        'GET',
        Endpoints.gw3VehicleCapability,
        vin: target,
        extraHeaders: {'X-VEHICLE-MODEL': headerModel},
      );
      final data = capRaw['data'];
      if (data is Map && data['acControlTypeSupported'] != null) {
        result['acControlTypeSupported'] = pyStr(
          data['acControlTypeSupported'],
        );
      }
    } catch (_) {}

    try {
      final detailRaw = await _requestGw3(
        'GET',
        Endpoints.gw3VehicleDetail,
        vin: target,
        query: const {'os': '1'},
      );
      final data = detailRaw['data'];
      if (data is Map && data['displayVersion'] is String) {
        result['displayVersion'] = data['displayVersion'];
      }
    } catch (_) {}
    return result;
  }

  // MARK: - 附近充电站（GW1 气泡）

  @override
  Future<List<Map<String, dynamic>>> getNearbyStations(
    double lat,
    double lng, {
    int zoom = 13,
  }) async {
    await _ensureLoaded();
    final token = _session['gw1_jwt'];
    if (!pyTruthy(token)) {
      throw const ZeekrAPIError('no_session', '未登录，无法获取附近充电站');
    }

    final body = {
      'centerLat': lat,
      'centerLng': lng,
      'mapZoomRatio': zoom,
      'currentLat': lat,
      'currentLng': lng,
      'upperRightCornerLat': lat + 0.05,
      'upperRightCornerLng': lng + 0.05,
    };
    final headers = buildGw1Headers(
      caSecret: cfg.caSecret,
      deviceId: _deviceId(),
      authorization: pyStr(token),
    );

    final Object? payload;
    try {
      final response = await _send(
        'POST',
        Uri.parse('${cfg.gw1Base}${Endpoints.gw1NearbyStations}'),
        headers: headers,
        body: utf8.encode(compactJson(body)),
      );
      payload = _decode(response);
    } catch (e) {
      throw ZeekrAPIError('network', '获取附近充电站失败：$e');
    }
    if (payload is! Map) throw const ZeekrAPIError('invalid', '网关返回了非预期格式');
    if (!_isGw1Success(payload)) {
      final message = _fallback(
        _fallback(payload['message'], payload['msg']),
        '获取附近充电站失败',
      );
      throw ZeekrAPIError(
        pyStr(_fallback(payload['code'], '')),
        pyStr(message),
        payload,
      );
    }
    final raw = payload['data'];
    if (raw is! List) return [];
    final stations = <JsonMap>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final mapped = mapStation(item);
      if (pyTruthy(mapped['stationId'])) stations.add(mapped);
    }
    return stations;
  }

  @override
  Future<List<Map<String, dynamic>>> getVehicleConfigByVin({
    String? vin,
    List<String>? vins,
  }) async {
    await _ensureLoaded();
    final token = _session['gw1_jwt'];
    if (!pyTruthy(token)) {
      throw const ZeekrAPIError('no_session', '未登录，无法获取车辆配置');
    }

    final List<String> targets;
    if (vins != null && vins.isNotEmpty) {
      targets = vins.where((v) => v.trim().isNotEmpty).toList();
    } else {
      final target = await _targetVin(vin: vin, throwIfNone: true);
      targets = target == null || target.isEmpty
          ? <String>[]
          : <String>[target];
    }
    if (targets.isEmpty) return <Map<String, dynamic>>[];

    final headers = buildGw1Headers(
      caSecret: cfg.caSecret,
      deviceId: _deviceId(),
      authorization: pyStr(token),
    );
    final Object? payload;
    try {
      final response = await _send(
        'POST',
        Uri.parse('${cfg.gw1Base}${Endpoints.gw1GetConfigByVin}'),
        headers: headers,
        body: utf8.encode(
          compactJson(<String, dynamic>{'carVinList': targets}),
        ),
      );
      payload = _decode(response);
    } catch (e) {
      throw ZeekrAPIError('network', '获取车辆配置失败：$e');
    }
    if (payload is! Map) throw const ZeekrAPIError('invalid', '网关返回了非预期格式');
    if (!_isGw1Success(payload)) {
      final message = _fallback(
        _fallback(payload['message'], payload['msg']),
        '获取车辆配置失败',
      );
      throw ZeekrAPIError(
        pyStr(_fallback(payload['code'], '')),
        pyStr(message),
        payload,
      );
    }
    final raw = payload['data'];
    if (raw is! List) return <Map<String, dynamic>>[];
    return <Map<String, dynamic>>[
      for (final item in raw)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  // MARK: - 车控

  static String _extractCommandId(Object? payload) {
    if (payload is! Map) return '';
    for (final scope in [payload, payload['data'], payload['result']]) {
      if (scope is! Map) continue;
      for (final key in _commandIdKeys) {
        final value = scope[key];
        if (value != null && value != '') return pyStr(value);
      }
    }
    return '';
  }

  static String _mapCommandStatus(Object? payload) {
    if (payload is! Map) return 'pending';
    final scope = payload['data'] is Map ? payload['data'] as Map : payload;
    for (final key in const [
      'processStatus',
      'status',
      'state',
      'result',
      'processResult',
    ]) {
      if (!scope.containsKey(key)) continue;
      final value = scope[key];
      if (value is bool) return value ? 'done' : 'failed';
      final text = pyStr(value).trim().toLowerCase();
      if (const {
        '1',
        'success',
        'done',
        'finished',
        'complete',
        'completed',
        'true',
        'ok',
      }.contains(text)) {
        return 'done';
      }
      if (const {
        '2',
        '3',
        '-1',
        'fail',
        'failed',
        'error',
        'false',
      }.contains(text)) {
        return 'failed';
      }
      if (const {
        '0',
        'pending',
        'processing',
        'running',
        'in_progress',
      }.contains(text)) {
        return 'pending';
      }
    }
    return 'pending';
  }

  @override
  Future<Map<String, dynamic>> sendCommand(
    String command, {
    Map<String, dynamic>? params,
    String? vin,
  }) async {
    await _ensureLoaded();
    if (!isSupportedCommand(command)) {
      return {
        'success': false,
        'message': '不支持的指令：$command',
        'command': command,
      };
    }
    if (!isVerifiedCommand(command)) {
      return {
        'success': false,
        'message': '指令 $command 未经真车验证，live 模式拒绝下发',
        'command': command,
        'reason': 'unverified_command',
      };
    }
    if (!cfg.allowCommands) {
      return {
        'success': false,
        'message': '车控指令总开关未开启（ALLOW_COMMANDS=false），已拒绝下发',
        'command': command,
        'reason': 'commands_disabled',
      };
    }

    // 在解析车辆/发起任何网络请求之前先校验参数并构造官方请求体。
    final CommandRequest request;
    try {
      request = buildCommandRequest(command, params: params);
    } on ArgumentError catch (e) {
      return {
        'success': false,
        'message': e.message?.toString() ?? '参数非法',
        'command': command,
        'reason': 'invalid_params',
      };
    }

    var target = (vin != null && vin.isNotEmpty) ? vin : '';
    if (target.isEmpty) {
      final active = _session['active_vin'];
      if (active is String) target = active;
    }
    if (target.isEmpty) {
      final vehicles = await listVehicles();
      if (vehicles.isEmpty) {
        return {'success': false, 'message': '未找到车辆', 'command': command};
      }
      target = pyStr(vehicles.first['vin'] ?? '');
      _session['active_vin'] = target;
      await _saveSession();
    }

    // 官方 APK v5.1.3 远控只走 GW3 Retrofit 通道（常规指令走 remoteControl，
    // 充电启停走 IEnergyApi.chargeControl），无 GW2 telematics PUT 回退。
    try {
      final payload = await _requestGw3(
        'POST',
        request.endpoint,
        vin: target,
        body: request.body,
      );
      // 官方 RemoteControlRsp 仅含 sessionId 字段，位于响应 data.sessionId。
      final sessionId = _extractCommandId(payload);
      return {
        'success': true,
        'message': '指令已提交至车辆',
        'command': command,
        'commandId': sessionId,
        'sessionId': sessionId,
      };
    } on ZeekrAuthError {
      rethrow;
    } on ZeekrAPIError catch (e) {
      return {
        'success': false,
        'message': '指令被网关拒绝：${e.message}',
        'command': command,
      };
    } catch (_) {
      return {
        'success': false,
        'message': '指令下发失败，请检查网络与服务端日志',
        'command': command,
      };
    }
  }

  @override
  Future<Map<String, dynamic>> getCommandResult(
    String commandId, {
    String? vin,
  }) async {
    await _ensureLoaded();
    if (commandId.isEmpty) {
      return {'status': 'pending', 'message': '缺少指令凭据，无法确认车端执行结果'};
    }
    var target = (vin != null && vin.isNotEmpty) ? vin : '';
    if (target.isEmpty) {
      final active = _session['active_vin'];
      if (active is String) target = active;
    }
    try {
      // 官方 VehicleAPI.queryProcessResult 为 GET + @Query("sessionId")，无请求体。
      final payload = await _requestGw3(
        'GET',
        Endpoints.gw3QueryProcessResult,
        vin: target,
        query: {'sessionId': commandId},
      );
      final data = payload['data'];
      final desc = data is Map ? data['description'] : null;
      return {
        'status': _mapCommandStatus(payload),
        'message': (desc is String && desc.isNotEmpty) ? desc : '已查询车端执行结果',
        'raw': payload,
      };
    } catch (_) {
      return {'status': 'pending', 'message': '查询执行结果失败，暂无法确认'};
    }
  }

  @override
  Future<void> close() async {
    if (_ownsHttp) _http.close();
  }
}

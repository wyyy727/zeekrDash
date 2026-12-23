import 'dart:convert';

import 'package:http/http.dart' as http;

/// 浩汉充电接入层（第三方网关）：站点详情（电价/名称/评分）与实时动态。
///
/// 认证只有 `channelId` 请求头，不发任何极氪 token / VIN / 用户坐标 ——
/// 只发 stationId。任何失败返回 null，由上层决定降级（列表仍可用）。
class HaohanClient {
  HaohanClient({
    String host = defaultHost,
    String channelId = '1',
    http.Client? httpClient,
  }) : _host = (host.isEmpty ? defaultHost : host).replaceFirst(
         RegExp(r'/+$'),
         '',
       ),
       _channelId = channelId.isEmpty ? '1' : channelId,
       _http = httpClient ?? http.Client(),
       _ownsHttp = httpClient == null;

  static const defaultHost = 'https://gateway-prod.haohanpower.tech';
  static const _timeout = Duration(seconds: 15);
  static const pathStationDetail = '/haohan-charge/find/station/detail';
  static const pathStationDynamic = '/haohan-charge/find/station/dynamic';

  final String _host;
  final String _channelId;
  final http.Client _http;
  final bool _ownsHttp;

  Future<dynamic> _post(String path, Map<String, dynamic> body) async {
    try {
      final resp = await _http
          .post(
            Uri.parse('$_host$path'),
            headers: {
              'channelId': _channelId,
              'content-type': 'application/json; charset=utf-8',
            },
            body: jsonEncode(body),
          )
          .timeout(_timeout);
      final payload = jsonDecode(utf8.decode(resp.bodyBytes));
      if (payload is! Map) return null;
      // 浩汉成功码是四位 0000；52003/1027 都是 channelId 头问题，别被文案带偏。
      if ('${payload['code'] ?? ''}'.trim() != '0000') return null;
      return payload['data'];
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> getStationDetail(String stationId) async {
    final data = await _post(pathStationDetail, {'stationId': stationId});
    return data is Map ? data.cast<String, dynamic>() : null;
  }

  Future<Map<String, dynamic>?> getStationDynamic(String stationId) async {
    final data = await _post(pathStationDynamic, {'stationId': stationId});
    return data is Map ? data.cast<String, dynamic>() : null;
  }

  void close() {
    if (_ownsHttp) _http.close();
  }
}

/// 把浩汉 detail 归一化成前端价格契约（与 Python `map_price` 同形）。
Map<String, dynamic> mapHaohanPrice(Map<String, dynamic> detail) {
  final periods = <Map<String, dynamic>>[];
  final rawPeriods =
      (detail['electricFeeList'] ?? detail['detailElectricFeeList']) as List?;
  if (rawPeriods != null) {
    for (final item in rawPeriods) {
      if (item is! Map) continue;
      periods.add({
        'timeFrame': '${item['timeFrame'] ?? ''}',
        'electric': _toDouble(item['feeElectric']),
        'service': _toDouble(item['feeService']),
        'total': _toDouble(item['totalPrice']),
      });
    }
  }
  return {
    'totalPrice': _toDouble(detail['totalPrice']),
    'feeElectric': _toDouble(detail['feeElectric']),
    'serviceFee': _toDouble(detail['serviceFee']),
    'currentPeriod': detail['electricFeeTime'],
    'periods': periods,
    'parkingFee': detail['parkingFee'],
    'parkFree': detail['parkFreeFlag'] == true,
    'holdFee': detail['holdFeeFlag'] == true,
    'feeDesc': detail['chargeFeeDesc'],
  };
}

/// 从 detail 取极氪气泡接口拿不到的展示字段（名/地址/评分/标签）。
/// 注意上游拼写就是 `peaseScore`（不是 please），照抄。
Map<String, dynamic> mapHaohanStationInfo(Map<String, dynamic> detail) {
  final tags = <String>[];
  final rawTags = detail['stationTagList'];
  if (rawTags is List) {
    for (final item in rawTags) {
      if (item is Map &&
          item['tagDesc'] != null &&
          '${item['tagDesc']}'.isNotEmpty) {
        tags.add('${item['tagDesc']}');
      }
    }
  }
  return {
    'name': '${detail['stationName'] ?? ''}',
    'address': '${detail['address'] ?? ''}',
    'score': _toDouble(detail['peaseScore']),
    'tags': tags,
  };
}

double? _toDouble(dynamic value) {
  if (value == null || value == '') return null;
  if (value is num) return value.toDouble();
  return double.tryParse('$value');
}

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zeekr_core/zeekr_core.dart';

/// P2 业务口径对拍：金样由临时脚本调用 Python 旧实现、
/// 用**合成脱敏**输入生成（见任务目录 `_tmp/p2_generate_golden.py`，不入库）。
/// 本测试用 Dart 复算并逐字段比对：聚合口径、幂等去重、自动配对、隐私再刮、
/// 模拟数据源日期格式。不联网、不读 .env、不含真车报文。
final Map<String, dynamic> _golden = jsonDecode(
  File('test/fixtures/p2_business_golden.json').readAsStringSync(),
) as Map<String, dynamic>;

Map<String, dynamic> _map(dynamic v) => Map<String, dynamic>.from(v as Map);

List<Map<String, dynamic>> _maps(dynamic v) =>
    (v as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

dynamic _roundTrip(Object? value) => jsonDecode(jsonEncode(value));

void main() {
  group('P2 Python ↔ Dart 业务口径对拍（合成脱敏金样）', () {
    test('渠道识别：品牌优先级、关键词长度、排除词、显示名', () {
      final cases = _golden['detectProvider'] as List;
      for (final raw in cases) {
        final c = _map(raw);
        final got = detectProvider(
          c['merchant'] as String?,
          c['description'] as String?,
        );
        expect(got, c['provider'], reason: '输入：${c['merchant']}');
        expect(
          providerName(got),
          c['displayName'],
          reason: '输入：${c['merchant']}',
        );
      }
    });

    test('充电流水提取：幂等去重、缺失商户、时间倒序、白名单字段', () {
      final section = _map(_golden['extractCharges']);
      final got = extractCharges(_maps(section['records'])).map((row) {
        final copy = Map<String, dynamic>.from(row);
        copy.remove('recordId'); // 随机 id 非确定性，不参与对拍
        return copy;
      }).toList();
      expect(_roundTrip(got), section['expected']);
    });

    test('消费汇总：6 月窗口、缺电量/0 电量不冒充有效电量、渠道分布', () {
      final section = _map(_golden['buildSummary']);
      final got = buildSummary(
        _maps(section['charges']),
        months: section['months'] as int,
        now: DateTime(2026, 12, 23, 10),
      );
      expect(_roundTrip(got), section['expected']);
    });

    test('自动配对：强弱匹配、置信度降级、chooseMatch', () {
      final section = _map(_golden['candidateMatches']);
      final candidates = candidateMatches(
        _map(section['payment']),
        _maps(section['sessions']),
      );
      expect(_roundTrip(candidates), section['expected']);
      expect(_roundTrip(chooseMatch(candidates)), section['chosen']);
    });

    test('单价 / 防幻觉校验边界：不拿 0 电量算免费充电', () {
      for (final raw in _golden['unitPrice'] as List) {
        final c = _map(raw);
        expect(
          unitPrice(c['amount'], c['energyKwh']),
          c['expected'],
          reason: '输入：${c['amount']} / ${c['energyKwh']}',
        );
      }
      for (final raw in _golden['sanityCheck'] as List) {
        final c = _map(raw);
        final check = sanityCheck(c);
        expect(
          _roundTrip([check.$1, check.$2]),
          c['expected'],
          reason: '输入：$c',
        );
      }
    });

    test('OCR 回传再刮：白名单裁字段 + VIN/手机号/长串/地址尾清洗', () {
      final section = _map(_golden['scrubRow']);
      final got = redactReceiptRow(_map(section['row']));
      expect(_roundTrip(got), section['expected']);
      // 非白名单字段（vin / phone / 图片 base64）不得出现在回传结果里
      expect(got.containsKey('vin'), isFalse);
      expect(got.containsKey('phone'), isFalse);
      expect(got.containsKey('rawImageBase64'), isFalse);
    });

    test('隐私文本清洗：空串与 Python 的 None 等价', () {
      final section = _map(_golden['scrubText']);
      final inputs = section['inputs'] as List;
      final expected = section['expected'] as List;
      for (var i = 0; i < inputs.length; i++) {
        final got = redactText(inputs[i] as String);
        expect(
          got.isEmpty ? null : got,
          expected[i],
          reason: '输入：${inputs[i]}',
        );
      }
    });

    test('模拟数据源日期格式：ISO 带横线，防 yyyymmdd 漂移复发', () async {
      final section = _map(_golden['mockDates']);
      final client = MockZeekrClient(clock: () => DateTime(2026, 12, 23, 10));
      final daily = await client.getDailyEnergy(days: 7);
      final trend = await client.getEnergyTrend(days: 7);
      final dailyDates = (daily['series'] as List)
          .map((e) => (e as Map)['date'])
          .toList();
      final trendDates = trend.map((e) => e['date']).toList();
      final iso = RegExp(r'^\d{4}-\d{2}-\d{2}$');
      expect(dailyDates.every((d) => iso.hasMatch('$d')), isTrue);
      expect(trendDates.every((d) => iso.hasMatch('$d')), isTrue);
      expect(daily['days'], section['dailyEnergyDays']);
      expect(daily['startDate'], section['dailyEnergyStartDate']);
      expect(daily['endDate'], section['dailyEnergyEndDate']);
      expect(trendDates, section['trendDates']);
      // 注：Python 模拟源按确定性种子跳过约 1/5「不动车」的天数，
      // Dart 模拟源不跳过（P1 遗留差异，不影响真实网关数据）。
      // 这里只保证日期窗口、顺序与格式一致。
      final goldenDates = section['dailyEnergyDates'] as List;
      expect(dailyDates.first, goldenDates.first);
      expect(dailyDates.last, goldenDates.last);
      final ordered = [...dailyDates]..sort();
      expect(dailyDates, ordered);
      expect(dailyDates.length, section['dailyEnergyDays']);
    });
  });
}

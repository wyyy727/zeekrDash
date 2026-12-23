import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zeekr_core/zeekr_core.dart';

/// P1 金样对拍：金样由临时脚本调用 Python 旧实现、读取同目录下的**合成脱敏**
/// fixture 生成（见任务目录 `_tmp/p1_generate_golden.py`，不入库）。
/// 本测试用 Dart 复算并逐字段比对；不联网、不读取 .env、不含真车报文。
dynamic _load(String name) =>
    jsonDecode(File('test/fixtures/$name').readAsStringSync());

dynamic _roundTrip(Object? value) => jsonDecode(jsonEncode(value));

void main() {
  group('Python ↔ Dart 归一化金样对拍（脱敏合成 fixture）', () {
    test('车辆列表', () {
      final got = extractVehicleList(_load('vehicle_list_synthetic.json'));
      expect(_roundTrip(got), _load('vehicle_list_golden.json'));
    });

    test('车辆状态（含 WGS-84→GCJ-02、windows、胎压/胎温）', () {
      final got = normalizeStatus(
        _load('status_live_synthetic.json') as Map,
        'TESTVIN0000000001',
      );
      expect(_roundTrip(got), _load('status_golden.json'));
    });

    test('日能耗统计', () {
      final got = normalizeDailyEnergy(_load('daily_energy_synthetic.json'), 2);
      expect(_roundTrip(got), _load('daily_energy_golden.json'));
    });

    test('月能耗报告', () {
      final got = normalizeMonthEnergy(
        _load('month_energy_synthetic.json'),
        '2026-11',
      );
      expect(_roundTrip(got), _load('month_energy_golden.json'));
    });

    test('充电流水展平（eventId 回退 id、时长回退、DC/AC/unknown）', () {
      final got = normalizeChargeSessions(
        _load('charge_sessions_synthetic.json'),
      );
      expect(_roundTrip(got), _load('charge_sessions_golden.json'));
    });
  });
}

import 'package:test/test.dart';
import 'package:zeekr_core/zeekr_core.dart';
import 'package:zeekr_core/src/numeric.dart';

void main() {
  test('roundHalfEven 与 Python round 一致（银行家舍入）', () {
    expect(roundHalfEven(2.5, 0), 2.0);
    expect(roundHalfEven(3.5, 0), 4.0);
    expect(roundHalfEven(-2.5, 0), -2.0);
    expect(roundHalfEven(0.125, 2), 0.12);
    expect(roundHalfEven(0.135, 2), 0.14);
    expect(roundHalfEven(12.3456, 2), 12.35);
    // dart2js 无 getUint64，双 getUint32 拼 BigInt 后仍需与 Python 口径一致
    expect(roundHalfEven(39.0, 2), 39.0);
    expect(roundHalfEven(23.11841, 6), 23.11841);
    expect(roundHalfEven(113.25929, 6), 113.25929);
    expect(roundHalfEven(27130.0, 2), 27130.0);
    expect(roundHalfEven(2.275, 2), 2.27);
    expect(roundHalfEven(1e-310, 2), 0.0);
  });

  test('finiteNumber 只接受有限数值', () {
    expect(finiteNumber(12), 12.0);
    expect(finiteNumber(12.5), 12.5);
    expect(finiteNumber('12'), isNull);
    expect(finiteNumber(double.nan), isNull);
    expect(finiteNumber(double.infinity), isNull);
    expect(finiteNumber(null), isNull);
  });

  test('parseBillTime 接受纯日期与 - / . 分隔符', () {
    expect(parseBillTime('2026-12-01'), DateTime(2026, 12, 1));
    expect(parseBillTime('2026/12/01 08:05'), DateTime(2026, 12, 1, 8, 5));
    expect(
      parseBillTime('2026.12.01 08:05:09'),
      DateTime(2026, 12, 1, 8, 5, 9),
    );
    expect(
      parseBillTime('2026-12-01T08:05:09'),
      DateTime(2026, 12, 1, 8, 5, 9),
    );
    expect(parseBillTime(''), isNull);
  });
}

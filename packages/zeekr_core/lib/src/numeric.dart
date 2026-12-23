/// 数值口径工具：统一 Dart 与 Python 的舍入/解析差异。
///
/// 金额、电量、时长等展示值全部走这里，避免 charges/energy/bills/normalize
/// 各自实现造成 1 分钱或类型漂移。
library;

import 'dart:math' as math;
import 'dart:typed_data';

/// 对齐 Python `round(x, digits)`：按 double 的**精确二进制值**做十进制
/// round-half-even。不能用 `(x * 100).round() / 100` —— IEEE 乘法会把
/// 2.275（二进制略小于 2.275）舍入成 227.5，Dart `.round()` 再进到 2.28，
/// 与 Python 的 2.27 差 1 分钱。这里用 BigInt 还原 m×2^e 后精确舍入。
double roundHalfEven(num value, int digits) {
  final v = value.toDouble();
  if (!v.isFinite || v == 0) return v;
  final sign = v.isNegative ? -1 : 1;
  final data = ByteData(8)..setFloat64(0, v.abs(), Endian.host);
  // dart2js 不支持 ByteData.getUint64（"Uint64 accessor not supported by
  // dart2js"），用两个 getUint32 拼成 BigInt；同时所有 52 位移位常量也必须用
  // BigInt，避免 dart2js 的 int 位运算被截成 JS 32 位。
  final word0 = data.getUint32(0, Endian.host);
  final word1 = data.getUint32(4, Endian.host);
  final bits = Endian.host == Endian.little
      ? (BigInt.from(word1) << 32) | BigInt.from(word0)
      : (BigInt.from(word0) << 32) | BigInt.from(word1);
  final expBits = ((bits >> 52) & BigInt.from(0x7ff)).toInt();
  final fraction = bits & ((BigInt.one << 52) - BigInt.one);
  final BigInt m;
  final int e;
  if (expBits == 0) {
    m = fraction;
    e = -1074;
  } else {
    m = (BigInt.one << 52) | fraction;
    e = expBits - 1075;
  }
  var numerator = m * BigInt.from(10).pow(digits);
  var denominator = BigInt.one;
  if (e >= 0) {
    numerator = numerator << e;
  } else {
    denominator = BigInt.one << (-e);
  }
  final quotient = numerator ~/ denominator;
  final remainder = numerator - quotient * denominator;
  final twice = remainder << 1;
  final rounded =
      twice > denominator || (twice == denominator && quotient.isOdd)
      ? quotient + BigInt.one
      : quotient;
  final p = math.pow(10, digits).toDouble();
  return sign * (double.parse(rounded.toString()) / p);
}

/// 只接受 Python `int/float` 等价的有限数值；不把字符串/NaN/Infinity 折成数字。
double? finiteNumber(Object? value) {
  if (value is! num) return null;
  if (value is double && !value.isFinite) return null;
  return value.toDouble();
}

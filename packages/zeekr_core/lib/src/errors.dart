/// 网关返回的业务错误。
///
/// 与 Python `live_client.ZeekrAPIError` 同口径：`code` 用于程序判断，
/// `message` 是可展示文案，`raw` 保留原始响应便于排查（不打印）。
class ZeekrAPIError implements Exception {
  const ZeekrAPIError(this.code, this.message, [this.raw]);

  final String code;
  final String message;
  final Object? raw;

  @override
  String toString() => '[$code] $message';
}

/// 登录态相关错误（缺少 GW1 令牌、换令牌失败等）。
class ZeekrAuthError extends ZeekrAPIError {
  const ZeekrAuthError(String message) : super('auth', message);
}

/// 日电耗窗口 / VIN 不合法（对应 Python `EnergyWindowError`）。
class EnergyWindowError extends ArgumentError {
  EnergyWindowError(super.message);
}

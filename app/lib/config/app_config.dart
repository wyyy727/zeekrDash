/// 构建时注入的应用配置（`--dart-define-from-file`）。
///
/// 值来自 `scripts/make_dart_defines.py` 生成的 gitignored JSON；本文件只读
/// `String.fromEnvironment`，不读 `.env`、不读文件、不含服务器地址。
/// 本文件不 import Flutter，方便单测。
library;

/// 6 个必填的极氪网关密钥（顺序与旧 `server/app/core/config.py` 的
/// `missing_keys()` 一致）。
const List<String> kRequiredZeekrKeys = <String>[
  'ZEEKR_HMAC_ACCESS_KEY',
  'ZEEKR_HMAC_SECRET_KEY',
  'ZEEKR_PASSWORD_PUBLIC_KEY',
  'ZEEKR_PROD_SECRET',
  'ZEEKR_VIN_KEY',
  'ZEEKR_VIN_IV',
];

/// 解析布尔型环境变量：语义同旧 `config.py::_env_bool`。
///
/// 空串返回 [defaultValue]；`1` / `true` / `yes` / `on`（忽略大小写）为真，
/// 其余任何非空值均为假。
bool parseEnvBool(String raw, {bool defaultValue = false}) {
  final value = raw.trim().toLowerCase();
  if (value.isEmpty) return defaultValue;
  return const <String>{'1', 'true', 'yes', 'on'}.contains(value);
}

/// 解析浮点型环境变量：语义同旧 `config.py::_env_float`。
///
/// 空串或解析失败返回 [defaultValue]。
double parseEnvDouble(String raw, {double defaultValue = 0}) {
  final value = raw.trim();
  if (value.isEmpty) return defaultValue;
  return double.tryParse(value) ?? defaultValue;
}

/// ZeekrDash v3 应用配置。
///
/// 与旧 `server/app/core/config.py` 对齐：
/// - `isConfigured = HMAC_ACCESS_KEY && HMAC_SECRET_KEY`（旧 `ZeekrConfig.is_configured`）；
/// - `missingKeys()` 列出 6 个必填密钥里缺的那些；
/// - 未配置时应用走 mock / 演示数据。
class AppConfig {
  const AppConfig({
    this.hmacAccessKey = '',
    this.hmacSecretKey = '',
    this.passwordPublicKey = '',
    this.prodSecret = '',
    this.vinKey = '',
    this.vinIv = '',
    this.vehicleToken = '',
    this.tspPlatform = '5',
    this.caSecret = '',
    this.tencentMapKey = '',
    this.deepseekApiKey = '',
    this.deepseekBaseUrl = 'https://api.deepseek.com',
    this.deepseekVisionModel = 'deepseek-v4-flash-vision-exp',
    this.haohanHost = 'https://gateway-prod.haohanpower.tech',
    this.haohanChannelId = '1',
    this.allowCommands = false,
    this.chargeEstimatePrice = 0,
  });

  /// 从构建期 `--dart-define` / `--dart-define-from-file` 读取。
  ///
  /// 键名与 `.env.example` 及 `scripts/make_dart_defines.py` 一一对应。
  factory AppConfig.fromEnvironment() {
    const tspPlatform = String.fromEnvironment(
      'ZEEKR_TSP_PLATFORM',
      defaultValue: '5',
    );
    const deepseekBaseUrl = String.fromEnvironment(
      'DEEPSEEK_BASE_URL',
      defaultValue: 'https://api.deepseek.com',
    );
    const deepseekVisionModel = String.fromEnvironment(
      'DEEPSEEK_VISION_MODEL',
      defaultValue: 'deepseek-v4-flash-vision-exp',
    );
    const haohanHost = String.fromEnvironment(
      'ZEEKR_HAOHAN_HOST',
      defaultValue: 'https://gateway-prod.haohanpower.tech',
    );
    const haohanChannelId = String.fromEnvironment(
      'ZEEKR_HAOHAN_CHANNEL_ID',
      defaultValue: '1',
    );
    const allowCommandsRaw = String.fromEnvironment(
      'ALLOW_COMMANDS',
      defaultValue: 'false',
    );
    const chargeEstimatePriceRaw = String.fromEnvironment(
      'CHARGE_ESTIMATE_PRICE',
      defaultValue: '0',
    );

    return AppConfig(
      hmacAccessKey: const String.fromEnvironment('ZEEKR_HMAC_ACCESS_KEY')
          .trim(),
      hmacSecretKey: const String.fromEnvironment('ZEEKR_HMAC_SECRET_KEY')
          .trim(),
      passwordPublicKey: const String.fromEnvironment(
        'ZEEKR_PASSWORD_PUBLIC_KEY',
      ).trim(),
      prodSecret: const String.fromEnvironment('ZEEKR_PROD_SECRET').trim(),
      vinKey: const String.fromEnvironment('ZEEKR_VIN_KEY').trim(),
      vinIv: const String.fromEnvironment('ZEEKR_VIN_IV').trim(),
      vehicleToken: const String.fromEnvironment('ZEEKR_VEHICLE_TOKEN').trim(),
      tspPlatform: tspPlatform.trim().isEmpty ? '5' : tspPlatform.trim(),
      caSecret: const String.fromEnvironment('ZEEKR_CA_SECRET').trim(),
      tencentMapKey: const String.fromEnvironment('TENCENT_MAP_KEY').trim(),
      deepseekApiKey: const String.fromEnvironment('DEEPSEEK_API_KEY').trim(),
      deepseekBaseUrl: deepseekBaseUrl.trim().isEmpty
          ? 'https://api.deepseek.com'
          : deepseekBaseUrl.trim(),
      deepseekVisionModel: deepseekVisionModel.trim().isEmpty
          ? 'deepseek-v4-flash-vision-exp'
          : deepseekVisionModel.trim(),
      haohanHost: haohanHost.trim().isEmpty
          ? 'https://gateway-prod.haohanpower.tech'
          : haohanHost.trim(),
      haohanChannelId: haohanChannelId.trim().isEmpty
          ? '1'
          : haohanChannelId.trim(),
      allowCommands: parseEnvBool(allowCommandsRaw, defaultValue: false),
      chargeEstimatePrice: parseEnvDouble(
        chargeEstimatePriceRaw,
        defaultValue: 0,
      ),
    );
  }

  // ── 极氪网关 ──
  final String hmacAccessKey;
  final String hmacSecretKey;
  final String passwordPublicKey;
  final String prodSecret;
  final String vinKey;
  final String vinIv;
  final String vehicleToken;
  final String tspPlatform;
  final String caSecret;

  // ── 第三方 ──
  final String tencentMapKey;
  final String deepseekApiKey;
  final String deepseekBaseUrl;
  final String deepseekVisionModel;
  final String haohanHost;
  final String haohanChannelId;

  // ── 行为开关 ──

  /// 车控总开关，默认 `false`（只读）。true 时仍只允许 8 条已验证指令。
  final bool allowCommands;

  /// 充电单价估算兜底（元/度），0 = 不估算。
  final double chargeEstimatePrice;

  /// 是否具备对接真实网关的最小配置。
  ///
  /// 只判前两个密钥，与旧 `ZeekrConfig.is_configured` 一致；6 项是否齐全由
  /// [missingKeys] 单独暴露。
  bool get isConfigured =>
      hmacAccessKey.trim().isNotEmpty && hmacSecretKey.trim().isNotEmpty;

  /// 返回 6 个必填密钥中缺失的名字列表（只给名字，绝不含值）。
  List<String> missingKeys() {
    final required = <String, String>{
      'ZEEKR_HMAC_ACCESS_KEY': hmacAccessKey,
      'ZEEKR_HMAC_SECRET_KEY': hmacSecretKey,
      'ZEEKR_PASSWORD_PUBLIC_KEY': passwordPublicKey,
      'ZEEKR_PROD_SECRET': prodSecret,
      'ZEEKR_VIN_KEY': vinKey,
      'ZEEKR_VIN_IV': vinIv,
    };
    return <String>[
      for (final entry in required.entries)
        if (entry.value.trim().isEmpty) entry.key,
    ];
  }
}

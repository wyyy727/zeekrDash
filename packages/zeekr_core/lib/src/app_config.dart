/// 构建期注入的应用配置（`--dart-define` / `--dart-define-from-file`）。
///
/// 纯 dart-define：不读 `.env`、不读文件、不含服务器地址、不含密钥默认值。
/// 默认未配置时走 mock；`DATA_SOURCE=mock|live|auto` 可显式覆盖。
library;

/// 6 个必填的极氪网关密钥（顺序与旧 `config.py::missing_keys()` 一致）。
const List<String> kRequiredZeekrKeys = <String>[
  'ZEEKR_HMAC_ACCESS_KEY',
  'ZEEKR_HMAC_SECRET_KEY',
  'ZEEKR_PASSWORD_PUBLIC_KEY',
  'ZEEKR_PROD_SECRET',
  'ZEEKR_VIN_KEY',
  'ZEEKR_VIN_IV',
];

/// 解析布尔型环境变量：语义同旧 `config.py::_env_bool`。
bool parseEnvBool(String raw, {bool defaultValue = false}) {
  final value = raw.trim().toLowerCase();
  if (value.isEmpty) return defaultValue;
  return const <String>{'1', 'true', 'yes', 'on'}.contains(value);
}

/// 解析浮点型环境变量：语义同旧 `config.py::_env_float`。
double parseEnvDouble(String raw, {double defaultValue = 0}) {
  final value = raw.trim();
  if (value.isEmpty) return defaultValue;
  return double.tryParse(value) ?? defaultValue;
}

/// 解析整型环境变量：语义同旧 `config.py::_env_int`。
int parseEnvInt(String raw, {int defaultValue = 0}) {
  final value = raw.trim();
  if (value.isEmpty) return defaultValue;
  return int.tryParse(value) ?? defaultValue;
}

/// ZeekrDash v3 应用配置。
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
    this.dataSource = 'auto',
    this.pollIntervalIdle = 300,
    this.pollIntervalCharging = 60,
  });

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
    const dataSourceRaw = String.fromEnvironment(
      'DATA_SOURCE',
      defaultValue: 'auto',
    );
    const pollIdleRaw = String.fromEnvironment(
      'POLL_INTERVAL_IDLE',
      defaultValue: '300',
    );
    const pollChargingRaw = String.fromEnvironment(
      'POLL_INTERVAL_CHARGING',
      defaultValue: '60',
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
      dataSource: dataSourceRaw.trim().isEmpty
          ? 'auto'
          : dataSourceRaw.trim().toLowerCase(),
      pollIntervalIdle: parseEnvInt(pollIdleRaw, defaultValue: 300),
      pollIntervalCharging: parseEnvInt(pollChargingRaw, defaultValue: 60),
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
  final bool allowCommands;
  final double chargeEstimatePrice;
  final String dataSource;
  final int pollIntervalIdle;
  final int pollIntervalCharging;

  bool get isConfigured =>
      hmacAccessKey.trim().isNotEmpty && hmacSecretKey.trim().isNotEmpty;

  /// auto：配置齐全走真实接口，否则 mock；显式 mock/live 优先。
  bool get useMock {
    if (dataSource == 'mock') return true;
    if (dataSource == 'live') return false;
    return !isConfigured;
  }

  /// 供 VisionOcrClient 使用的 chat completions 地址。
  String get visionApiUrl {
    final base = deepseekBaseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    return '$base/chat/completions';
  }

  /// 6 个必填密钥里缺的名字（只给名字，绝不含值）。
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

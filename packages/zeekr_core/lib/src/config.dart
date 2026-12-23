import 'app_config.dart' show parseEnvBool;

/// 极氪国区接入密钥与直连配置。
///
/// 仅从构造参数 / 环境读取，不落盘、不打印。App 层在 P2 用 dart-define 注入。
class ZeekrConfig {
  const ZeekrConfig({
    this.hmacAccessKey = '',
    this.hmacSecretKey = '',
    this.passwordPublicKey = '',
    this.prodSecret = '',
    this.vinKey = '',
    this.vinIv = '',
    this.vehicleToken = '',
    this.tspPlatform = '5',
    this.caSecret = defaultCaSecret,
    this.gw1Base = defaultGw1Base,
    this.gw2Base = defaultGw2Base,
    this.gw3Base = defaultGw3Base,
    this.tencentMapKey = '',
    this.haohanHost = defaultHaohanHost,
    this.haohanChannelId = '1',
    this.visionApiUrl = '',
    this.visionApiKey = '',
    this.visionModel = '',
    this.allowCommands = false,
  });

  factory ZeekrConfig.fromEnvironment([Map<String, String>? environment]) {
    final env = environment ?? const <String, String>{};
    String read(String key, [String fallback = '']) {
      final value = env[key];
      return (value == null || value.trim().isEmpty) ? fallback : value.trim();
    }

    return ZeekrConfig(
      hmacAccessKey: read('ZEEKR_HMAC_ACCESS_KEY'),
      hmacSecretKey: read('ZEEKR_HMAC_SECRET_KEY'),
      passwordPublicKey: read('ZEEKR_PASSWORD_PUBLIC_KEY'),
      prodSecret: read('ZEEKR_PROD_SECRET'),
      vinKey: read('ZEEKR_VIN_KEY'),
      vinIv: read('ZEEKR_VIN_IV'),
      vehicleToken: read('ZEEKR_VEHICLE_TOKEN'),
      tspPlatform: read('ZEEKR_TSP_PLATFORM', '5'),
      caSecret: read('ZEEKR_CA_SECRET', defaultCaSecret),
      tencentMapKey: read('TENCENT_MAP_KEY'),
      haohanHost: read('HAOHAN_HOST', defaultHaohanHost),
      haohanChannelId: read('HAOHAN_CHANNEL_ID', '1'),
      visionApiUrl: read('VISION_API_URL'),
      visionApiKey: read('VISION_API_KEY'),
      visionModel: read('VISION_MODEL'),
      allowCommands: parseEnvBool(read('ALLOW_COMMANDS')),
    );
  }

  static const defaultCaSecret =
      'MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQCz09z6e9WOcNq+nUMX8Vq1Xe2EmJxuR3XbtureDCS90dfkok';
  static const defaultGw1Base = 'https://api-gw-toc.zeekrlife.com';
  static const defaultGw2Base = 'https://api.zeekrline.com';
  static const defaultGw3Base = 'https://snc-tsp-api.zeekrlife.com';
  static const defaultHaohanHost = 'https://gateway-prod.haohanpower.tech';

  final String hmacAccessKey;
  final String hmacSecretKey;
  final String passwordPublicKey;
  final String prodSecret;
  final String vinKey;
  final String vinIv;
  final String vehicleToken;
  final String tspPlatform;
  final String caSecret;
  final String gw1Base;
  final String gw2Base;
  final String gw3Base;
  final String tencentMapKey;
  final String haohanHost;
  final String haohanChannelId;
  final String visionApiUrl;
  final String visionApiKey;
  final String visionModel;

  /// 车控总闸（`ALLOW_COMMANDS`，默认 false）。即使指令已验证，也必须
  /// 显式为 true 才允许 `sendCommand` 发往网关。
  final bool allowCommands;

  /// 与 Python `is_configured` 同口径：只看 GW1 登录签名密钥。
  bool get isConfigured => hmacAccessKey.isNotEmpty && hmacSecretKey.isNotEmpty;

  /// GW3 签名 / X-VIN 还需要的密钥是否齐备。
  bool get hasGatewayKeys =>
      prodSecret.isNotEmpty &&
      vinKey.isNotEmpty &&
      vinIv.isNotEmpty &&
      passwordPublicKey.isNotEmpty;

  List<String> get missingKeyNames {
    return [
      if (hmacAccessKey.isEmpty) 'ZEEKR_HMAC_ACCESS_KEY',
      if (hmacSecretKey.isEmpty) 'ZEEKR_HMAC_SECRET_KEY',
      if (passwordPublicKey.isEmpty) 'ZEEKR_PASSWORD_PUBLIC_KEY',
      if (prodSecret.isEmpty) 'ZEEKR_PROD_SECRET',
      if (vinKey.isEmpty) 'ZEEKR_VIN_KEY',
      if (vinIv.isEmpty) 'ZEEKR_VIN_IV',
    ];
  }

  @override
  String toString() =>
      'ZeekrConfig(configured: $isConfigured, keys: <redacted>)';
}

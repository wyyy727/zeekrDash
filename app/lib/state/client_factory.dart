import 'package:zeekr_core/app_state.dart';

/// `AppConfig`（构建期 dart-define）→ `ZeekrConfig`（gateway 客户端）的唯一转换。
///
/// 全仓此前没有这个转换（agent-6 核实），而 `LiveZeekrClient` 只吃
/// `ZeekrConfig`、`main.dart` 只产 `AppConfig`，P4 接线必须补上。
/// 只用 `app_state.dart` 窄出口的类型，不牵出 domain / sqlite3。
ZeekrConfig toZeekrConfig(AppConfig c) => ZeekrConfig(
  hmacAccessKey: c.hmacAccessKey,
  hmacSecretKey: c.hmacSecretKey,
  passwordPublicKey: c.passwordPublicKey,
  prodSecret: c.prodSecret,
  vinKey: c.vinKey,
  vinIv: c.vinIv,
  vehicleToken: c.vehicleToken,
  tspPlatform: c.tspPlatform,
  // 与 Python `zeekr_signing.py::GW1_CA_SECRET`（`os.environ.get(...) or default`）
  // 语义对齐：`dart_defines.local.json` 空串必须回落到内置常量，否则 GW1 的
  // `x_ca_secret` / `x_ca_sign` 用空密钥签名，网关返回 401 空 body。
  caSecret: c.caSecret.trim().isNotEmpty
      ? c.caSecret.trim()
      : ZeekrConfig.defaultCaSecret,
  tencentMapKey: c.tencentMapKey,
  haohanHost: c.haohanHost,
  haohanChannelId: c.haohanChannelId,
  visionApiUrl: c.visionApiUrl,
  visionApiKey: c.deepseekApiKey,
  visionModel: c.deepseekVisionModel,
  allowCommands: c.allowCommands,
);

/// 构造真链路客户端（会话落在 iOS Keychain / Android Keystore / Web WebCrypto）。
/// 由宿主在 `initState` 里异步调用；Web 默认不调用，仅当
/// `ALLOW_WEB_LIVE=true` 的本地验证构建才放行。
Future<ZeekrClient> createLiveClient(
  AppConfig config, {
  SessionStore? store,
}) async => LiveZeekrClient.create(toZeekrConfig(config), store: store);

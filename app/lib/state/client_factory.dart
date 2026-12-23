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
  caSecret: c.caSecret,
  tencentMapKey: c.tencentMapKey,
  haohanHost: c.haohanHost,
  haohanChannelId: c.haohanChannelId,
  visionApiUrl: c.visionApiUrl,
  visionApiKey: c.deepseekApiKey,
  visionModel: c.deepseekVisionModel,
  allowCommands: c.allowCommands,
);

/// 构造真链路客户端（会话落在 iOS Keychain / Android Keystore）。
/// 由宿主在 `initState` 里异步调用；web 预览不调用（Chrome 仅 mock）。
Future<ZeekrClient> createLiveClient(
  AppConfig config, {
  SessionStore? store,
}) async => LiveZeekrClient.create(toZeekrConfig(config), store: store);

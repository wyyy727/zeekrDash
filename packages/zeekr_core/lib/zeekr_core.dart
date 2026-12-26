/// ZeekrDash v3 纯 Dart 核心包入口。
///
/// 本包不得 import Flutter：网关协议 / 适配器 / 领域 / 存储全部跨平台。
library;

export 'src/app_config.dart';
export 'src/adapters/haohan.dart';
export 'src/adapters/mock_client.dart';
export 'src/adapters/tencent_map.dart';
export 'src/adapters/vision_ocr.dart';
export 'src/config.dart';
export 'src/coords.dart';
export 'src/domain/bills.dart';
export 'src/domain/charges.dart';
export 'src/domain/energy.dart';
export 'src/domain/foreground_sync.dart';
export 'src/domain/location.dart';
export 'src/domain/stations.dart';
export 'src/domain/trips.dart';
export 'src/errors.dart';
export 'src/gateway/client_base.dart';
export 'src/gateway/endpoints.dart';
export 'src/gateway/live_client.dart';
export 'src/gateway/normalize.dart';
export 'src/gateway/session_store.dart';
export 'src/gateway/signing.dart';
export 'src/json_types.dart';
export 'src/privacy/redact.dart';
export 'src/store/sqlite_store.dart';
export 'src/version.dart';
export 'src/vehicle_paint.dart';
export 'src/vehicle_hub.dart';

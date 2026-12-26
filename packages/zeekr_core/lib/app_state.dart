/// P4 App 状态层的 **web 安全窄出口**。
///
/// 与 `zeekr_core.dart` 的区别：不 export `src/store/sqlite_store.dart`、
/// `src/domain/*`、`src/domain/foreground_sync.dart` —— 这些依赖 `dart:io`
/// 与 `sqlite3` 的 FFI，一旦进入 `main.dart` 的可达图会让 dart2js 编译失败
/// （P3 曾因 `export ... show AppConfig` 踩过：`show` 只裁可见符号、不裁可达库）。
///
/// 只放 App 状态层需要引用的纯 Dart / `package:http` 能力：配置、配置解析、
/// 网关协议抽象与实现、确定性 mock、错误类型、脱敏工具。
/// 规则：从 `app/lib/main.dart` 可达的代码一律 import 本文件，不得 import
/// `package:zeekr_core/zeekr_core.dart`（后者留给 P2 的 VM / 领域层测试与
/// 非 web 的本地存储接线）。
library;

export 'src/app_config.dart';
export 'src/config.dart';
export 'src/coords.dart';
export 'src/errors.dart';
export 'src/json_types.dart';
export 'src/numeric.dart';
export 'src/version.dart';
export 'src/adapters/haohan.dart';
export 'src/adapters/mock_client.dart';
export 'src/adapters/tencent_map.dart';
export 'src/adapters/vision_ocr.dart';
export 'src/domain/bills.dart';
export 'src/gateway/client_base.dart';
export 'src/gateway/endpoints.dart';
export 'src/gateway/live_client.dart';
export 'src/gateway/normalize.dart';
export 'src/gateway/session_store.dart';
export 'src/gateway/signing.dart';
export 'src/privacy/redact.dart';
export 'src/vehicle_paint.dart';
export 'src/vehicle_hub.dart';

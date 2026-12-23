/// Web 安全出口：只暴露构建期配置（pure dart-define），不牵出
/// `sqlite3` / `dart:ffi`。`zeekr_core.dart` 是全量出口，被 dart2js 编译时
/// 会连 `src/store/sqlite_store.dart` 一起编，web 上不支持 FFI。
library;

export 'src/app_config.dart';

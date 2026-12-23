/// AppConfig 已下沉到 `zeekr_core`（纯 dart-define，无 `.env` / 文件 / 服务器地址）。
/// App 层保留此文件作为既有导入路径的薄转发。
library;

export 'package:zeekr_core/config.dart'
    show
        AppConfig,
        kRequiredZeekrKeys,
        parseEnvBool,
        parseEnvDouble,
        parseEnvInt;

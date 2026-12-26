# zeekr_core — ZeekrDash 纯 Dart 核心

网关协议、适配器、领域逻辑、本地 SQLite 与隐私脱敏的唯一实现。包内不 import Flutter；App 与测试均可直接使用。仓库级安装与构建见[根 README](../../README.md)。

- `lib/src/gateway/`：签名、端点、live 客户端、归一化、会话抽象。
- `lib/src/adapters/`：mock、OCR、地图、附近站；演示数据只有 `mock_client.dart` 一份。
- `lib/src/domain/`、`lib/src/store/`：业务服务与 SQLite 存储。
- `lib/src/privacy/`：日志 / OCR 脱敏。

```powershell
dart pub get
dart analyze
dart test
```

测试仅用合成 / 脱敏 fixture。密钥由 App 构建期注入，本包不读取 `.env`；真实网关默认只读，车控写操作受显式闸门约束。协议变更先改这里的常量、签名与归一化并补测试，不再对照旧 `server/`（历史 v2 只存在于 `dev-v2c` 等旧分支）。

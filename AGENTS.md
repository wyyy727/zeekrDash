# AGENTS.md —— v3 重构期（Flutter + Dart 机内直连）

> 2026-12-22：v3 大重构启动，本文件只保留 v3 当前有效的最小规则。
> v2 规则（SwiftUI / `swift_precheck.py` / 新功能先改 `preview/index.html` / Python 服务端等）已随旧实现归档在 `dev-v2c` 分支与 git 历史，**不再适用**。
> **接手先读唯一真源：`docs/v3-重构总计划.md`**（§0.5 红线、§3 P0–P8 checklist、§6 已确认、§7 进度表、§8 参考地图）。

## 0. 第一件事

1. 读 `docs/v3-重构总计划.md`。
2. 核对环境（Windows；本机不装 iOS 工具链）：`flutter --version`、`dart --version`、`flutter doctor -v`；预览用 Chrome 热重载（`flutter run -d chrome`）。
3. 在计划 §7 进度表补一行再开工。

## 1. 铁律（v3）

- **真实数据红线**：极氪 6 个密钥、`ZEEKR_VEHICLE_TOKEN`、手机号、VIN、车牌、GPS 坐标、里程、真实报文/令牌——不入库、不进日志、不进 fixture/截图/文档/记忆库；fixture 只用合成或脱敏数据。探测脚本只放仓库外任务目录 `_tmp`。
- **协议权威**：以官方 APK 为唯一权威（`docs/zeekr-apk-reference.md` 等本地忽略，不入库）；迁移期行为对照 `server/app/adapters/`，**逐函数搬语义**，不凭记忆重写。
- **密钥**：只走本机被忽略 `.env` → `scripts/make_dart_defines.py` → gitignored `dart_defines.local.json`（`--dart-define-from-file` 构建注入）；CI 只配 2 个 GitHub Secrets（`DOTENV` 整份 `.env` + `ARTIFACT_PASSPHRASE` 加密口令，见计划 §0.3）；不进 git、日志、截图；产物（IPA/APK）可被解包出密钥，仅自用、不公开分发；key 失效重编。
- **车控**：live 只允许 8 条已验证指令；`ALLOW_COMMANDS`（默认 false）+ App 车控总开关（默认关）双闸；发送后查结果，「已下发 ≠ 已执行」。
- **mock 不落库**（`is_mock`）；失败降级保留旧数据 + 离线态；未登录清空敏感数据；不编造金额。
- **旧目录只读**：`server/`、`preview/`、`ZeekrDash/`、`project.yml`、`scripts/server.cmd`、`scripts/server.sh`、`scripts/swift_precheck.py`（本机已删，若其他电脑还有则只读不夹带）、`ios-icons/`、`.github/workflows/build-ios.yml` 在 P8 之前只读对照，不删不改；新代码只放 `app/`、`packages/zeekr_core/`。
- **UI 先等价搬 v2**：`preview/index-v2.html`（v2 视觉/交互真源）+ `ZeekrDash/` SwiftUI 对照；新视觉等 v3 跑通后再说。
- **git**：业务仓库改完停手汇报；只有用户明确说「提交 / 推送」才动 git；不把 `.env`、`dart_defines.local.json`、真实数据带进提交。
- **隐私边界**：第三方调用（腾讯地图 / DeepSeek OCR / 浩汉）按旧口径保留开关与最小化字段（只发 stationId、OCR 图仅内存）；不新增服务端 / 常驻后台。

## 2. 平台与目标

- Flutter（Dart）；iOS 最低 16.0；仅竖屏、浅色；显示名「极氪看板」；iOS bundle id / Android applicationId `com.zeekrdash.app`。
- 数据源：构建时有密钥 → 真车（未登录显示登录墙）；无密钥 / mock 构建 → 演示数据。
- Windows 开发（Chrome 热重载）；iOS 打包走 GitHub Actions macOS runner；Android 走 CI / 本机。
- 明确不做：daemon / 多端共享、bills 旧账单导入、旧库迁移、暗色、Dynamic Type、小组件、公开服务。

## 3. 参考

- 计划：`docs/v3-重构总计划.md`
- v2 历史文档（旧口径，只作对照）：`docs/archive-v2/`
- v2 完整实现与旧 README/AGENTS：`dev-v2c` 分支 / git 历史

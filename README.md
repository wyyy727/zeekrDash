# 极氪看板（ZeekrDash）· v3 重构中

> 状态（2026-12-22）：`v3` 分支 **P0 脚手架已落**（`app/` Flutter 空壳 + `packages/zeekr_core/` 纯 Dart 包），尚无业务功能。v2 完整实现与说明在 `dev-v2c` 分支（SwiftUI + Python 服务）；本分支最终形态是单仓 Flutter App + 纯 Dart 协议包，不再有本地 Python 服务。
>
> **动手/接手前先读唯一真源：[docs/v3-重构总计划.md](docs/v3-重构总计划.md)**（阶段 checklist、红线、密钥/构建、进度表、参考地图）。

## 目标结构（P0 起逐步长出）

- `app/` —— Flutter 应用（UI + 本地 SQLite + 平台能力；Chrome 热重载预览）
- `packages/zeekr_core/` —— 纯 Dart 核心：极氪网关协议（登录 / 签名 / 加解密 / 归一化）+ mock + 领域 + 存储
- `docs/` —— 本计划 + `archive-v2/`（v2 历史报告，只作对照，不反映现状）

## 现状（v3 分支）

- **P0 脚手架（2026-12-22）**：`app/` 是 Flutter 3.50.4 空壳（标题「极氪看板」，无密钥 / Web 预览走演示数据 mock）；`packages/zeekr_core/` 是纯 Dart 包（不依赖 Flutter，P1 起填协议）；密钥管线 `scripts/make_dart_defines.py` → gitignored `dart_defines.local.json`；公共 CI 草稿 `.github/workflows/app-ci.yml`（不注入任何密钥）。
- 旧 v2 代码仍在树里（`server/`、`preview/`、`ZeekrDash/`、`project.yml`、`scripts/server.*`、`.github/workflows/build-ios.yml`、`ios-icons/`），**只读对照，P8 前不删不改**。
- v2 的 README / AGENTS 正文已清空，v2 原文见 git 历史或 `dev-v2c` 分支；旧设计/排查/真机报告已挪到 `docs/archive-v2/`。
- 目标口径：iOS 最低 16.0（旧工程是 26.0）；仅竖屏、浅色；显示名「极氪看板」；iOS bundle id 与 Android applicationId 沿用 `com.zeekrdash.app`。
- 数据源：构建时注入密钥 → 真车（未登录显示登录墙）；无密钥 / mock 构建 → 演示数据。
- UI：先等价搬 v2（视觉/交互真源 `preview/index-v2.html`，配 `ZeekrDash/` 对照），新视觉等 v3 跑通后再说。
- 密钥：真实值只放本机 `.env`（被忽略；模板 `.env.example`）或 CI 的 GitHub Secrets；**不入库、不进日志、不进截图/记忆库**。红线见计划 §0.5。

## 快速上手（Windows 开发机）

1. 读 `docs/v3-重构总计划.md` §0.4。
2. 环境：Flutter SDK + Chrome 或 Edge（热重载预览用 `flutter run -d chrome` / `-d edge`）。本机（家里电脑）已验证：**Flutter 3.50.4 stable / Dart 3.14.4**，SDK 装在 `D:\develop\flutter` 并已入用户 PATH；不装 Chrome，`CHROME_EXECUTABLE` 指向 Edge（`flutter run -d edge` 或 `-d chrome` 均可）；本机不编 iOS，iOS 打包走 GitHub Actions（macOS runner）。
3. 密钥：复制 `.env.example` → 根目录 `.env` 填值；由 `scripts/make_dart_defines.py` 生成被忽略的 `dart_defines.local.json` 供构建注入。
4. 开工前在计划 §7 进度表补一行；改完停手汇报，不自行提交/推送。

## CI 与构建（2026-12-26 实测）

- `app-ci.yml`：push / PR `v3` 自动跑 `dart test`（120）+ `flutter analyze` + `flutter test`（159），不注入密钥；2026-12-26 实测全绿。
- 两个打包 workflow 当前由推送 `v*` tag 触发（`v3` 不是默认分支，`workflow_dispatch` 手动按钮/API 要等 workflow 进入默认分支后才可用；合并 main 前用 tag）。
- 打包需要仓库 Secrets `DOTENV`（完整 `.env`）与 `ARTIFACT_PASSPHRASE`（口令）；CI 只上传 OpenSSL `aes-256-cbc` + `pbkdf2`（200000 轮）加密的 `.enc`，artifact 保留 7 天，临时 defines / 明文在 runner 上 `always()` 清理。解密只能在本机受限目录做，别把口令或解密产物提交、发群。
- artifact：`zeekrdash-android-encrypted`、`zeekrdash-ios-unsigned-encrypted`。2026-12-26 实测构建成功并本地解密校验；**真机安装/走查还没做**。
- 构建取值：Android minSdk 24 / targetSdk 36 / compileSdk 36；AGP 9.3.2 + Gradle 9.5.0 + JDK 17。Android release 目前用 Flutter 模板默认 debug signing config，iOS 是无签名无描述文件 IPA（真机装需自签）。

## 文档

- 总计划（先读）：[docs/v3-重构总计划.md](docs/v3-重构总计划.md)
- v2 历史存档（仅查旧口径）：[docs/archive-v2/](docs/archive-v2/)

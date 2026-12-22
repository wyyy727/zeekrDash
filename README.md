# 极氪看板（ZeekrDash）· v3 重构中

> 状态（2026-12-22）：`v3` 分支是大重构的起点，**还没有新代码**。v2 完整实现与说明在 `dev-v2c` 分支（SwiftUI + Python 服务）；本分支最终形态是单仓 Flutter App + 纯 Dart 协议包，不再有本地 Python 服务。
>
> **动手/接手前先读唯一真源：[docs/v3-重构总计划.md](docs/v3-重构总计划.md)**（阶段 checklist、红线、密钥/构建、进度表、参考地图）。

## 目标结构（P0 起逐步长出）

- `app/` —— Flutter 应用（UI + 本地 SQLite + 平台能力；Chrome 热重载预览）
- `packages/zeekr_core/` —— 纯 Dart 核心：极氪网关协议（登录 / 签名 / 加解密 / 归一化）+ mock + 领域 + 存储
- `docs/` —— 本计划 + `archive-v2/`（v2 历史报告，只作对照，不反映现状）

## 现状（v3 分支）

- 旧 v2 代码仍在树里（`server/`、`preview/`、`ZeekrDash/`、`project.yml`、`scripts/server.*`、`.github/workflows/build-ios.yml`、`ios-icons/`），**只读对照，P8 前不删不改**。
- v2 的 README / AGENTS 正文已清空，v2 原文见 git 历史或 `dev-v2c` 分支；旧设计/排查/真机报告已挪到 `docs/archive-v2/`。
- 目标口径：iOS 最低 16.0（旧工程是 26.0）；仅竖屏、浅色；显示名「极氪看板」；iOS bundle id 与 Android applicationId 沿用 `com.zeekrdash.app`。
- 数据源：构建时注入密钥 → 真车（未登录显示登录墙）；无密钥 / mock 构建 → 演示数据。
- UI：先等价搬 v2（视觉/交互真源 `preview/index-v2.html`，配 `ZeekrDash/` 对照），新视觉等 v3 跑通后再说。
- 密钥：真实值只放本机 `.env`（被忽略；模板 `.env.example`）或 CI 的 GitHub Secrets；**不入库、不进日志、不进截图/记忆库**。红线见计划 §0.5。

## 快速上手（Windows 开发机）

1. 读 `docs/v3-重构总计划.md` §0.4。
2. 环境：Flutter SDK + Chrome（`flutter run -d chrome` 热重载预览）；本机不编 iOS，iOS 打包走 GitHub Actions（macOS runner）。
3. 密钥：复制 `.env.example` → 根目录 `.env` 填值；由 `scripts/make_dart_defines.py` 生成被忽略的 `dart_defines.local.json` 供构建注入。
4. 开工前在计划 §7 进度表补一行；改完停手汇报，不自行提交/推送。

## 文档

- 总计划（先读）：[docs/v3-重构总计划.md](docs/v3-重构总计划.md)
- v2 历史存档（仅查旧口径）：[docs/archive-v2/](docs/archive-v2/)

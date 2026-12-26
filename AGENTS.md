# zeekr-controller v3 — Agent 约定

本仓库当前是 **Flutter App + 纯 Dart 核心**。v2 的 Python 服务端、HTML 预览和 Swift iOS 客户端不再存在于 `v3` 工作树。

## 单真源

- **界面 / 交互 / 设计 token**：`app/lib/theme/`、`app/lib/widgets/`、`app/lib/features/`。现行 Flutter 代码是唯一真源；注释里的 Swift / HTML 名称仅为历史移植出处，不再去旧文件找“标准答案”。
- **网关协议 / 归一化 / 领域逻辑 / SQLite**：`packages/zeekr_core/lib/`。包内不得 import Flutter；`app/` 通过 `package:zeekr_core/zeekr_core.dart`（或 `app_state.dart`）调用。改协议先核对 `gateway/endpoints.dart`、`gateway/signing.dart`、`gateway/live_client.dart`、`gateway/normalize.dart`。
- **演示数据**：只有 `packages/zeekr_core/lib/src/adapters/mock_client.dart` 一份；页面里另有标注为静态演示的布局/测试数据，不应当作真实车况。
- **文档**：当前阶段、命令与 CI 口径看 `README.md`；历史决策与阶段记录看 `docs/v3-重构总计划.md`。本文件与 README 的当前口径优先于计划正文中“重构进行中”的历史条目。

## 目录

```text
app/                         Flutter App（iOS / Android；web / windows 供预览与调试）
  lib/{theme,widgets,features,state,services,shared,config}/
  assets/{fonts,icons,images}/  test/  android/  ios/
packages/zeekr_core/         纯 Dart 包；lib/src/{gateway,adapters,domain,store,privacy}/、test/
docs/                        重构总计划（v2 归档报告已删，仅历史分支保留）
scripts/                     make_dart_defines.py / apk_intel.py / extract_keys.py
.github/workflows/           app-ci.yml / build-android.yml / build-ios-unsigned.yml
```

旧 `server/`、`preview/`、`ZeekrDash/`、`ios-icons/`、`docs/archive-v2/`、`project.yml`、旧 `build-ios.yml` 与旧服务端/打包脚本已在 P8 删除。需要查阅 v2 时只做历史对照：`git show dev-v2c:<path>`；不要重新引入旧文件，也不要自行合并、改写或删除 `dev-v2c` / `main`。`origin/main` 仍是历史 v2，不是 v3 的交付分支。

## 铁律

1. **隐私红线**：不读取/打印/提交真实凭据、会话令牌、VIN、车牌、手机号、GPS、账单原文。`.env`、`dart_defines*.json`、`docs/zeekr_secrets.json` 和本机逆向取证 `docs/zeekr-*.md/json` 只在本机使用，永不入库、不进日志截图、不写进记忆仓库。日志只输出键名与空/长度；新增样例必须脱敏。
2. **构建期注入**：密钥只经 `.env` → `scripts/make_dart_defines.py` → 被忽略的 `dart_defines.local.json` → `--dart-define-from-file` 进入 App。默认只读仓库根 `.env`；`--env-file` 仅供显式覆盖（CI 用）。不恢复运行时 baseURL / API token / 服务端代理。
3. **车控安全**：默认只读。真车写操作须用户明确授权；`ALLOW_COMMANDS` 默认 `false`，App 内车控总开关默认关，live 仅允许 8 条已验证指令。测试用 mock / 合成 fixture，不在无关任务里登录真账号或请求真车。
4. **CI 与产物**：仓库保持 public。GitHub 只配两个 Actions Secrets：`DOTENV`（整份 `.env`）和 `ARTIFACT_PASSPHRASE`（加密口令，不在 `.env` 中）。打包 workflow 只在 tag `v*` 或手动触发；只上传 OpenSSL 加密的 `.enc`，保留 7 天，明文临时文件必须清理。不要承诺手动触发按钮在非默认分支可见；`v3` 用 tag 触发。密钥/口令值不进仓库、文档或记忆。
5. **验证口径**：改动后在对应目录跑 analyze 与测试；提交前看 `git status`，只 add 自己的文件，不 `git add -A` 夹带本地 `.env` / 逆向文档 / `dart_defines*.json`。除非用户要求，不擅自 push / 合并 / 删分支 / 打 tag。CI 成功或有加密 IPA/APK 不等于真机验收：未执行的安装、登录、车控、热重载等不要写成已验证。

## 常用命令

```powershell
# 纯 Dart 核心
Set-Location packages\zeekr_core
dart pub get
dart analyze
dart test

# Flutter App（本机 Flutter 3.50.4 / Dart 3.14.4；当前机器在 D:\develop\flutter）
Set-Location app
flutter pub get
flutter analyze --no-pub
flutter test --no-pub

# 本地生成构建注入文件（仓库根）
python scripts/make_dart_defines.py --out dart_defines.local.json
flutter run -d chrome --dart-define-from-file=..\dart_defines.local.json   # 在 app/ 目录；缺必填键自动演示数据
```

- `.github/workflows/app-ci.yml` 在 push / PR 到 `v3` 时跑 core 测试、Flutter analyze 和 Flutter tests，不注入密钥。
- 构建只走 GitHub Actions（两台开发机是 Windows）：`.github/workflows/build-android.yml`、`.github/workflows/build-ios-unsigned.yml`；本地 `flutter build apk/ios` 可做基本编译检查但不要伪造签名。构建/解密/校验见 README。
- `scripts/apk_intel.py` 与 `scripts/extract_keys.py` 是保留的官方 APK 逆向与密钥提取探针：默认脱敏，不修改上游提取算法；`--write-env` 只填空位，不打印真值。不要删除它们。

## 已知边界

- iOS 最低 16.0，App 仅竖屏锁浅色；包标识 `com.zeekrdash.app`。3D 车模 GLB 与本地逆向文档不入库。
- 按用户要求不新建/保留 v3 真机验收清单，也不保留 v2 归档报告；未做真机安装 / 真 key 走查时如实说明，不以 CI 冒充实测。
- 详细阶段、已完成项和未执行项见 `docs/v3-重构总计划.md` 的进度记录。

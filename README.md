# 极氪看板 v3（ZeekrDash）

自用的极氪车况 / 行程 / 充电 / 车控客户端。v3 把原来分开的 Python 服务端、HTML 预览和 Swift iOS 客户端收成了一个 **Flutter App + 纯 Dart 核心包**；当前 `v3` 分支就是完整源码树。

> 当前状态：P0–P5 已完成，P6 的平台能力接线和 Android / iOS 云端构建已验证（Windows 热重载未实测）；P7 的自动化验证、隐私门与加密打包已验收，按用户要求不新建/不保留 v3 真机验收清单；P8 已删除 v2 旧代码与归档报告、重写文档。**没有做过真机安装 / 真 key 逐屏走查**；这不影响构建或 CI，未验证项会如实标明。

## 能做什么

- **车况**：续航 / 电量 / 胎压 / 座舱与车门状态、3D 车模（按官方车漆 / 轮毂配置联动）、主题切换。
- **行程**：周里程、每日柱图、能耗汇总、选日查看明细。
- **充电**：月度流水、账单截图 OCR 核对 / 手工补录、充值记录配对、附近充电站。
- **车控**：只读为默认；App 内总开关 + 编译期 `ALLOW_COMMANDS` 双闸，live 只允许 8 条已验证指令，其余始终不可下发。
- **设置**：登录 / 退出、车辆权限、隐私开关、外观主题、车控总开关与诊断。
- 没有配置极氪密钥时自动使用演示数据；**未配置或 Web 预览不会标成真车数据**。

## 技术栈与目录

- Flutter **3.50.4** / Dart **3.14.4**（`app/`）；纯 Dart 核心 `packages/zeekr_core/` 不依赖 Flutter，可直接 `dart test`。
- 状态在本机内存与 SQLite；登录会话与设置进 Keychain / Keystore；没有自建后端、没有 daemon、不做多端同步或旧库迁移。
- iOS 最低 **16.0**，包标识 `com.zeekrdash.app`；Android minSdk 24 / target/compile SDK 36；仅竖屏并锁浅色。
- Web / Windows 供本机预览调试；目标设备是 iOS / Android。

```text
app/                         Flutter App（lib/ 与 test/）
packages/zeekr_core/         协议、归一化、领域服务、SQLite、隐私脱敏
docs/                        重构总计划（v2 归档报告已删，仅在历史分支保留）
scripts/                     make_dart_defines.py、apk_intel.py、extract_keys.py
.github/workflows/           app-ci.yml、build-android.yml、build-ios-unsigned.yml
.env.example                 仅键名模板，不含真值
```

## 本地运行

本机 Windows 示例；命令在仓库根目录开始：

```powershell
# 1) 纯 Dart 核心
Set-Location packages\zeekr_core
dart pub get
dart analyze
dart test

# 2) Flutter App（无密钥：演示数据）
Set-Location ..\..\app
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter run -d chrome          # CHROME_EXECUTABLE 可指向 Edge；Web 仅演示数据

# 3) 本机真车构建（需要仓库根 .env；首次先复制模板再填值）
Set-Location ..
Copy-Item .env.example .env    # 已存在则不要覆盖
python scripts/make_dart_defines.py
Set-Location app
flutter run -d chrome --dart-define-from-file=..\dart_defines.local.json
```

- 本机 Flutter 装于 `D:\develop\flutter`，需在 `PATH` 中；Android SDK / Visual Studio 不是 Web 预览的前提，也不在 Windows 上本地打 iOS 包。
- `scripts/make_dart_defines.py` 默认只读仓库根 `.env`（`--env-file` 可显式覆盖，CI 用）；进程环境变量优先。生成被忽略的 `dart_defines.local.json`，日志只输出键名 + 空 / 长度，永不输出值。
- 6 个极氪网关密钥缺一即按未配置处理，自动走 mock；第三方键（腾讯地图、DeepSeek Vision、浩汉）缺省时对应功能降级。
- `flutter run` 的设备发现会查询浏览器版本；受限环境若被拦截，直接用 `flutter build web` 与常规浏览器预览。Web 真车预览另需 `--dart-define=ALLOW_WEB_LIVE=true`；日常只用 mock 不需要。

## 密钥与 CI 构建

### 本机凭据

- `.env`、`dart_defines*.json`、`docs/zeekr_secrets.json` 及本机逆向参考 `docs/zeekr-*.md/json` 已被忽略；**永不提交、不进日志或截图**。模板是 `.env.example`。
- 真 key 会被打进 IPA/APK，可被解包取得；这是自用软件的风险取舍，不要公开分发安装包。密钥失效后更新 `.env`，重新生成 defines 并重新构建。
- 密钥只经 `--dart-define-from-file` 注入，没有运行时服务端地址 / token 配置项。

### GitHub 上怎么点

1. 仓库 **Settings → Secrets and variables → Actions** 只建两个 Repository secrets：
   - `DOTENV`：整份 `.env` 的文本（不要把每个键逐个建成 secret）；
   - `ARTIFACT_PASSPHRASE`：自己生成的一串长随机加密口令（不要写进 `.env`，不要复用其他密码）。
2. 日常 CI：`.github/workflows/app-ci.yml` 在 push / PR 到 `v3` 时自动运行 `dart test`、`flutter analyze`、`flutter test`，**不注入任何密钥**。
3. 打包：`.github/workflows/build-android.yml` 与 `build-ios-unsigned.yml` 可由以下两种方式触发：
   - **push 匹配 `v*` 的 tag**（在默认分支合并前，这是实测可用的方式）：

     ```powershell
     git tag v3-build-YYYYMMDD
     git push origin v3-build-YYYYMMDD
     ```

    临时验证 tag 用完删远端与本地的同名 tag；正式归档 tag 见[重构总计划的进度记录](docs/v3-重构总计划.md)。
   - **Actions → 对应 workflow → Run workflow**：仅当 workflow 已存在于默认分支时页面才可见；当前默认分支仍是历史 v2，未合并前请用 tag。不要为了按钮擅自合并 `main`。
4. 等待对应 run 两个平台都成功，在 run 的 Artifacts 区下载 `zeekrdash-android-encrypted` / `zeekrdash-ios-unsigned-encrypted`。GitHub 会把每个 artifact 再打成一个 zip，里面才是 `.enc` 文件。
5. 成功条件：`app-ci` 绿；Android / iOS 打包 run 绿且 artifact 中有 `.enc`。`gh run download` 在部分机器可能 404，可改用 GitHub 网页或 REST artifact zip API。

CI 不把 `DOTENV` 落进产物：runner 用临时 `ci.env` 生成 defines，再以 OpenSSL `AES-256-CBC + PBKDF2 + 200000` 轮加密成 `ZeekrDash-android-unsigned.apk.enc` / `ZeekrDash-ios-unsigned.ipa.enc`，临时明文文件与 defines 在 `always()` 清理。artifact 保留 **7 天**；更持久的副本需自己保存加密文件。CI 使用 AGP 9.3.2 + Gradle 9.5.0 + JDK 17 与 macOS/Xcode 26 构建。

### 下载后校验与解密

校验分两层，不要混在一起：

1. **传输完整性**：对下载的 GitHub artifact zip 算 SHA-256，与 GitHub API 返回的 artifact `digest`（`sha256:...`）比对；记录到私有笔记/报告，不把真实凭据写进去。
2. **解密并校验发布产物**：只在本机解出 `.enc`。先把口令放进环境变量，用完立即删除；不要把口令写进命令历史或脚本。Git Bash 下可隐藏输入：

```bash
read -rs ARTIFACT_PASSPHRASE && export ARTIFACT_PASSPHRASE
openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 \
  -pass env:ARTIFACT_PASSPHRASE \
  -in ZeekrDash-android-unsigned.apk.enc \
  -out ZeekrDash-android-unsigned.apk
unset ARTIFACT_PASSPHRASE
sha256sum ZeekrDash-android-unsigned.apk
```

iOS 把输入输出文件名换成 `ZeekrDash-ios-unsigned.ipa.enc` → `ZeekrDash-ios-unsigned.ipa`。Windows PowerShell 可用 `$env:ARTIFACT_PASSPHRASE = Read-Host -MaskInput`（PowerShell 7）设置同一环境变量；OpenSSL 若不在 PATH，可用 Git 自带的 `openssl.exe`，解密后执行 `Remove-Item Env:\ARTIFACT_PASSPHRASE`；哈希用 `Get-FileHash -Algorithm SHA256 <file>` 或 Git Bash 的 `sha256sum`。

- **APK**：Android release 构建产物（Flutter 模板默认用 debug signing config，不是商店签名），包名 `com.zeekrdash.app`，含 dex 与多 ABI 原生库，可用 `apksigner verify` 检查签名块；自用设备安装按 Android 的未知来源 / ADB 流程。
- **IPA**：**未签名、无 provisioning profile**，有效 zip 解出 `Payload/Runner.app`，包名 `com.zeekrdash.app`、最低 iOS 16.0；不能直接当已签名 IPA 安装，需要你自己的签名 / 侧载工具处理（本轮不包含真机安装验证）。
- 上次实测的下载与解密校验记录在本机私有报告，未把 artifact 或任何密钥提交入库。CI 绿 / 能解密只代表构建和打包通过，不代表真机登录、车控或安装已通过。

## 安全与隐私

- 仓库保持 public，真实凭据只在本机与 GitHub Secrets；artifact 因为公开而可下载，所以只上传加密 `.enc`，并请在 7 天过期前把 `.enc` 存进自己的受限目录。
- 日志、README、Issue、截图与记忆仓库中不写密钥、口令、token、VIN、车牌、手机号、GPS、账单原文；测试只使用脱敏 / 合成 fixture。
- `scripts/extract_keys.py`（本仓库内置的 MIT 上游算法移植 + 脱敏）与 `scripts/apk_intel.py`（APK 接口 / 版本对比探针）仅用于官方 APK 自用研究；提取结果默认掩码，`--write-env` 只往仓库根 `.env` 空位写入，不覆盖已有值。`scripts/make_dart_defines.py` 负责构建注入。
- 官方 3D 车模 GLB 与逆向取证文档是本地大文件 / 参考物，已被忽略，不随仓库分发。

## 测试与排错

- core：`dart analyze && dart test`（120 项）；app：`flutter analyze --no-pub && flutter test --no-pub`（159 项）；CI 同样跑这三步，并固定 `TZ=Asia/Shanghai`。
- 公开 CI 与真机冒烟是两回事：合成 fixture / mock 覆盖默认路径；真车账号下行、相册 OCR、安全存储和定位需要真机验证。
- 真实数据源胶囊有三种非真车状态：「模拟数据」「离线 · 模拟数据」「未登录」；只有 live 请求成功不显示告警。常见误判：没填齐 6 个极氪密钥、Web 未开启 `ALLOW_WEB_LIVE`、或启动回落 mock。
- SQLite 为设备本地数据，`is_mock` 时不落库；Web 使用内存账本。隐私开关关掉地图 / OCR 时不存在相关外发请求。

## 文档与历史

- 完整阶段、里程碑与未做项：[v3 重构总计划](docs/v3-重构总计划.md)。
- 按用户要求未新建 v3 真机清单，也不保留 v2 归档报告；真机安装 / 真 key 走查未执行。
- v2 的 Python 服务端 / Swift 客户端 / HTML 预览 / 旧归档报告已从 `v3` 工作树删除；需要对照时从历史分支 `dev-v2c`（或 git 历史）只读查看，不要直接改旧分支。
- 本仓库与极氪 / 吉利 / ECARX 无关联，仅个人自用学习。
